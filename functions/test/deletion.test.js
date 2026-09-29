import test from 'node:test';
import assert from 'node:assert/strict';
import { createDeletionService, failureCode, LIMITS } from '../src/deletion.js';
import { FakeAuth, FakeFirestore } from './fakes.js';

const JOB = 'accountDeletionJobs/target';
const ROOT = 'users/target';

function fixture(overrides = {}) {
  const db = new FakeFirestore();
  const auth = new FakeAuth();
  const logs = [];
  let now = 1_800_000_000_000;
  const service = createDeletionService({ db, auth, clock: () => now,
    logFailure: (code) => logs.push(code), limits: { ...LIMITS, ...overrides } });
  db.seed(ROOT, { private: 'must never appear in logs' });
  return {
    db, auth, logs, ...service,
    advance: (ms) => { now += ms; }, now: () => now,
    input: () => ({ data: { expectedUid: 'target' },
      auth: { uid: 'target', token: { auth_time: Math.floor(now / 1000) } } }),
    job: () => db.data(JOB),
  };
}

async function drain(f) {
  for (let i = 0; i < 30 && f.job().status !== 'completed'; i++) {
    f.advance(15 * 60_000);
    await f.retryDueJobs();
  }
  assert.equal(f.job().status, 'completed');
}

test('requires authentication and exactly one string expectedUid precondition', async () => {
  const f = fixture();
  await assert.rejects(f.request({ data: {} }), { code: 'unauthenticated' });
  for (const data of [undefined, null, [], '', {}, { uid: 'other' }, { anything: true },
    { expectedUid: null }, { expectedUid: 123 }, { expectedUid: '' },
    { expectedUid: 'target', extra: true }]) {
    await assert.rejects(f.request({ ...f.input(), data }), { code: 'invalid-argument' });
  }
  for (const uid of ['', 'other/target', '.', '..']) {
    await assert.rejects(f.request({ ...f.input(), auth: { uid } }), { code: 'unauthenticated' });
  }
  assert.equal(f.job(), undefined);
  assert.equal(f.auth.deleted.length, 0);
});

test('account switching and another expected UID never create either account job', async () => {
  const f = fixture();
  const switched = f.input();
  switched.auth.uid = 'other';
  await assert.rejects(f.request(switched), { code: 'permission-denied' });
  await assert.rejects(f.request({ ...f.input(), data: { expectedUid: 'other' } }),
    { code: 'permission-denied' });
  assert.equal(f.job(), undefined);
  assert.equal(f.db.data('accountDeletionJobs/other'), undefined);
  assert.equal(f.db.commits.length, 0);
  assert.equal(f.auth.checked.length, 0);
  assert.equal(f.auth.deleted.length, 0);
});

test('auth_time is required, recent, nonfuture; fresh iat does not replace reauthentication', async () => {
  const f = fixture();
  for (const auth_time of [undefined, null, '1800000000', NaN, 0,
    f.now() / 1000 - 301, f.now() / 1000 + 1]) {
    await assert.rejects(f.request({ data: { expectedUid: 'target' }, auth: { uid: 'target', token: {
      auth_time, iat: f.now() / 1000,
    } } }), { code: 'failed-precondition' });
  }
  const input = f.input();
  input.auth.token.auth_time -= 300;
  assert.deepEqual(await f.request(input), { accepted: true });
});

test('concurrent duplicate requests create one job and return before any cleanup', async () => {
  const f = fixture();
  const results = await Promise.all(Array.from({ length: 10 }, () => f.request(f.input())));
  assert.deepEqual(results, Array(10).fill({ accepted: true }));
  assert.equal(f.db.commits.flat().filter((op) => op.kind === 'create').length, 1);
  assert.equal(f.job().status, 'pending');
  assert.equal(f.db.queryCount, 0);
  assert.equal(f.auth.deleted.length, 0);
  assert.ok(f.db.data(ROOT));
  assert.equal(f.job().expiresAt, undefined);
});

test('deletes all known data, including one-sided and parentless legacy mirrors only', async () => {
  const f = fixture();
  for (const path of ['users/target/contacts/a', 'users/target/links/friend',
    'users/friend/links/target', 'users/missing-parent/links/target']) f.db.seed(path);
  f.db.seed('connections/no-own-mirror', { uids: ['target', 'friend'] });
  f.db.seed('inviteCodes/OLD', { ownerUid: 'target' });
  f.db.seed('inviteCodes/NEW', { ownerUid: 'target' });
  f.db.seed('pushTokens/target', { tokens: ['device'] });
  const survivors = {
    'pushTokens/friend': { tokens: ['other device'] },
    'users/friend': { private: 'other original' },
    'users/friend/links/unrelated': { private: 'other snapshot' },
    'groups/example/links/target': {},
    'users/friend/nested/example/links/target': {},
    'connections/unrelated': { uids: ['friend', 'another'] },
    'inviteCodes/OTHER': { ownerUid: 'friend' },
  };
  for (const [path, data] of Object.entries(survivors)) f.db.seed(path, data);
  await f.request(f.input());
  await f.runJob('target');
  assert.equal(f.job().status, 'completed');
  assert.deepEqual([...f.db.documents.keys()].sort(), [...Object.keys(survivors), JOB].sort());
  for (const [path, data] of Object.entries(survivors)) assert.deepEqual(f.db.data(path), data);
  assert.deepEqual(f.auth.deleted, ['target']);
  assert.deepEqual(f.auth.checked, ['target', 'target']);
  assert.ok(f.job().expiresAt.getTime() >= f.job().completedAt.getTime() + LIMITS.retentionMs);
  assert.equal(f.job().nextAttemptAt, undefined);
  assert.deepEqual(f.logs, []);
});

test('more than 200 documents paginate, checkpoint, yield, and resume with deleted cursors', async () => {
  const f = fixture({ maxPages: 3 });
  for (let i = 0; i < 451; i++) {
    const id = String(i).padStart(4, '0');
    f.db.seed(`connections/${id}`, { uids: ['target', id] });
    f.db.seed(`users/target/contacts/${id}`);
    f.db.seed(`users/target/links/${id}`);
    f.db.seed(`inviteCodes/${id}`, { ownerUid: 'target' });
    f.db.seed(`users/${id}/links/target`);
  }
  await f.request(f.input());
  await f.runJob('target');
  assert.equal(f.job().status, 'pending');
  assert.equal(f.job().phase, 'contacts');
  assert.equal(f.db.queryCount, 3);
  assert.ok(f.db.data(ROOT));
  await drain(f);
  assert.deepEqual([...f.db.documents.keys()], [JOB]);
  assert.ok(f.db.commits.every((ops) => ops.filter((op) => op.kind === 'delete').length <= 200));
});

test('global scan advances over unrelated pages and verifies across invocation boundaries', async () => {
  const f = fixture({ pageSize: 2, maxPages: 3 });
  for (const owner of ['a', 'b', 'c', 'd', 'e', 'f', 'g']) {
    f.db.seed(`users/${owner}/links/unrelated`);
  }
  f.db.seed('users/z-orphan/links/target');
  await f.request(f.input());
  await drain(f);
  assert.equal(f.db.data('users/z-orphan/links/target'), undefined);
  assert.equal(f.db.documents.size, 8);
});

test('a live lease prevents overlapping workers and scheduler calls', async () => {
  const f = fixture();
  await f.request(f.input());
  const entered = Promise.withResolvers();
  const resume = Promise.withResolvers();
  f.auth.onDelete = async () => { entered.resolve(); await resume.promise; };
  const first = f.runJob('target');
  await entered.promise;
  assert.equal(f.job().status, 'running');
  assert.equal(f.job().nextAttemptAt.getTime(), f.job().leaseUntil.getTime());
  assert.equal(await f.runJob('target'), false);
  await f.retryDueJobs();
  assert.equal(f.auth.deleted.length, 1);
  resume.resolve();
  await first;
  assert.equal(f.job().status, 'completed');
});

test('a dispatched delete can outlive its lease, but stale workers start no further Auth calls', async () => {
  const f = fixture();
  await f.request(f.input());
  const entered = Promise.withResolvers();
  const resume = Promise.withResolvers();
  let calls = 0;
  f.auth.onDelete = async () => {
    if (++calls === 1) { entered.resolve(); await resume.promise; }
  };
  const stale = f.runJob('target');
  await entered.promise;
  const staleToken = f.job().leaseToken;
  f.advance(LIMITS.leaseMs + 1);
  // Timeouts do not kill a Cloud Run process or cancel an already dispatched RPC.
  await f.retryDueJobs();
  const completed = f.job();
  assert.equal(completed.status, 'completed');
  assert.notEqual(completed.leaseToken, staleToken);
  const checked = f.auth.checked.length;
  resume.resolve();
  await stale;
  assert.equal(f.auth.deleted.length, 2, 'The in-flight delete was not cancelled');
  assert.equal(f.auth.checked.length, checked, 'No new Auth get after losing the lease');
  assert.deepEqual(f.job(), completed);
  assert.equal(f.db.commits.flat().filter((op) => op.ref.path === ROOT).length, 1);
});

test('stale continuation after the Firestore auth-phase wait starts no Auth calls', async () => {
  // A longer test budget isolates ownership checks from the cooperative budget.
  const f = fixture({ budgetMs: LIMITS.leaseMs * 2 });
  await f.request(f.input());
  const entered = Promise.withResolvers();
  const resume = Promise.withResolvers();
  const transaction = f.db.runTransaction.bind(f.db);
  let held = false;
  f.db.runTransaction = async (callback) => {
    const result = await transaction(callback);
    if (result === 'auth' && !held) {
      held = true; entered.resolve(); await resume.promise;
    }
    return result;
  };
  const stale = f.runJob('target');
  await entered.promise;
  f.advance(LIMITS.leaseMs + 1);
  await f.retryDueJobs();
  const checked = f.auth.checked.length;
  const deleted = f.auth.deleted.length;
  const completed = f.job();
  resume.resolve();
  await stale;
  assert.equal(f.auth.checked.length, checked);
  assert.equal(f.auth.deleted.length, deleted);
  assert.deepEqual(f.job(), completed);
});

test('ownership is rechecked after an in-flight identity lookup before starting deletion', async () => {
  const f = fixture({ budgetMs: LIMITS.leaseMs * 2 });
  await f.request(f.input());
  const entered = Promise.withResolvers();
  const resume = Promise.withResolvers();
  let held = false;
  f.auth.onGet = async () => {
    if (!held) { held = true; entered.resolve(); await resume.promise; }
  };
  const stale = f.runJob('target');
  await entered.promise;
  assert.equal(f.auth.deleted.length, 0);
  f.advance(LIMITS.leaseMs + 1);
  await f.retryDueJobs();
  const completed = f.job();
  const checked = f.auth.checked.length;
  resume.resolve();
  await stale;
  assert.equal(f.auth.deleted.length, 1, 'Only the new lease owner may dispatch delete');
  assert.equal(f.auth.checked.length, checked);
  assert.deepEqual(f.job(), completed);
});

test('an already dispatched delete cannot protect prohibited administrator UID reuse', async () => {
  const f = fixture();
  await f.request(f.input());
  const entered = Promise.withResolvers();
  const resume = Promise.withResolvers();
  let held = false;
  f.auth.onDelete = async () => {
    if (!held) { held = true; entered.resolve(); await resume.promise; }
  };
  const stale = f.runJob('target');
  await entered.promise;
  f.advance(LIMITS.leaseMs + 1);
  await f.retryDueJobs();
  const completed = f.job();
  // Deliberately violate the operational contract to document the remaining risk.
  f.auth.users.add('target');
  f.auth.creationTime = new Date(f.now()).toUTCString();
  resume.resolve();
  await stale;
  assert.equal(f.auth.users.has('target'), false, 'In-flight Auth delete is UID-only, not conditional');
  assert.deepEqual(f.job(), completed, 'Firestore completion is still fenced');
});

test('later or invalid Auth creationTime fails closed before Auth deletion', async () => {
  for (const creationTime of [new Date(1_800_000_001_000).toUTCString(), undefined, 'invalid']) {
    const f = fixture();
    await f.request(f.input());
    f.auth.creationTime = creationTime;
    await f.runJob('target');
    assert.equal(f.auth.deleted.length, 0);
    assert.equal(f.job().status, 'pending');
    assert.equal(f.job().authTime, 1_800_000_000);
    assert.ok(f.db.data(ROOT));
    assert.deepEqual(f.logs, [Number.isFinite(Date.parse(creationTime))
      ? 'auth-identity-changed' : 'invalid-auth-identity']);
  }
});

test('creationTime comparison respects auth_time second precision', async () => {
  const f = fixture();
  await f.request(f.input());
  f.auth.creationTime = new Date(f.now() + 999).toISOString();
  await f.runJob('target');
  assert.equal(f.job().status, 'completed');
  assert.equal(f.job().authTime, undefined, 'Initial authentication metadata is removed on completion');
});

test('soft budget exhausted during Auth lookup yields before any mutation', async () => {
  const f = fixture();
  await f.request(f.input());
  f.auth.onGet = async () => { f.advance(LIMITS.budgetMs); };
  await f.runJob('target');
  assert.equal(f.auth.deleted.length, 0);
  assert.equal(f.auth.checked.length, 1);
  assert.equal(f.job().status, 'pending');
  assert.equal(f.job().phase, 'auth');
  assert.ok(f.db.data(ROOT));
  f.auth.onGet = null;
  await f.runJob('target');
  assert.equal(f.job().status, 'completed');
});

test('partial failure preserves atomic cursor, backs off, then resumes safely', async () => {
  const f = fixture({ pageSize: 2 });
  for (const id of ['a', 'b', 'c', 'd', 'e']) f.db.seed(`users/target/contacts/${id}`);
  await f.request(f.input());
  f.db.beforeCommit = (ops) => {
    if (ops.some((op) => op.kind === 'delete' && op.ref.path.endsWith('/contacts/c'))) {
      f.db.beforeCommit = null;
      throw { code: 14, message: 'PRIVATE tokens passwords document data' };
    }
  };
  await f.runJob('target');
  assert.equal(f.job().status, 'pending');
  assert.equal(f.job().cursor, 'users/target/contacts/b');
  assert.equal(f.db.data('users/target/contacts/a'), undefined);
  assert.ok(f.db.data('users/target/contacts/c'));
  assert.equal(f.job().nextAttemptAt.getTime(), f.now() + 60_000);
  assert.equal(f.auth.deleted.length, 0);
  assert.ok(f.db.data(ROOT));
  assert.deepEqual(f.logs, ['unavailable']);
  const queries = f.db.queryCount;
  await f.retryDueJobs();
  assert.equal(f.db.queryCount, queries + 1); // Only the scheduler's due query.
  assert.equal(await f.runJob('target'), false);
  await drain(f);
  assert.deepEqual([...f.db.documents.keys()], [JOB]);
});

test('Auth failures never delete root or mark completed; exponential backoff is capped', async () => {
  const f = fixture();
  await f.request(f.input());
  f.auth.deleteError = { code: 'auth/insufficient-permission', message: 'secret' };
  for (let attempt = 0; attempt < 12; attempt++) {
    await f.runJob('target');
    const delay = Math.min(60_000 * 2 ** attempt, 21_600_000);
    assert.equal(f.job().nextAttemptAt.getTime(), f.now() + delay);
    assert.equal(f.job().status, 'pending');
    assert.equal(f.job().expiresAt, undefined);
    assert.ok(f.db.data(ROOT));
    f.advance(delay);
  }
  f.auth.deleteError = null;
  await f.runJob('target');
  assert.equal(f.job().status, 'completed');
  assert.equal(f.db.data(ROOT), undefined);
});

test('Auth user-not-found is success, including retry after Auth succeeded but final commit failed', async () => {
  for (const initiallyMissing of [false, true]) {
    const f = fixture();
    if (initiallyMissing) f.auth.users.clear();
    await f.request(f.input());
    f.db.beforeCommit = (ops) => {
      if (ops.some((op) => op.ref.path === ROOT)) {
        f.db.beforeCommit = null;
        throw { code: 14 };
      }
    };
    await f.runJob('target');
    assert.equal(f.job().status, 'pending');
    assert.equal(f.auth.users.has('target'), false);
    assert.ok(f.db.data(ROOT));
    assert.equal(f.job().phase, 'auth');
    await drain(f);
    assert.equal(f.auth.deleted.length, initiallyMissing ? 0 : 1);
    assert.equal(f.db.data(ROOT), undefined);
  }
});

test('failed Auth absence verification leaves the root and gate intact', async () => {
  const f = fixture();
  await f.request(f.input());
  f.auth.onDelete = async () => { f.auth.getError = { code: 'auth/internal-error', message: 'PII' }; };
  await f.runJob('target');
  assert.equal(f.job().status, 'pending');
  assert.ok(f.db.data(ROOT));
  assert.equal(f.auth.users.has('target'), false);
  f.auth.getError = null;
  f.auth.onDelete = null;
  await drain(f);
});

test('sanity passes detect leftovers, restart cleanup, and never call Auth prematurely', async () => {
  const f = fixture({ maxPages: 5 });
  await f.request(f.input());
  await f.runJob('target');
  assert.equal(f.job().phase, 'verify:connections');
  // Simulate an out-of-band Admin writer. Client writes must be blocked by rules.
  f.db.seed('connections/unexpected', { uids: ['target', 'other'] });
  await f.runJob('target');
  assert.equal(f.job().phase, 'connections');
  assert.equal(f.job().failureCount, 1);
  assert.deepEqual(f.logs, ['verification-failed']);
  assert.equal(f.auth.deleted.length, 0);
  assert.ok(f.db.data(ROOT));
  await drain(f);
});

test('global verification catches a legacy orphan created after the cleanup pass', async () => {
  const f = fixture({ maxPages: 5 });
  await f.request(f.input());
  await f.runJob('target');
  assert.equal(f.job().phase, 'verify:connections');
  f.db.seed('users/orphan/links/target');
  await f.runJob('target');
  assert.equal(f.job().phase, 'connections');
  assert.deepEqual(f.logs, ['verification-failed']);
  assert.equal(f.auth.deleted.length, 0);
  await drain(f);
  assert.equal(f.db.data('users/orphan/links/target'), undefined);
});

test('an Auth user still present after delete cannot be marked completed', async () => {
  const f = fixture();
  await f.request(f.input());
  f.auth.deleteUser = async () => {};
  await f.runJob('target');
  assert.equal(f.job().status, 'pending');
  assert.ok(f.db.data(ROOT));
  assert.deepEqual(f.logs, ['auth-still-exists']);
});

test('completed and missing jobs are no-ops; duplicate acceptance does not extend TTL', async () => {
  const f = fixture();
  await f.request(f.input());
  await f.runJob('target');
  const completed = f.job();
  const queryCount = f.db.queryCount;
  const writeCount = f.db.commits.flat().length;
  f.advance(60_000);
  assert.equal(await f.runJob('target'), false);
  assert.equal(await f.runJob('missing'), false);
  assert.deepEqual(await f.request(f.input()), { accepted: true });
  assert.deepEqual(f.job(), completed);
  assert.equal(f.db.queryCount, queryCount);
  assert.equal(f.db.commits.flat().length, writeCount);
  await f.retryDueJobs();
  assert.equal(f.auth.deleted.length, 1);
  assert.equal(f.db.commits.flat().length, writeCount);
});

test('scheduler skips future retries, bounds jobs, and recovers a failed failure-checkpoint', async () => {
  const f = fixture({ retryBatchSize: 2 });
  await f.request(f.input());
  f.auth.deleteError = { code: 'auth/internal-error' };
  f.db.beforeCommit = (ops) => {
    if (ops.some((op) => op.data?.status === 'pending')) throw { code: 14 };
  };
  await f.runJob('target');
  assert.equal(f.job().status, 'running');
  assert.deepEqual(f.logs, ['auth/internal-error', 'unavailable']);
  await f.retryDueJobs();
  assert.equal(f.auth.deleted.length, 1);
  f.advance(LIMITS.leaseMs);
  f.db.beforeCommit = null;
  f.auth.deleteError = null;
  for (const uid of ['other1', 'other2', 'other3']) {
    const input = f.input(); input.auth.uid = uid;
    input.data.expectedUid = uid;
    f.auth.users.add(uid);
    await f.request(input);
  }
  await f.retryDueJobs();
  assert.equal(f.auth.deleted.length, 3); // Original failure plus two due jobs.
  await f.retryDueJobs();
  assert.equal(f.auth.deleted.length, 5);
  assert.equal(f.job().status, 'completed');
});

test('time budget yields without starting Auth and preserves the gate', async () => {
  const f = fixture({ budgetMs: 0 });
  await f.request(f.input());
  await f.runJob('target');
  assert.equal(f.job().status, 'pending');
  assert.equal(f.db.queryCount, 0);
  assert.equal(f.auth.deleted.length, 0);
  assert.ok(f.db.data(ROOT));
});

test('failure codes never echo arbitrary SDK messages, paths, tokens, or UIDs', () => {
  assert.equal(failureCode({ code: 'PII', message: 'password' }), 'internal');
  assert.equal(failureCode({ code: '__proto__' }), 'internal');
  assert.equal(failureCode({ code: 'constructor' }), 'internal');
  assert.equal(failureCode(new Error('users/private/links/token')), 'internal');
  assert.equal(failureCode({ code: 7 }), 'permission-denied');
});
