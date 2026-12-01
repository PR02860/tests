
#!/bin/sh

set -eu

SCRIPT="./agent-entrypoint.sh"
TMP_DIR="$(mktemp -d)"

cleanup() {
    if [ -n "${runner_pid:-}" ]; then
        kill "$runner_pid" 2>/dev/null || true
        wait "$runner_pid" 2>/dev/null || true
    fi

    rm -rf "$TMP_DIR"
}

trap cleanup EXIT
trap 'exit 1' INT TERM

cat > "$TMP_DIR/mock-agent" <<'EOF'
#!/bin/sh
echo "$*" >> "$TEST_CALL_LOG"
exit 0
EOF

chmod +x "$TMP_DIR/mock-agent"
export TEST_CALL_LOG="$TMP_DIR/calls.log"

echo "TEST 1: Agent executes automatically and repeats"

INTERVAL=1 \
AGENT_BINARY="$TMP_DIR/mock-agent" \
sh "$SCRIPT" > "$TMP_DIR/runtime.log" 2>&1 &

runner_pid=$!

sleep 3

kill -TERM "$runner_pid"
wait "$runner_pid" || true
runner_pid=""

if [ ! -f "$TEST_CALL_LOG" ]; then
    echo "FAIL: Agent was never executed"
    exit 1
fi

count="$(wc -l < "$TEST_CALL_LOG" | tr -d ' ')"

if [ "$count" -lt 2 ]; then
    echo "FAIL: Expected at least 2 executions, got $count"
    exit 1
fi

if grep -v -x 'agent run' "$TEST_CALL_LOG" > /dev/null; then
    echo "FAIL: Unexpected Agent arguments"
    exit 1
fi

echo "PASS: Agent executed $count times"

echo "TEST 2: Zero interval is rejected"

if INTERVAL=0 \
    AGENT_BINARY="$TMP_DIR/mock-agent" \
    sh "$SCRIPT" > /dev/null 2>&1; then
    echo "FAIL: Zero interval was accepted"
    exit 1
fi

echo "PASS: Zero interval rejected"

echo "TEST 3: Non-numeric interval is rejected"

if INTERVAL=abc \
    AGENT_BINARY="$TMP_DIR/mock-agent" \
    sh "$SCRIPT" > /dev/null 2>&1; then
    echo "FAIL: Invalid interval was accepted"
    exit 1
fi

echo "PASS: Invalid interval rejected"

echo "TEST 4: Missing binary is rejected"

if INTERVAL=1 \
    AGENT_BINARY="$TMP_DIR/nonexistent" \
    sh "$SCRIPT" > /dev/null 2>&1; then
    echo "FAIL: Missing binary was accepted"
    exit 1
fi

echo "PASS: Missing binary rejected"

echo "All runtime tests passed"

