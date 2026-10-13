#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
command -v lsof >/dev/null
if [[ "$(firebase --version)" != "15.28.2" ]]; then
  printf '%s\n' 'Use firebase-tools 15.28.2 for the validated emulator setup.' >&2
  exit 1
fi

node tool/rules_test/guard_test.mjs

# Dedicated fixed ports avoid the usual app-development emulators. Never reuse
# or stop another process, even when it occupies one of our test ports.
if lsof -nP -iTCP:18080 -iTCP:14400 -iTCP:14500 -iTCP:19150 -sTCP:LISTEN; then
  printf '%s\n' 'Emulator ports are occupied; stop here and check ownership.' >&2
  exit 1
fi

# Reuse binaries, not a Firebase/gcloud login or application-default credentials.
EMULATOR_HOME="$(mktemp -d "${TMPDIR:-/tmp/}neowana-rules.XXXXXX")"
trap 'rm -rf "$EMULATOR_HOME"' EXIT
env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN -u GCP_PROJECT \
  -u FIREBASE_CONFIG -u FIREBASE_PROJECT_ID -u GOOGLE_GHA_CREDS_PATH \
  -u CLOUDSDK_AUTH_CREDENTIAL_FILE_OVERRIDE \
  -u FIRESTORE_EMULATOR_HOST -u FIREBASE_AUTH_EMULATOR_HOST \
  -u FIREBASE_EMULATOR_HUB -u FUNCTIONS_EMULATOR_HOST \
  -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY \
  -u http_proxy -u https_proxy -u all_proxy -u GRPC_PROXY -u grpc_proxy \
  HOME="$EMULATOR_HOME" XDG_CONFIG_HOME="$EMULATOR_HOME" \
  CLOUDSDK_CONFIG="$EMULATOR_HOME" \
  FIREBASE_EMULATORS_PATH="${FIREBASE_EMULATORS_PATH:-$HOME/.cache/firebase/emulators}" \
  GCLOUD_PROJECT=demo-neowana GOOGLE_CLOUD_PROJECT=demo-neowana \
  NO_PROXY=127.0.0.1,localhost,::1 \
  firebase emulators:exec --config firebase.rules-test.json --only firestore --project demo-neowana \
  'node tool/rules_test/test.mjs && node tool/rules_test/audit_stage1.mjs && node tool/rules_test/stage6_contacts_test.mjs'
