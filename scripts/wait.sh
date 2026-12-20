#!/usr/bin/env bash
# Polls a Valet deploy status URL until success, error, 404, or timeout.
set -euo pipefail

STATUS_URL="${STATUS_URL:-}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
POLL_INTERVAL="${POLL_INTERVAL:-5}"

if [ -z "$STATUS_URL" ]; then
  echo "::error::status-url is required — pass the statusUrl from the deploy trigger response"
  exit 1
fi

echo "Waiting for deploy (timeout ${TIMEOUT_SECONDS}s)..."
SECONDS=0
while true; do
  RESPONSE="$(curl -sS -H "Accept: text/plain" -w $'\n%{http_code}' "$STATUS_URL")" || true
  STATUS="${RESPONSE%$'\n'*}"
  HTTP_CODE="${RESPONSE##*$'\n'}"

  case "$STATUS" in
    success)
      echo "Deploy succeeded"
      exit 0
      ;;
    error)
      MSG="$(curl -sS "$STATUS_URL" 2>/dev/null | node -e 'const j = JSON.parse(require("fs").readFileSync(0, "utf8")); process.stdout.write(j.message || "");' 2>/dev/null || true)"
      echo "::error::Deploy failed${MSG:+ — $MSG}"
      exit 1
      ;;
  esac

  if [ "$HTTP_CODE" = "404" ]; then
    echo "::error::status URL not found (HTTP 404) — the webhook token or event id is wrong"
    exit 1
  fi

  if [ "$SECONDS" -ge "$TIMEOUT_SECONDS" ]; then
    echo "::error::Timed out after ${TIMEOUT_SECONDS}s waiting for the deploy (last status: ${STATUS:-no response})"
    exit 1
  fi

  echo "  ${STATUS:-no response} — checking again in ${POLL_INTERVAL}s..."
  sleep "$POLL_INTERVAL"
done
