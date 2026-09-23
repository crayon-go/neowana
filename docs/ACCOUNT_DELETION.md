# Account Deletion Operations

## Scope and Current Verification

This implementation is local-only until separately approved for release. No deployment,
billing change, production data access, credentials download, or destructive migration
is authorized by this work. Do not run deployment or production cleanup commands as
part of local verification.

The Functions source, 30 local unit/guard/dependency checks, and a separate real
Auth/Firestore/Functions emulator integration have passed. The default unit suite
does not initialize Firebase or contact emulators. The separate integration runs
only against `demo-neowana`, with synthetic records and no ADC. It verifies the real
callable, creation trigger, cleanup, Auth absence, and selected client security rules.
Neither suite proves production IAM, Eventarc/Scheduler delivery, runtime deadlines,
index enforcement, TTL execution, or an already deployed deletion service.

Rules and client changes are owned by the parent integration task. All release gates
below must be satisfied together. Without the rules gate, the scans cannot guarantee
complete deletion.

## Client Contract

| Item | Contract |
| --- | --- |
| Callable | `requestAccountDeletion` |
| Region | `asia-northeast3` |
| SDK input | Exactly `{ "expectedUid": "<confirmed account UID>" }`; no other keys |
| SDK response data | `{ "accepted": true }` |
| Raw callable HTTP body | `{ "data": { "expectedUid": "<confirmed account UID>" } }` |
| Raw success envelope | `{ "result": { "accepted": true } }` |
| Authentication | Required; UID comes only from verified callable auth context |
| Recent authentication | Numeric integer `auth_time`, not future, at most 300 seconds old |
| App Check | `enforceAppCheck: false`; the current app has no App Check setup |

Use `FirebaseFunctions.instanceFor(region: 'asia-northeast3')` in Flutter. The Firebase
callable SDK supplies the Auth token. Reauthenticate with the user's provider, then
obtain a refreshed ID token containing the new `auth_time` before calling. A new `iat`
from a normal token refresh does not qualify as reauthentication.

Capture `expectedUid` from the account the user confirmed. The callable requires
it to equal the verified token's UID before reading or creating any job. It is
only a precondition, NEVER the deletion target: the target always comes from
`request.auth.uid`. A local UID check alone is insufficient because FlutterFire can
select account B's token after the UI checked account A. Mismatches return
`permission-denied`, without creating a job for either account. Empty objects,
non-string/missing `expectedUid`, legacy `uid`, and extra keys are invalid. This
stage is unshipped; there is no compatibility fallback to the old empty payload.

Errors are `unauthenticated`, `invalid-argument`, `permission-denied` (account mismatch),
`failed-precondition` (reauthenticate), or a sanitized `internal` for an acceptance
failure. If the response is lost after the job commits, retry the same authenticated
request with the same confirmed `expectedUid`. Existing jobs, including
completed jobs, return the same acceptance without resetting progress or extending TTL.
Recent authentication is required even for a duplicate request.

Callable HTTP statuses follow the Firebase protocol: `401 UNAUTHENTICATED`,
`400 INVALID_ARGUMENT`, `400 FAILED_PRECONDITION`, and `403 PERMISSION_DENIED`
for an `expectedUid` mismatch. They are not all HTTP 403.
Firestore client writes rejected by security rules return HTTP 403.

Acceptance means the UID-bound gate was durably committed, NOT that deletion has
finished. After acceptance, stop profile/contact/link/invite writes and sign out
locally; do not call direct Firestore root deletion or client Auth `delete()` as a
fallback. Do not offer cancellation: some data may already be irreversibly deleted.
Clients cannot read or write jobs, and this change adds no public status endpoint.
If acceptance fails, do not report that deletion has completed or been accepted.

## Job State and Worker

Jobs live at `accountDeletionJobs/{uid}`; there is one job per authenticated UID.
The callable creates one pending job atomically, then returns without running cleanup.
The document's existence, not its status, is the rules gate.

| Field | Meaning |
| --- | --- |
| `status` | `pending`, `running`, or `completed` |
| `requestedAt` | Time the first request was committed |
| `authTime` | First request's verified authentication time in seconds; removed on completion |
| `lastAttemptAt` | Last successful worker lease acquisition, initially null |
| `nextAttemptAt` | Due time; running jobs use their lease expiry; absent on completion |
| `leaseUntil`, `leaseToken` | Fixed 12-minute exclusive lease and random fencing token |
| `phase`, `cursor` | Current pass and last scanned full document path, or null cursor |
| `failureCount` | Consecutive failed invocations; successful yield/completion resets it |
| `completedAt`, `expiresAt` | Only present after successful finalization |

`processAccountDeletion` is a Firestore document-created trigger. Delivery can be
duplicated. `retryAccountDeletions` runs every 15 minutes and fetches at most four
due jobs in parallel. It discovers both pending jobs and crashed/expired running
jobs via the single-field `nextAttemptAt <= now` query. Completed jobs omit that
field. Keep its automatic ascending single-field index enabled; no composite index
is required by the new queries under the repository's default index configuration.

Each worker invocation reads at most 20 scan pages of at most 200 documents. All
Functions are in `asia-northeast3`. Workers have a configured 540-second timeout and a
420-second soft budget. Trigger memory is 256 MiB, concurrency 4, max instances 10;
the scheduler has 512 MiB, concurrency 1, max instances 1. The callable has 256 MiB,
a 30-second timeout, and max instances 10. Cleanup progress can require many
15-minute ticks on a large dataset. The global legacy scan is deliberately bounded,
but total cost is proportional to all `links` documents, twice per deletion.

Every deletion page and its cursor/phase checkpoint commit in one Firestore
transaction that reads and checks the current job's lease token. A takeover changes
that token, so stale Firestore writes conflict or become no-ops. Page transactions
also recheck lease expiry after the query returns. Leases are not renewed. The
configured Cloud Run/Functions timeout DOES NOT guarantee that the process stops;
neither lease duration nor timeout is proof that an old Auth request is finished.

Before the identity lookup, immediately before `deleteUser`, and before the next
`getUser`, the worker rereads the job and checks running status, lease token, lease
expiry, `auth` phase, and its cooperative time budget. If it lost ownership or its
budget, it starts no further Auth operation. Final root deletion and job completion
are independently fenced in a Firestore transaction. These checks do not make
Firestore and Auth atomic: a process can pause after a check, or an Auth request
can remain in flight across expiry/takeover. See the mandatory limitations below.

### Auth Safety Limits

Before mutation, `getUser` supplies `metadata.creationTime`. If that value is
missing/invalid, deletion fails closed with `invalid-auth-identity`. If its second
is later than the first request's verified `authTime`, it fails closed with
`auth-identity-changed`. Both leave the root and unfinished gate in place and use
the normal backoff. This catches ordinary UID recreation before lookup without
adding an Auth lookup to callable acceptance. The initial `authTime` is immutable
across duplicate requests and removed when completion commits.

This is a mitigation, not an exact identity-generation fence. `auth_time` has
second precision; same-second recreation, imported/backdated metadata, and any
recreation after the lookup are not reliably distinguishable. The public Admin
`deleteUser(uid)` and `getUser(uid)` APIs have no per-call timeout/AbortSignal or
conditional creation-time parameter. Internal transport timeouts are not a
cancellation proof and are not modified. `Promise.race` would only stop waiting;
it cannot cancel a dispatched server mutation. An already dispatched delete may
finish after takeover or even after another worker completed the job.

**Administrators and all privileged writers MUST NOT recreate, import, or reuse a
UID during deletion or while its retained job exists, including completed jobs.**
Repeated deletion is idempotent only for the same, unreused UID identity. Firestore
rules gate client data writes, not privileged Auth operations. Prefer never reusing
UIDs at all. TTL expiry alone is not authorization to reuse an old UID. A dedicated
unit test deliberately violates this rule and demonstrates that an in-flight
UID-only Auth delete can affect the recreated account; this residual risk is NOT
claimed solved by leases, creation-time checks, or runtime limits.

A normal page-budget yield becomes immediately due for the next scheduler tick.
Failures retain the last committed cursor and use exponential backoff: 1, 2, 4, ...
minutes, capped at six hours. The scheduler cadence rounds actual retry latency up.
If even the failure checkpoint fails, the running job becomes due at lease expiry.
A killed invocation is recovered the same way. Do not manually remove jobs to retry.

## Deletion Order and Coverage

1. Query `connections` where `uids` array-contains the UID, regardless of own mirrors.
2. Delete all `users/{uid}/contacts` and all `users/{uid}/links`.
3. Query every `inviteCodes` document where `ownerUid == uid`; do not trust the single current profile invite code.
4. Scan global `collectionGroup('links')` ordered by document ID, with a full-path cursor. Delete only exact `users/{anyOwner}/links/{uid}` paths. This includes one-sided mirrors and subcollections whose parent profile no longer exists, without relying on connections or own links.
5. Repeat all five query passes in verification mode, including a complete paginated global scan. Any leftover target restarts cleanup with backoff, without deleting Auth or the root.
6. Under a freshly checked lease, look up the Auth user and validate creation time against the original `authTime`. If present, reread the job before deleting it. `auth/user-not-found` is success and a known-missing user is not blindly deleted again. Reread the job before the absence-verification `getUser`; other failures preserve the root and job gate for retry.
7. Atomically delete `users/{uid}` and mark the job completed with its retention timestamp. A failure leaves the job unfinished; a retry safely repeats Auth deletion.

Page queries use empty field projections. They need paths, not private profile,
contact, invite, or other-user link contents. Root deletion does not load profile
contents. Do not log document snapshots, UIDs, paths, credentials, passwords, tokens,
request bodies, or raw SDK error messages/stacks. Application failure logs contain
only a fixed message and an allowlisted code. The gate necessarily retains the UID
in its document ID, and the in-progress cursor contains document paths; treat the
job collection as sensitive administrative metadata.

This covers the current documented Firestore schema and Firebase Auth, not unknown
future subcollections, Storage uploads, analytics, backups, external providers, or
data exports. Add explicit cleanup and verification phases before introducing new
account-owned stores. Do not run unrelated privileged Admin writers or migrations
that recreate data for deleting UIDs; Admin bypasses security rules. Concurrent
unrelated link writes are safe, but related writes must be blocked for scan cursors
and verification to be meaningful.

## Deployment Status

The initial implementation/integration evidence below is historical. The separately
authorized 2026-09-22 production deployment and remaining verification items are
recorded in [the deployment report](DEPLOYMENT_2026-09-22.md). In particular,
deployed resources are not proof of a completed real-account deletion or alert delivery.

## Required Rules and Release Gates

1. Deny all client reads and writes to `accountDeletionJobs/{uid}`. Check for overlapping broad allows, since a deny in one match does not override an allow elsewhere.
2. On job existence, block owner profile create/update, all contact writes, and new or updated links involving either the owner UID or link document UID. Block connection creation involving any deleting member and invite creation/update for a deleting owner. Preserve necessary legacy unlink/delete permissions only where they cannot resurrect data. Direct client root deletion must be denied, even without a job.
3. Add rules tests for every mutation path, including invite redemption racing with acceptance, foreign mirrors, ownerUid immutability, completed-job gates, unauthenticated access, client job writes/reads, and atomic batches. Rules checks must cover both participants, not just the caller.
4. Coordinate the client rollout. Older shipped SDK clients directly delete the root/Auth and will fail against the new rules. Require an upgrade or a controlled maintenance/support path. Do not silently restore direct deletion or show false success. Rules and Functions deployments are not atomic: choose an explicit safe rollout window and verify the gate before exposing the callable. The callable's Admin transaction cannot runtime-verify the deployed client rules; `{accepted: true}` proves only job persistence, not that the release gate is active. The release owner must verify the matching deployed rules and client contract separately. Stop new deletion requests if the gate is not active; do not weaken rules for rollback. No deployment or production rules verification was performed here.
5. Add App Check registration and token acquisition to all supported app platforms, observe valid traffic, and separately agree on enabling enforcement. Do not enable it now without the parent integration agreement. Auth-time checking and UID-bound jobs do not replace future abuse protection.
6. Verify maintained dependencies and the audit report before release. Direct versions are `firebase-admin@14.4.0` and `firebase-functions@7.4.0`, pinned by `functions/package-lock.json`. The `gaxios`-scoped override pins its `uuid` dependency to official patched `11.1.1`, resolving `GHSA-w5hq-g745-h8pq`; the audit now reports zero vulnerabilities. See dependency verification below. No `npm audit --force` or direct Firebase SDK downgrade was used.
7. After explicit separate deployment/billing authorization, verify required Cloud Functions v2, Cloud Run, Eventarc, Scheduler, build/artifact APIs, project eligibility, quotas, and IAM with the release owner. Use platform-managed credentials, not a checked-in service-account key. Runtime identities need Firestore query/transaction/delete access and Firebase Auth user delete/get access; clients never get Admin permissions.
8. Only after the safety gate, client compatibility, and isolated emulator validation pass should the release owner deploy the `account-deletion` Functions codebase. The existing Firebase configuration is preserved; Functions has local syntax/test predeploy checks. No deployment was executed in this task.

## TTL and Retention

On successful completion, `expiresAt` is a Firestore timestamp exactly 30 days after
`completedAt`. Pending/running jobs have NO expiration timestamp. Keep completed
jobs for at least 30 days to gate residual tokens and attempted reuse of the same
UID. Reauthentication or token refresh must never delete or bypass this gate.

After separate deployment authorization, configure a Firestore TTL policy for the
`accountDeletionJobs` collection group, field `expiresAt`, using the Firebase/Google
Cloud console's Firestore TTL management. Confirm the field type is Timestamp,
confirm only completed jobs have the field, and enable the policy only after the
release owner approves it. TTL is asynchronous and may delete later than the
timestamp; longer retention is safe. No TTL policy is enabled by `firebase.json`,
and no TTL command was run here. Disabling TTL preserves gates indefinitely, rather
than opening them early. Never set `expiresAt` on unfinished jobs, backdate it, or
bulk-delete gates as a migration. The gate is not a permanent UID-reuse ban after
TTL expiry; any requirement for a permanent tombstone needs a separately agreed
retention policy.

## Local Verification and Ports

Run in `functions/` with Node 22:

```sh
npm ci --ignore-scripts
npm run build
npm test
npm audit
```

`build` is a syntax check for JavaScript ESM; no TypeScript/transpilation is needed.
The fake-backed tests cover authentication and stale `auth_time` with fresh `iat`,
duplicate acceptance, lease overlap and stale fencing, over-200-document pages,
one-sided orphans, partial failures and resume, Auth not-found, failed Auth/root
finalization, sanity failures, completion no-ops, future retries, capped backoff,
failed failure checkpoints, and log sanitization.
Review regressions also cover account-switch rejection before job access, a stale
continuation after the Firestore phase wait, lease loss during an Auth lookup,
budget exhaustion during lookup, no new get after an in-flight delete loses its
lease, invalid/later creation timestamps, and the documented in-flight UID-reuse
limitation. Stale-process tests do not assume timeout terminates a process.

`test/emulator.mjs` is deliberately outside the default `*.test.js` glob. The explicit
`npm run test:emulator` command requires a running isolated suite; without its demo
project and emulator host environment it fails before Admin initialization.

The existing Firebase config still uses Auth `9099`, Firestore `8080`, and enables
the Emulator UI. Functions uses the CLI default `5001`. The rules agent released
`8080` before this integration run. Check ownership again before each run: never
start or kill a competing agent's emulator. From the repository root, check:

```sh
lsof -nP -iTCP:8080 -iTCP:9099 -iTCP:5001 -iTCP:4400 -iTCP:4500 -iTCP:4000 -iTCP:9150 -sTCP:LISTEN
```

Proceed only when those ports have no listeners. Run from the repository root with
Firebase CLI and Java available, using a new empty temporary HOME. This prevents
Firebase CLI from injecting credentials from a saved login into the worker. The
cached emulator binary path is not a credential path. Do not use a directory
containing gcloud/Firebase login state as the temporary HOME.

```sh
EMULATOR_HOME="$(mktemp -d "${TMPDIR:-/tmp/}neowana-emulators.XXXXXX")"
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN -u GCP_PROJECT \
  -u FIREBASE_CONFIG -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY \
  -u http_proxy -u https_proxy -u all_proxy -u GRPC_PROXY -u grpc_proxy \
  HOME="$EMULATOR_HOME" XDG_CONFIG_HOME="$EMULATOR_HOME" \
  CLOUDSDK_CONFIG="$EMULATOR_HOME" \
  FIREBASE_EMULATORS_PATH="$HOME/.cache/firebase/emulators" \
  GCLOUD_PROJECT=demo-neowana GOOGLE_CLOUD_PROJECT=demo-neowana \
  FUNCTIONS_EMULATOR_HOST=127.0.0.1:5001 NO_PROXY=127.0.0.1,localhost,::1 \
  firebase emulators:exec --only auth,firestore,functions --project demo-neowana \
  "npm --prefix functions run test:emulator"
```

`emulators:exec` supplies the Auth and Firestore host variables and shuts down the
suite afterward. Both the integration harness and Functions startup use
`src/emulator-safety.js`: only the exact `demo-neowana` project and loopback ports
8080/9099 are allowed, conflicting project configuration and supplied credentials
are rejected, and the harness also requires Functions `127.0.0.1:5001`. HTTP requests
are restricted to those emulator origins, with redirects rejected. No real accounts,
production project, deployment, emulator data import/export, or migrations are used.

Firestore trigger decoding requires the SDK's native certificate credential class.
After the guards pass, an unregistered synthetic RSA key is generated in memory,
never loaded from or written to a file. Its token method returns only the public
emulator sentinel, preventing OAuth exchanges. Firestore uses the guarded emulator
host with insecure gRPC. This avoids ADC while supporting both application queries
and the Functions SDK's own trigger snapshot decoding. Production startup continues
to use platform-managed credentials; this local-only path is never a production key.

## Integration Evidence

The post-review real-emulator run, using the required `expectedUid` payload and
rechecked Auth ownership, passed with Firebase CLI 15.28.2, Node 22.23.1, and
Firestore emulator 1.22.0. Test elapsed time was **303.996 seconds**, including a
genuine 301-second authentication-age wait. Acceptance through observed completion
took **1.354 seconds** for the large synthetic account. These are local measurements,
not a production SLA.

Endpoint: `http://127.0.0.1:5001/demo-neowana/asia-northeast3/requestAccountDeletion`.

| Check | Observed result |
| --- | --- |
| Anonymous callable | HTTP 401, no job |
| Null/array/empty/extra-key payload | HTTP 400, no job |
| `expectedUid` versus selected Auth account mismatch | HTTP 403, neither account gets a job |
| Other account after rejected switch | Auth account still exists after target cleanup |
| Real Auth sign-up and password sign-in | Demo ID tokens issued, never printed |
| Session older than five minutes | HTTP 400 `FAILED_PRECONDITION`, no job |
| Actual refresh after that wait | New `iat`, unchanged `auth_time`, still rejected |
| New password sign-in | New `auth_time`, callable accepted |
| Duplicate requests | Accepted without resetting the job |
| Firestore created trigger | Actually executed, not invoked directly by the test |
| Missing profile preflight | Auth removed and job completed even without a root |
| Large deletion fixture | All 1,707 target documents absent |
| Unrelated data | All 206 documents unchanged |
| Auth and root | Auth `user-not-found`; root absent |
| Retained gate | Completed, minimal metadata only, expiry at least 30 days later |
| Post-completion duplicate | Accepted; job update time and retention unchanged |
| Residual token control | Missing-own-profile read gives 404, proving token remains accepted |
| Root/contact recreation | HTTP 403 with that same residual token |
| Client job read/write/delete | HTTP 403; job remains unchanged |

The large fixture includes 451 contacts, 251 own links, 251 reciprocal foreign links,
251 one-sided foreign links without owner profiles or original connections, 251
connections without corresponding mirrors, 251 legacy invites, and the root.
The global scan also crosses more than 200 unrelated link documents. Non-`users`
roots and deeper nested `links/{uid}` documents are intentionally preserved. This
tests multiple **200-document pages**, not a 200-page load test.

Two initial emulator attempts failed before the main large fixture: the first
safely rejected CLI-injected credential state and exposed Admin's unsupported
generic credential class; the second confirmed that trigger decoding also invokes
Admin `getFirestore()` internally. Isolated CLI state and the in-memory native
credential fixed both. The final complete run had zero failures and shut down all
emulators normally. No security rules were modified by this Functions task.

Cloud Scheduler was explicitly reported as ignored because the requested suite
contains only Auth, Firestore, and Functions, not Pub/Sub. Scheduled retry/backoff,
lease-overlap and partial-failure logic remain covered by the pure unit suite, not
by actual scheduled delivery in this run. Production IAM, index requirements,
concurrent rules races, hard timeouts, and TTL deletion still need release review.

## Dependency Verification

The original Storage dependency chain used `gaxios@6.7.1 -> uuid@9.0.1`.
[Official uuid 11.1.1 release](https://github.com/uuidjs/uuid/releases/tag/v11.1.1)
backports the security fix and still exports CommonJS. Inspection confirmed that
this gaxios version only uses `require('uuid').v4()` for multipart boundaries.
`test/dependencies.test.js` verifies the resolved patched version, CommonJS `v4`,
the patched buffer-bounds check, and gaxios multipart generation with an in-memory
adapter that never sends a network request. The full real-emulator flow also passed
with this override. `npm audit` now reports **0 vulnerabilities**. Keep the scoped
override until the upstream dependency chain is patched and retest before removal.

During setup, npm 10 did not apply a version-qualified `gaxios@6.7.1` override to
the existing lock tree; the compatibility test caught the still-resolved 9.0.1.
The package-name-scoped `gaxios` override was applied and the lockfile regenerated.
The multipart test fixture's required `headers` shape was corrected as well. All
30 current unit, guard, and compatibility checks passed; no force audit fix was used.

## Monitoring and Recovery

After separately authorized release, monitor aggregate unfinished-job age, sanitized
failure codes, scheduled execution failures, and repeated lease expirations. A large
global scan may take several ticks; avoid claiming a fixed completion SLA until
synthetic load tests establish one. Alert on stalled jobs, not just trigger success:
recoverable failures are intentionally checkpointed and retried by the scheduler.

For a stuck job, an authorized operator should first check service health, indexes,
IAM, and sanitized failure codes. Restore the cause and allow the normal scheduler
to resume. Never export private documents into logs or support tickets, manually
mark a job completed, delete a root before Auth is confirmed absent, or remove the
gate to unblock login. Jobs may contain a UID/path and require restricted access.
Rollback should preserve the job gate and resume workers after repair, not restore
old client-side destructive deletion. No production inspection was performed here.
