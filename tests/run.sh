#!/usr/bin/env bash
# Runs the action scripts against a local mock of Valet's deploy API.
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
TRIGGER="$ROOT/scripts/trigger.sh"
WAIT="$ROOT/scripts/wait.sh"

TMP="$(mktemp -d)"
PORT_FILE="$TMP/port"
node mock-server.js > "$PORT_FILE" &
MOCK_PID=$!
trap 'kill "$MOCK_PID" 2>/dev/null || true' EXIT

for _ in $(seq 1 50); do
  [ -s "$PORT_FILE" ] && break
  sleep 0.1
done
[ -s "$PORT_FILE" ] || { echo "mock server did not start"; exit 1; }
BASE="http://127.0.0.1:$(cat "$PORT_FILE")"

PASS=0
FAIL=0
LAST_OUT=""

# run <expected_exit> <description> [KEY=VALUE …] -- <command>
run() {
  local expected="$1" desc="$2"
  shift 2
  local -a envs=()
  while [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  local status
  set +e
  LAST_OUT="$(env "${envs[@]+"${envs[@]}"}" "$@" 2>&1)"
  status=$?
  set -e
  if [ "$status" -eq "$expected" ]; then
    PASS=$((PASS + 1))
    echo "ok: $desc"
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $desc (exit $status, expected $expected)"
    echo "$LAST_OUT" | sed 's/^/    /'
  fi
}

expect_output() { # <description> <output_file> <key> <expected_value>
  local got
  got="$(grep -x "$3=.*" "$2" | head -1 | cut -d= -f2- || true)"
  if [ "$got" = "$4" ]; then
    PASS=$((PASS + 1))
    echo "ok: $1"
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 (got '${got}', expected '$4')"
  fi
}

expect_contains() { # <description> <haystack> <needle>
  if grep -qF -- "$3" <<<"$2"; then
    PASS=$((PASS + 1))
    echo "ok: $1"
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 (output missing '$3')"
    echo "$2" | sed 's/^/    /'
  fi
}

# ── trigger ──────────────────────────────────────────────────────────
run 1 "trigger fails without deploy-url" -- "$TRIGGER"
run 1 "trigger fails on malformed url" DEPLOY_URL="not-a-url" -- "$TRIGGER"
run 1 "trigger fails on unreachable host" DEPLOY_URL="http://127.0.0.1:1/deploy/ok" -- "$TRIGGER"
run 1 "trigger fails on HTTP 403" DEPLOY_URL="$BASE/deploy/forbidden" -- "$TRIGGER"
run 1 "trigger fails on HTTP 404" DEPLOY_URL="$BASE/deploy/unknown" -- "$TRIGGER"

OUT="$TMP/out"
run 0 "trigger succeeds" DEPLOY_URL="$BASE/deploy/ok" GITHUB_OUTPUT="$OUT" -- "$TRIGGER"
expect_output "trigger emits event-id" "$OUT" event-id "evt_mock1"
expect_output "trigger emits status-url" "$OUT" status-url "$BASE/deploy/ok/status/evt_mock1"

# ── wait ─────────────────────────────────────────────────────────────
run 1 "wait fails without status-url" -- "$WAIT"
STATUS_URL="$(grep '^status-url=' "$OUT" | cut -d= -f2-)"
run 0 "wait succeeds on success status" STATUS_URL="$STATUS_URL" -- "$WAIT"
run 1 "wait fails on error status" STATUS_URL="$BASE/deploy/ok/status/evt_error" -- "$WAIT"
expect_contains "wait surfaces the error message" "$LAST_OUT" "boom"
run 1 "wait fails on 404" STATUS_URL="$BASE/deploy/ok/status/evt_unknown" -- "$WAIT"
run 1 "wait times out" STATUS_URL="$BASE/deploy/ok/status/evt_queued" TIMEOUT_SECONDS=2 POLL_INTERVAL=1 -- "$WAIT"
expect_contains "wait timeout mentions timing out" "$LAST_OUT" "Timed out"

# ── summary ──────────────────────────────────────────────────────────
echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
