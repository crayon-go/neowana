// No emulator or credentials needed: --check-target exits before SDK initialization.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const config = JSON.parse(readFileSync('firebase.rules-test.json', 'utf8'));
assert.equal(config.emulators.firestore.host, '127.0.0.1');
assert.equal(config.emulators.firestore.port, 18080);
assert.equal(config.emulators.firestore.websocketPort, 19150);
assert.equal(config.emulators.hub.host, '127.0.0.1');
assert.equal(config.emulators.hub.port, 14400);
assert.equal(config.emulators.logging.host, '127.0.0.1');
assert.equal(config.emulators.logging.port, 14500);
assert.equal(config.emulators.ui.enabled, false);
assert.equal(config.firestore.rules, 'firestore.rules');

const base = { ...process.env };
for (const key of ['GCLOUD_PROJECT', 'GOOGLE_CLOUD_PROJECT', 'FIREBASE_PROJECT_ID',
  'FIRESTORE_EMULATOR_HOST', 'FIREBASE_CONFIG', 'FIREBASE_EMULATOR_HUB']) delete base[key];
base.GCLOUD_PROJECT = 'demo-neowana';
base.FIRESTORE_EMULATOR_HOST = '127.0.0.1:18080';
const cases = [
  ['explicit local demo', {}, true],
  ['explicit isolated hub', { FIREBASE_EMULATOR_HUB: '127.0.0.1:14400' }, true],
  ['missing project', { GCLOUD_PROJECT: undefined }],
  ['wrong project', { GCLOUD_PROJECT: 'demo-wrong' }],
  ['missing emulator host', { FIRESTORE_EMULATOR_HOST: undefined }],
  ['remote emulator host', { FIRESTORE_EMULATOR_HOST: 'example.invalid:18080' }],
  ['development emulator rejected', { FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080' }],
  ['wrong port', { FIRESTORE_EMULATOR_HOST: '127.0.0.1:18081' }],
  ['conflicting Google project', { GOOGLE_CLOUD_PROJECT: 'demo-wrong' }],
  ['conflicting Firebase project', { FIREBASE_PROJECT_ID: 'demo-wrong' }],
  ['conflicting config', { FIREBASE_CONFIG: '{"projectId":"demo-wrong"}' }],
  ['malformed config', { FIREBASE_CONFIG: 'invalid-json' }],
  ['remote hub', { FIREBASE_EMULATOR_HUB: 'example.invalid:14400' }],
  ['development hub rejected', { FIREBASE_EMULATOR_HUB: '127.0.0.1:4400' }],
];
let passed = 0;
for (const entry of ['test.mjs', 'audit_stage1.mjs', 'stage6_contacts_test.mjs']) {
  for (const [label, overrides, allowed = false] of cases) {
    const env = { ...base, ...overrides };
    for (const key of Object.keys(env)) if (env[key] === undefined) delete env[key];
    const result = spawnSync(process.execPath, [`tool/rules_test/${entry}`, '--check-target'], {
      env, encoding: 'utf8', timeout: 10000,
    });
    assert.ifError(result.error);
    assert.equal(result.status, allowed ? 0 : 1, `${entry}: ${label}`);
    assert.equal(result.stdout.includes('TARGET VERIFIED'), allowed, `${entry}: ${label}`);
    console.log(`PASS: ${entry}: ${label}`);
    passed++;
  }
}
console.log(`\n${passed} guard checks passed`);
