import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { setTimeout as sleep } from 'node:timers/promises';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { DEMO_PROJECT, emulatorOptions } from '../src/emulator-safety.js';
import { failureCode, LIMITS } from '../src/deletion.js';

// This .mjs is deliberately excluded from the ordinary *.test.js unit-test glob.
// All guards run before any Admin app or HTTP client is created.
const options = emulatorOptions();
if (process.env.FUNCTIONS_EMULATOR_HOST !== '127.0.0.1:5001') {
  throw new Error('An explicit loopback Functions emulator host is required.');
}
const authOrigin = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
const firestoreOrigin = `http://${process.env.FIRESTORE_EMULATOR_HOST}`;
const functionsOrigin = `http://${process.env.FUNCTIONS_EMULATOR_HOST}`;
const endpoint = `${functionsOrigin}/${DEMO_PROJECT}/asia-northeast3/requestAccountDeletion`;
const allowedOrigins = new Set([authOrigin, firestoreOrigin, functionsOrigin]);

async function localFetch(url, init = {}) {
  if (!allowedOrigins.has(new URL(url).origin)) throw new Error('Non-emulator HTTP request refused.');
  return fetch(url, { ...init, redirect: 'error', signal: AbortSignal.timeout(30_000) });
}

async function identity(method, data) {
  const response = await localFetch(
    `${authOrigin}/identitytoolkit.googleapis.com/v1/accounts:${method}?key=demo-only`, {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(data),
    });
  assert.equal(response.status, 200, 'Auth emulator operation must succeed');
  const session = await response.json();
  assert.equal(typeof session.idToken, 'string', 'Auth emulator must return an ID token');
  return session;
}

function claims(token) {
  return JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString());
}

async function callable(token, data, expectedHttp = 200, expectedCode) {
  const response = await localFetch(endpoint, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify({ data }),
  });
  assert.equal(response.status, expectedHttp, 'Callable HTTP status');
  const body = await response.json();
  if (expectedCode) assert.equal(body.error?.status, expectedCode, 'Callable error code');
  else {
    assert.equal(body.result?.accepted, true, 'Callable must acknowledge acceptance');
    assert.deepEqual(Object.keys(body.result), ['accepted'], 'Response must not expose job contents');
  }
}

async function clientDocument(path, token, method = 'GET', fields) {
  return localFetch(`${firestoreOrigin}/v1/projects/${DEMO_PROJECT}/databases/(default)/documents/${path}`, {
    method, headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    ...(fields ? { body: JSON.stringify({ fields }) } : {}),
  });
}

test('demo-neowana: real callable -> created trigger -> complete deletion and retained gate',
  { timeout: 480_000 }, async (t) => {
    const started = Date.now();
    const app = initializeApp(options, 'account-deletion-emulator-integration');
    const db = getFirestore(app);
    const auth = getAuth(app);
    let stage = 'initial endpoint and real authentication';
    try {
      await callable(null, { expectedUid: 'unauthenticated' }, 401, 'UNAUTHENTICATED');
      const probe = await identity('signUp', { returnSecureToken: true });
      await callable(probe.idToken, { expectedUid: probe.localId });
      const probeJob = db.doc(`accountDeletionJobs/${probe.localId}`);
      for (let attempt = 0; attempt < 60; attempt++) {
        if ((await probeJob.get()).data()?.status === 'completed') break;
        await sleep(250);
      }
      assert.equal((await probeJob.get()).data()?.status, 'completed',
        'Preflight trigger must finish even when the profile never existed');
      await assert.rejects(auth.getUser(probe.localId), { code: 'auth/user-not-found' });
      const password = randomBytes(24).toString('base64url');
      const email = `fixture-${randomBytes(8).toString('hex')}@example.invalid`;
      const signup = await identity('signUp', { email, password, returnSecureToken: true });
      const login = await identity('signInWithPassword', { email, password, returnSecureToken: true });
      const uid = login.localId;
      const payload = { expectedUid: uid };
      assert.ok(uid === signup.localId, 'Signup/signin must address the same synthetic user');
      assert.equal(claims(login.idToken).aud, DEMO_PROJECT, 'ID token must belong to demo project');
      const jobRef = db.doc(`accountDeletionJobs/${uid}`);
      const rootRef = db.doc(`users/${uid}`);
      for (const data of [null, [], {}, { uid: 'another-synthetic-user' },
        { expectedUid: 123 }, { ...payload, extra: true }]) {
        await callable(login.idToken, data, 400, 'INVALID_ARGUMENT');
      }
      // The SDK can select account B's token after the UI confirmed account A.
      const switched = await identity('signUp', { returnSecureToken: true });
      await callable(switched.idToken, payload, 403, 'PERMISSION_DENIED');
      await callable(login.idToken, { expectedUid: switched.localId }, 403, 'PERMISSION_DENIED');
      assert.equal((await db.doc(`accountDeletionJobs/${switched.localId}`).get()).exists,
        false, 'Account switch must not create a job for the selected token account');
      assert.equal((await jobRef.get()).exists, false, 'Rejected requests must not create a job');

      stage = 'synthetic fixtures and active-user rules control';
      const fixtures = new Map([[rootRef.path, { name: 'Fixture' }]]);
      for (let i = 0; i < 451; i++) fixtures.set(`users/${uid}/contacts/c${i}`, { name: 'Fixture' });
      for (let i = 0; i < 251; i++) {
        // Reciprocal links, connections without matching mirrors, old invitations,
        // and one-sided links whose owner profile and original connection are absent.
        fixtures.set(`users/${uid}/links/reciprocal${i}`, { name: 'Fixture' });
        fixtures.set(`users/reciprocal${i}/links/${uid}`, { name: 'Fixture' });
        fixtures.set(`users/orphan${i}/links/${uid}`, { name: 'Fixture' });
        fixtures.set(`connections/missing-mirror${i}`, { uids: [uid, `member${i}`] });
        fixtures.set(`inviteCodes/old-code${i}`, { ownerUid: uid, ownerName: 'Fixture' });
      }
      const preserved = new Map([
        ['users/unrelated', { name: 'Unrelated' }],
        ['connections/unrelated', { uids: ['unrelated', 'someone-else'] }],
        ['inviteCodes/UNRELATED', { ownerUid: 'unrelated' }],
        [`groups/not-users/links/${uid}`, { marker: 'wrong-root' }],
        [`users/unrelated/nested/deeper/links/${uid}`, { marker: 'wrong-depth' }],
      ]);
      for (let i = 0; i < 201; i++) preserved.set(`users/unrelated/links/other${i}`, { marker: i });
      const entries = [...fixtures, ...preserved];
      for (let offset = 0; offset < entries.length; offset += 400) {
        const batch = db.batch();
        for (const [path, data] of entries.slice(offset, offset + 400)) batch.set(db.doc(path), data);
        await batch.commit();
      }
      const activeWrite = await clientDocument(rootRef.path, login.idToken, 'PATCH',
        { name: { stringValue: 'Fixture' } });
      assert.equal(activeWrite.status, 200, 'Active owner profile write is allowed before gate');
      const directDelete = await clientDocument(rootRef.path, login.idToken, 'DELETE');
      assert.equal(directDelete.status, 403, 'Even active users cannot directly delete the root');
      assert.equal((await clientDocument(jobRef.path, login.idToken)).status, 403, 'Client job reads denied');
      assert.equal((await clientDocument(jobRef.path, login.idToken, 'PATCH', {
        status: { stringValue: 'completed' },
      })).status, 403, 'Client job writes denied');

      stage = 'real elapsed stale auth and token-refresh check';
      // Wait on a genuine Auth emulator session instead of editing JWT claims or
      // mocking callable auth. Refresh must update iat without updating auth_time.
      const staleAt = (claims(login.idToken).auth_time + 301) * 1000;
      console.info('Demo integration: waiting for genuine auth_time to exceed five minutes; no tokens logged.');
      await sleep(Math.max(0, staleAt - Date.now()));
      const refreshResponse = await localFetch(
        `${authOrigin}/securetoken.googleapis.com/v1/token?key=demo-only`, {
          method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
          body: new URLSearchParams({ grant_type: 'refresh_token', refresh_token: login.refreshToken }),
        });
      assert.equal(refreshResponse.status, 200, 'Real refresh operation succeeds');
      const refreshed = await refreshResponse.json();
      assert.equal(claims(refreshed.id_token).auth_time, claims(login.idToken).auth_time,
        'Refresh must not reauthenticate');
      assert.ok(claims(refreshed.id_token).iat > claims(login.idToken).iat, 'Refreshed iat must be newer');
      await callable(login.idToken, payload, 400, 'FAILED_PRECONDITION');
      await callable(refreshed.id_token, payload, 400, 'FAILED_PRECONDITION');
      assert.equal((await jobRef.get()).exists, false, 'Stale requests must not create a job');

      stage = 'reauthentication, duplicate acceptance, and real creation trigger';
      const fresh = await identity('signInWithPassword', { email, password, returnSecureToken: true });
      assert.ok(claims(fresh.idToken).auth_time > claims(login.idToken).auth_time,
        'Provider sign-in must update auth_time');
      const acceptedAt = Date.now();
      await Promise.all([callable(fresh.idToken, payload), callable(fresh.idToken, payload)]);
      assert.equal((await jobRef.get()).exists, true, 'Acceptance must imply a durable job');
      let job;
      while (Date.now() - acceptedAt < 90_000) {
        job = (await jobRef.get()).data();
        if (job?.status === 'completed') break;
        await sleep(250);
      }
      assert.equal(job?.status, 'completed', 'Creation trigger must finish within the integration timeout');
      const completedMs = Date.now() - acceptedAt;

      stage = 'absence, unrelated preservation, minimal retained job, completion idempotency';
      for (let offset = 0; offset < fixtures.size; offset += 200) {
        const snapshots = await db.getAll(...[...fixtures.keys()].slice(offset, offset + 200).map((path) => db.doc(path)));
        assert.equal(snapshots.filter((doc) => doc.exists).length, 0, 'Every target fixture must be absent');
      }
      const survivors = await db.getAll(...[...preserved.keys()].map((path) => db.doc(path)));
      for (const doc of survivors) assert.deepEqual(doc.data(), preserved.get(doc.ref.path), 'Unrelated fixture unchanged');
      await assert.rejects(auth.getUser(uid), { code: 'auth/user-not-found' });
      assert.ok((await auth.getUser(switched.localId)).uid === switched.localId,
        'The other account must remain intact after the rejected switch');
      assert.deepEqual(Object.keys(job).sort(), [
        'status', 'phase', 'cursor', 'requestedAt', 'lastAttemptAt', 'leaseUntil',
        'failureCount', 'completedAt', 'expiresAt',
      ].sort(), 'Only minimal completion metadata remains');
      assert.ok(job.expiresAt.toMillis() >= job.completedAt.toMillis() + LIMITS.retentionMs,
        'Completed gate must be retained for at least thirty days');
      const completedVersion = (await jobRef.get()).updateTime.toMillis();
      await callable(fresh.idToken, payload);
      assert.equal((await jobRef.get()).updateTime.toMillis(), completedVersion,
        'Post-completion duplicate must not modify or extend the job');

      stage = 'completed-job rules gate with a still-valid residual ID token';
      // Reading the missing root proves the emulator still accepts this Auth token.
      // The following 403 is therefore a rules gate, not an expired-token failure.
      assert.equal((await clientDocument(rootRef.path, fresh.idToken)).status, 404,
        'Residual authenticated token can get its missing profile');
      assert.equal((await clientDocument(rootRef.path, fresh.idToken, 'PATCH', {
        name: { stringValue: 'Fixture' },
      })).status, 403, 'Completed gate blocks profile recreation');
      assert.equal((await clientDocument(`users/${uid}/contacts/recreated`, fresh.idToken, 'PATCH', {
        name: { stringValue: 'Fixture' },
      })).status, 403, 'Completed gate blocks contact recreation');
      assert.equal((await clientDocument(jobRef.path, fresh.idToken)).status, 403, 'Completed job remains private');
      assert.equal((await clientDocument(jobRef.path, fresh.idToken, 'DELETE')).status, 403,
        'Residual token cannot delete its gate');
      assert.equal((await rootRef.get()).exists, false, 'Root remains absent after rejected writes');
      assert.equal((await jobRef.get()).updateTime.toMillis(), completedVersion, 'Gate remains unchanged');
      t.diagnostic(JSON.stringify({
        project: DEMO_PROJECT, endpoint, elapsedMs: Date.now() - started, cleanupMs: completedMs,
        deletedFixtureDocuments: fixtures.size, preservedDocuments: preserved.size,
        jobStatus: job.status, authAbsent: true, rootAbsent: true,
        callableRejections: [401, 400, 403], rulesRejection: 403, accountSwitchBlocked: true,
      }));
    } catch (error) {
      // SDK errors can contain URLs/headers. Never forward their message or cause.
      if (error instanceof assert.AssertionError) throw error;
      throw new Error(`Demo integration failed during ${stage}: ${failureCode(error)}`);
    } finally {
      await db.terminate();
      await deleteApp(app);
    }
  });
