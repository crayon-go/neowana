import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { setGlobalOptions } from 'firebase-functions/v2';
import { logger } from 'firebase-functions';
import { createDeletionService, DeletionError, failureCode } from './deletion.js';
import { createConnectionNotice } from './connection-notice.js';
import { emulatorOptions } from './emulator-safety.js';

const local = process.env.FUNCTIONS_EMULATOR === 'true'
  || process.env.GCLOUD_PROJECT?.startsWith('demo-')
  || process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST;
initializeApp(local ? emulatorOptions() : undefined);
const region = 'asia-northeast3';
setGlobalOptions({
  minInstances: 0,
  cpu: 1,
  ...(!local ? { serviceAccount: 'neowana-deletion@neowana-2b09b.iam.gserviceaccount.com' } : {}),
});
const logFailure = (code) => logger.error('account-deletion-failure', { code });
const service = createDeletionService({ db: getFirestore(), auth: getAuth(), logFailure });

export const requestAccountDeletion = onCall({
  region, enforceAppCheck: false, timeoutSeconds: 30, memory: '256MiB',
  maxInstances: 2, concurrency: 4,
}, async (request) => {
  try {
    return await service.request(request);
  } catch (error) {
    if (error instanceof DeletionError) throw new HttpsError(error.code, error.code);
    logFailure(failureCode(error));
    throw new HttpsError('internal', 'Deletion request could not be accepted.');
  }
});

export const processAccountDeletion = onDocumentCreated({
  document: 'accountDeletionJobs/{uid}', region, retry: true,
  timeoutSeconds: 540, memory: '256MiB', maxInstances: 2, concurrency: 4,
}, async (event) => {
  try {
    await service.runJob(event.params.uid);
  } catch (error) {
    logFailure(failureCode(error));
    // Retry a failed acquisition without sending the original SDK error to platform logs.
    throw new Error('account-deletion-worker-failed');
  }
});

export const retryAccountDeletions = onSchedule({
  schedule: 'every 15 minutes', timeZone: 'Asia/Seoul', region,
  timeoutSeconds: 540, memory: '512MiB', maxInstances: 1, concurrency: 1,
}, async () => {
  try {
    await service.retryDueJobs();
  } catch (error) {
    logFailure(failureCode(error));
    throw new Error('account-deletion-retry-failed');
  }
});

const notifyConnection = createConnectionNotice({ db: getFirestore(), messaging: getMessaging() });

// A missed notice is not worth a duplicate, so failures are not retried.
export const notifyInviterOnConnection = onDocumentCreated({
  document: 'connections/{id}', region, retry: false,
  timeoutSeconds: 30, memory: '256MiB', maxInstances: 2, concurrency: 8,
  ...(!local ? { serviceAccount: 'neowana-push@neowana-2b09b.iam.gserviceaccount.com' } : {}),
}, async (event) => {
  try {
    const outcome = await notifyConnection(event.data?.data());
    logger.info('connection-notice', { outcome });
  } catch (error) {
    const code = String(error?.code ?? '');
    logger.error('connection-notice-failure', {
      code: code.startsWith('messaging/') ? code : failureCode(error),
    });
  }
});
