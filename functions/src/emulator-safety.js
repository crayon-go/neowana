import { generateKeyPairSync } from 'node:crypto';
import { cert } from 'firebase-admin/app';

export const DEMO_PROJECT = 'demo-neowana';

// Shared by the Functions emulator process and integration harness. Never use ADC
// or silently fall through to live endpoints when an emulator variable is missing.
export function emulatorOptions(env = process.env) {
  if (env.GCLOUD_PROJECT !== DEMO_PROJECT
      || (env.GOOGLE_CLOUD_PROJECT && env.GOOGLE_CLOUD_PROJECT !== DEMO_PROJECT)
      || (env.GCP_PROJECT && env.GCP_PROJECT !== DEMO_PROJECT)) {
    throw new Error('Emulators require the explicit demo-neowana project.');
  }
  if (env.GOOGLE_APPLICATION_CREDENTIALS || env.FIREBASE_TOKEN) {
    throw new Error('Credentials must not be supplied to emulator tests.');
  }
  for (const [key, port] of [
    ['FIRESTORE_EMULATOR_HOST', 8080], ['FIREBASE_AUTH_EMULATOR_HOST', 9099],
  ]) {
    if (![ `127.0.0.1:${port}`, `localhost:${port}` ].includes(env[key])) {
      throw new Error(`Missing or unsafe ${key}.`);
    }
  }
  if (env.FIREBASE_CONFIG) {
    let config;
    try { config = JSON.parse(env.FIREBASE_CONFIG); } catch {
      throw new Error('Emulator FIREBASE_CONFIG must be explicit JSON.');
    }
    if (config.projectId !== DEMO_PROJECT) throw new Error('Unsafe emulator FIREBASE_CONFIG project.');
  }
  // Firestore trigger snapshot decoding requires a native Admin credential class.
  // Generate an unregistered key in memory only; never read ADC or a key file.
  const { privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048, privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  });
  const credential = cert({
    projectId: DEMO_PROJECT, clientEmail: 'emulator@demo-neowana.invalid', privateKey,
  });
  // Public emulator sentinel prevents any OAuth token exchange. Firestore uses
  // insecure gRPC to the guarded emulator host instead of credential discovery.
  credential.getAccessToken = async () => ({ access_token: 'owner', expires_in: 3600 });
  return { projectId: DEMO_PROJECT, credential };
}
