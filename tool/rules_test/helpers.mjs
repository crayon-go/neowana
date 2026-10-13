import assert from 'node:assert/strict';
import { randomUUID, randomInt } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, writeBatch, serverTimestamp, setLogLevel } from 'firebase/firestore';

const projectId = 'demo-neowana';
assert.equal(process.env.GCLOUD_PROJECT, projectId);
assert.equal(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:18080');
for (const key of ['GOOGLE_CLOUD_PROJECT', 'FIREBASE_PROJECT_ID']) {
  if (process.env[key] !== undefined) assert.equal(process.env[key], projectId);
}
if (process.env.FIREBASE_CONFIG !== undefined) {
  let config;
  try { config = JSON.parse(process.env.FIREBASE_CONFIG); }
  catch { throw new Error('FIREBASE_CONFIG must be valid JSON (value redacted)'); }
  assert.equal(config.projectId, projectId);
}
if (process.env.FIREBASE_EMULATOR_HUB !== undefined) assert.equal(process.env.FIREBASE_EMULATOR_HUB, '127.0.0.1:14400');
console.log('TARGET VERIFIED: demo-neowana / 127.0.0.1:18080');
if (process.argv.includes('--check-target')) process.exit(0);
// Expected permission denials are asserted below; avoid noisy SDK request logs.
setLogLevel('silent');

export const env = await initializeTestEnvironment({
  projectId, firestore: { host: '127.0.0.1', port: 18080, rules: readFileSync('firestore.rules', 'utf8') },
});
export const db = (uid) => env.authenticatedContext(uid).firestore();
export const anon = () => env.unauthenticatedContext().firestore();
export const card = (name = 'Name') => ({ name, gan: 0, yearZhi: 0, elements: [2, 2, 2, 1, 1] });
export const connId = (a, b) => [a, b].sort().join('_');
export const link = (d, a, b) => doc(d, 'users', a, 'links', b);
const prefix = randomUUID();
let serial = 0;
let codeSerial = randomInt(32 ** 6);
export const uid = () => `${prefix}_${serial++}`;
export const code = () => {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let n = codeSerial++;
  return Array.from({ length: 6 }, () => { const c = alphabet[n % alphabet.length]; n = Math.floor(n / alphabet.length); return c; }).join('');
};
let passed = 0;
let failed = 0;
export async function check(label, operation) {
  try { await operation(); passed++; console.log(`PASS: ${label}`); }
  catch (error) { failed++; console.error(`FAIL: ${label} (${error.code || error.name}: ${error.message})`); }
}
export async function finish() {
  await env.cleanup();
  console.log(`\n${passed} passed, ${failed} failed`);
  process.exitCode = failed === 0 ? 0 : 1;
}
export const denied = (operation) => assert.rejects(operation, { code: 'permission-denied' });
export async function user(id = uid(), name = 'Name') {
  await setDoc(doc(db(id), 'users', id), { name, card: card(name), birth: '2000-01-01', gender: 'unspecified', birthHour: null, lunar: false });
  return id;
}
export async function invite(owner, value = code(), name = 'Name') {
  const d = db(owner); const batch = writeBatch(d);
  batch.update(doc(d, 'users', owner), { inviteCode: value });
  batch.set(doc(d, 'inviteCodes', value), { ownerUid: owner, ownerName: name, ownerCard: card(name), createdAt: serverTimestamp() });
  await batch.commit();
  return value;
}
export function connectBatch(a, b, value, mask = 7, mutate = () => {}, actor = b) {
  const d = db(actor);
  const data = [
    { uids: [a, b].sort(), inviteCode: value, createdAt: serverTimestamp() },
    { name: 'Name', card: card(), createdAt: serverTimestamp() },
    { name: 'Name', card: card(), createdAt: serverTimestamp() },
  ];
  mutate(data);
  const batch = writeBatch(d);
  [doc(d, 'connections', connId(a, b)), link(d, a, b), link(d, b, a)].forEach((ref, i) => {
    if (mask & (1 << i)) batch.set(ref, data[i]);
  });
  return batch;
}
export async function pair(connected = true) {
  const a = await user(); const b = await user(); const value = await invite(a);
  if (connected) await connectBatch(a, b, value).commit();
  return [a, b, value];
}
export function disconnect(a, b, mask = 7, actor = a) {
  const d = db(actor); const batch = writeBatch(d);
  [doc(d, 'connections', connId(a, b)), link(d, a, b), link(d, b, a)].forEach((ref, i) => {
    if (mask & (1 << i)) batch.delete(ref);
  });
  return batch.commit();
}
export async function admin(operation) {
  await env.withSecurityRulesDisabled((context) => operation(context.firestore()));
}
