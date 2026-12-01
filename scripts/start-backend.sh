#!/usr/bin/env bash
# Run only the isolated Exercise 02 copy, natively as deploy on the guest.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
JAR="$ROOT/transaction-service.jar"
PID_FILE="$ROOT/backend.pid"
BIND="${BIND_ADDRESS:-172.17.0.1}"
if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo "Tracked PID is still alive; inspect it before starting another copy." >&2
    exit 1
fi
[[ -f "$JAR" ]] || { echo "Missing $JAR" >&2; exit 1; }
if ss -ltn '( sport = :8082 or sport = :18082 )' | tail -n +2 | grep -q .; then
    echo "8082 or the intentional closed upstream port 18082 is occupied; refusing to start." >&2
    exit 1
fi
nohup java -Xms64m -Xmx256m -jar "$JAR" \
    --server.address="$BIND" --server.port=8082 \
    --account-service.base-url=http://127.0.0.1:18082 \
    >"$ROOT/backend.log" 2>&1 < /dev/null &
echo "$!" > "$PID_FILE"
for _ in {1..60}; do
    if curl --noproxy '*' -fsS "http://$BIND:8082/actuator/health" >/dev/null 2>&1; then
        echo "Exercise 02 started: PID=$(cat "$PID_FILE"), address=$BIND:8082"
        exit 0
    fi
    if ! kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        tail -n 30 "$ROOT/backend.log" >&2
        exit 1
    fi
    sleep 1
done
echo "Startup timed out. Inspect $ROOT/backend.log" >&2
exit 1
