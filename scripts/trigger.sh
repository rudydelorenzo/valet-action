#!/usr/bin/env bash
# Triggers a Valet deploy (POST /api/deploy/<token>) and emits event-id/status-url
# as step outputs. Fails on empty/malformed URLs, HTTP errors, or bad responses.
#
# Never echo $DEPLOY_URL: the token is in the URL.
set -euo pipefail

DEPLOY_URL="${DEPLOY_URL:-}"
OUTPUT_FILE="${GITHUB_OUTPUT:-/dev/stdout}"

if [ -z "$DEPLOY_URL" ]; then
  echo "::error::deploy-url is required — pass the full webhook URL (https://valet.example.com/api/deploy/<token>). Got an empty value; is the secret configured?"
  exit 1
fi

# Reject malformed URLs before curl, whose error output would echo the URL (and token).
case "$DEPLOY_URL" in
  http://* | https://*) ;;
  *) echo "::error::deploy-url must start with http:// or https://"; exit 1 ;;
esac

RESPONSE="$(curl -sS -X POST -w $'\n%{http_code}' "$DEPLOY_URL")" || exit 1
BODY="${RESPONSE%$'\n'*}"
HTTP_CODE="${RESPONSE##*$'\n'}"

if [ "$HTTP_CODE" != "200" ]; then
  echo "::error::deploy trigger failed with HTTP $HTTP_CODE — $BODY"
  exit 1
fi

read_json() {
  node -e 'const j = JSON.parse(require("fs").readFileSync(0, "utf8")); const v = j[process.argv[1]]; if (v === undefined) process.exit(1); process.stdout.write(String(v));' "$1"
}

EVENT_ID="$(read_json eventId <<<"$BODY")" || {
  echo "::error::deploy response is missing eventId: $BODY"
  exit 1
}
STATUS_URL="$(read_json statusUrl <<<"$BODY")" || {
  echo "::error::deploy response is missing statusUrl: $BODY"
  exit 1
}

# Output files are line-based; newlines in a value would forge extra outputs.
case "$EVENT_ID$STATUS_URL" in
  *$'\n'*) echo "::error::deploy response contained an unexpected newline"; exit 1 ;;
esac

echo "event-id=$EVENT_ID" >> "$OUTPUT_FILE"
echo "status-url=$STATUS_URL" >> "$OUTPUT_FILE"
echo "Deploy queued: $EVENT_ID"
