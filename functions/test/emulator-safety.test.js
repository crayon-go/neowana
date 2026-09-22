import test from 'node:test';
import assert from 'node:assert/strict';
import { emulatorOptions } from '../src/emulator-safety.js';

const safe = {
  GCLOUD_PROJECT: 'demo-neowana',
  FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080',
  FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099',
};

test('emulator guard rejects missing, live, inconsistent, remote, and credentialed environments', () => {
  for (const patch of [
    { GCLOUD_PROJECT: undefined }, { GCLOUD_PROJECT: 'live-project' },
    { GCLOUD_PROJECT: 'demo-another' }, { GOOGLE_CLOUD_PROJECT: 'live-project' },
    { GCP_PROJECT: 'live-project' }, { GOOGLE_APPLICATION_CREDENTIALS: '/not/read.json' },
    { FIREBASE_TOKEN: 'not-used' }, { FIRESTORE_EMULATOR_HOST: undefined },
    { FIRESTORE_EMULATOR_HOST: 'firestore.googleapis.com:443' },
    { FIRESTORE_EMULATOR_HOST: '127.0.0.1:8081' },
    { FIREBASE_AUTH_EMULATOR_HOST: undefined },
    { FIREBASE_AUTH_EMULATOR_HOST: 'localhost.example.invalid:9099' },
    { FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099@remote.invalid' },
    { FIREBASE_CONFIG: '/not/read.json' },
    { FIREBASE_CONFIG: '{"projectId":"live-project"}' },
  ]) assert.throws(() => emulatorOptions({ ...safe, ...patch }));
});

test('emulator guard explicitly supplies a demo project and non-ADC emulator credential', async () => {
  const options = emulatorOptions(safe);
  assert.equal(options.projectId, 'demo-neowana');
  assert.equal((await options.credential.getAccessToken()).access_token, 'owner');
});
