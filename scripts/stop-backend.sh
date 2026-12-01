#!/usr/bin/env bash
# Never kill a PID unless /proc confirms this assignment's exact Java JAR.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PID_FILE="$ROOT/backend.pid"
[[ -f "$PID_FILE" ]] || { echo "No tracked Exercise 02 PID."; exit 0; }
PID="$(cat "$PID_FILE")"
[[ "$PID" =~ ^[0-9]+$ ]] || { echo "Invalid PID file" >&2; exit 1; }
if [[ ! -r "/proc/$PID/cmdline" ]]; then
    rm -- "$PID_FILE"
    echo "Tracked process is no longer running."
    exit 0
fi
mapfile -d '' -t ARGS < "/proc/$PID/cmdline"
if [[ "${ARGS[0]##*/}" != java ]] || ! printf '%s\n' "${ARGS[@]}" | grep -Fxq -- "$ROOT/transaction-service.jar"; then
    echo "PID identity mismatch; refusing to stop $PID" >&2
    exit 1
fi
kill -TERM "$PID"
for _ in {1..30}; do
    STATE="$(awk '{print $3}' "/proc/$PID/stat" 2>/dev/null || true)"
    if [[ -z "$STATE" || "$STATE" == Z ]]; then
        rm -- "$PID_FILE"
        echo "Exercise 02 stopped: PID=$PID"
        exit 0
    fi
    sleep 1
done
echo "Process has not exited; inspect manually. No forced kill performed." >&2
exit 1
