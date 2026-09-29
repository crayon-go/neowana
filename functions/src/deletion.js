import { randomUUID } from 'node:crypto';
import { FieldPath, FieldValue } from 'firebase-admin/firestore';

export const LIMITS = Object.freeze({
  pageSize: 200,
  maxPages: 20,
  budgetMs: 420_000,
  // Nonrenewable recovery lease, not a guarantee that an old process has stopped.
  leaseMs: 720_000,
  retentionMs: 30 * 24 * 60 * 60 * 1000,
  retryBatchSize: 4,
});

const PHASES = ['connections', 'contacts', 'links', 'invites', 'foreignLinks'];
const millis = (value) => value?.toMillis?.() ?? value?.getTime?.() ?? 0;

export class DeletionError extends Error {
  constructor(code) {
    super(code);
    this.code = code;
  }
}

// Never pass SDK error messages, document paths, UIDs, or request data to logs.
export function failureCode(error) {
  const allowed = new Set([
    'verification-failed', 'auth-still-exists', 'invalid-job',
    'auth-identity-changed', 'invalid-auth-identity',
    'auth/internal-error', 'auth/insufficient-permission', 'auth/too-many-requests',
    'deadline-exceeded', 'resource-exhausted', 'unavailable', 'permission-denied',
  ]);
  if (allowed.has(error?.code)) return error.code;
  return new Map([[4, 'deadline-exceeded'], [7, 'permission-denied'],
    [8, 'resource-exhausted'], [14, 'unavailable']]).get(error?.code) ?? 'internal';
}

export function createDeletionService({ db, auth, clock = Date.now,
  logFailure = () => {}, limits = LIMITS }) {
  const jobs = db.collection('accountDeletionJobs');

  async function request(request) {
    const uid = request.auth?.uid;
    if (typeof uid !== 'string' || !uid || uid.length > 128
        || uid.includes('/') || uid === '.' || uid === '..') {
      throw new DeletionError('unauthenticated');
    }
    if (!request.data || typeof request.data !== 'object'
        || Array.isArray(request.data) || Object.keys(request.data).length !== 1
        || typeof request.data.expectedUid !== 'string' || !request.data.expectedUid) {
      throw new DeletionError('invalid-argument');
    }
    // FlutterFire may select a different account's token after the local check.
    // Payload is a precondition only; every target below comes from verified auth.
    if (request.data.expectedUid !== uid) throw new DeletionError('permission-denied');
    const authTime = request.auth.token?.auth_time;
    const age = clock() / 1000 - authTime;
    // iat is deliberately ignored: refreshing an ID token is not reauthentication.
    if (!Number.isInteger(authTime) || authTime <= 0 || age < 0 || age > 300) {
      throw new DeletionError('failed-precondition');
    }
    const ref = jobs.doc(uid);
    await db.runTransaction(async (tx) => {
      if ((await tx.get(ref)).exists) return;
      const now = new Date(clock());
      tx.create(ref, {
        status: 'pending', requestedAt: now, lastAttemptAt: null,
        nextAttemptAt: now, leaseUntil: new Date(0),
        phase: 'connections', cursor: null, failureCount: 0, authTime,
      });
    });
    return { accepted: true };
  }

  function queryFor(uid, phase, cursor) {
    let query;
    switch (phase) {
      case 'connections':
        query = db.collection('connections').where('uids', 'array-contains', uid);
        break;
      case 'contacts':
      case 'links':
        query = db.collection('users').doc(uid).collection(phase);
        break;
      case 'invites':
        query = db.collection('inviteCodes').where('ownerUid', '==', uid);
        break;
      case 'foreignLinks':
        query = db.collectionGroup('links');
        break;
      default:
        throw new DeletionError('invalid-job');
    }
    // Empty projections avoid loading private fields; only paths are needed.
    query = query.orderBy(FieldPath.documentId()).select().limit(limits.pageSize);
    if (cursor) query = query.startAfter(db.doc(cursor));
    return query;
  }

  async function runJob(uid) {
    const startedAt = clock();
    const ref = jobs.doc(uid);
    const token = randomUUID();
    const acquired = await db.runTransaction(async (tx) => {
      const snapshot = await tx.get(ref);
      if (!snapshot.exists) return false;
      const job = snapshot.data();
      const now = clock();
      if (job.status === 'completed' || millis(job.nextAttemptAt) > now
          || (job.status === 'running' && millis(job.leaseUntil) > now)) return false;
      if (!['pending', 'running'].includes(job.status)) return false;
      const leaseUntil = new Date(now + limits.leaseMs);
      tx.update(ref, {
        status: 'running', leaseToken: token, leaseUntil,
        lastAttemptAt: new Date(now), nextAttemptAt: leaseUntil,
      });
      return true;
    });
    if (!acquired) return false;

    function owns(job) {
      return job?.status === 'running' && job.leaseToken === token
        && millis(job.leaseUntil) > clock();
    }

    async function currentAuthJob() {
      const job = await db.runTransaction(async (tx) => (await tx.get(ref)).data());
      return owns(job) && job.phase === 'auth' && clock() - startedAt < limits.budgetMs
        ? job : null;
    }

    async function release(error) {
      await db.runTransaction(async (tx) => {
        const job = (await tx.get(ref)).data();
        if (!owns(job)) return;
        const count = error ? (job.failureCount ?? 0) + 1 : 0;
        const delay = error ? Math.min(60_000 * 2 ** Math.min(count - 1, 9), 21_600_000) : 0;
        const update = {
          status: 'pending', leaseToken: FieldValue.delete(), leaseUntil: new Date(0),
          nextAttemptAt: new Date(clock() + delay), failureCount: count,
        };
        if (error?.code === 'verification-failed') {
          update.phase = 'connections';
          update.cursor = null;
        }
        tx.update(ref, update);
      });
    }

    try {
      for (let page = 0; page < limits.maxPages; page++) {
        if (clock() - startedAt >= limits.budgetMs) break;
        const result = await db.runTransaction(async (tx) => {
          const job = (await tx.get(ref)).data();
          if (!owns(job)) return 'lost';
          if (job.phase === 'auth') return 'auth';
          const verifying = job.phase.startsWith('verify:');
          const phase = verifying ? job.phase.slice(7) : job.phase;
          const snapshot = await tx.get(queryFor(uid, phase, job.cursor));
          if (!owns(job)) return 'lost';
          const targets = snapshot.docs.filter((doc) => {
            if (phase !== 'foreignLinks') return true;
            const parts = doc.ref.path.split('/');
            // Match only users/{anyOwner}/links/{uid}, including orphan subcollections.
            return parts.length === 4 && parts[0] === 'users' && doc.id === uid;
          });
          if (verifying && targets.length) throw new DeletionError('verification-failed');
          for (const doc of targets) tx.delete(doc.ref);
          const update = {};
          if (snapshot.size === limits.pageSize) {
            // Store a full document path, not a snapshot or a leaf ID. It survives deletion.
            update.cursor = snapshot.docs.at(-1).ref.path;
          } else {
            const next = PHASES[PHASES.indexOf(phase) + 1];
            update.phase = next ? `${verifying ? 'verify:' : ''}${next}`
              : verifying ? 'auth' : 'verify:connections';
            update.cursor = null;
          }
          tx.update(ref, update);
          return 'page';
        });
        if (result === 'lost') return false;
        if (result !== 'auth') continue;

        const authJob = await currentAuthJob();
        if (!authJob) break;
        if (!Number.isInteger(authJob.authTime)) throw new DeletionError('invalid-job');
        let user;
        try {
          user = await auth.getUser(uid);
        } catch (error) {
          if (error.code !== 'auth/user-not-found') throw error;
        }
        if (user) {
          const createdAt = Date.parse(user.metadata?.creationTime);
          if (!Number.isFinite(createdAt)) throw new DeletionError('invalid-auth-identity');
          // auth_time has second precision. This catches later UID reuse, not
          // same-second/backdated recreation or a change after this lookup.
          if (Math.floor(createdAt / 1000) > authJob.authTime) {
            throw new DeletionError('auth-identity-changed');
          }
          if (!await currentAuthJob()) break;
          // An already dispatched Auth request cannot be fenced or cancelled by
          // Firestore. A platform timeout does NOT guarantee process termination.
          try {
            await auth.deleteUser(uid);
          } catch (error) {
            if (error.code !== 'auth/user-not-found') throw error;
          }
        }
        if (!await currentAuthJob()) break;
        try {
          await auth.getUser(uid);
          throw new DeletionError('auth-still-exists');
        } catch (error) {
          if (error.code !== 'auth/user-not-found') throw error;
        }
        await db.runTransaction(async (tx) => {
          const job = (await tx.get(ref)).data();
          if (!owns(job) || job.phase !== 'auth') return;
          const now = clock();
          // Root deletion and completion are atomic, and happen only after Auth success.
          tx.delete(db.collection('users').doc(uid));
          tx.delete(db.collection('pushTokens').doc(uid));
          tx.update(ref, {
            status: 'completed', phase: 'completed', cursor: null,
            completedAt: new Date(now), expiresAt: new Date(now + limits.retentionMs),
            leaseUntil: new Date(0), leaseToken: FieldValue.delete(),
            nextAttemptAt: FieldValue.delete(), authTime: FieldValue.delete(), failureCount: 0,
          });
        });
        return true;
      }
      await release();
    } catch (error) {
      logFailure(failureCode(error));
      try {
        await release(error);
      } catch (releaseError) {
        // A failed release remains discoverable at lease expiry, even after a timeout.
        logFailure(failureCode(releaseError));
      }
    }
    return true;
  }

  async function retryDueJobs() {
    // Running jobs set nextAttemptAt to leaseUntil; completed jobs omit it.
    // A single-field range query avoids a deployment-time composite index dependency.
    const due = await jobs.where('nextAttemptAt', '<=', new Date(clock()))
      .orderBy('nextAttemptAt').limit(limits.retryBatchSize).get();
    await Promise.all(due.docs.map(async (doc) => {
      try {
        await runJob(doc.id);
      } catch (error) {
        logFailure(failureCode(error));
      }
    }));
  }

  return { request, runJob, retryDueJobs };
}
