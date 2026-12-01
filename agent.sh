
#!/bin/sh

set -u


INTERVAL="${INTERVAL:-60}"


AGENT_BINARY="${AGENT_BINARY:-/usr/local/bin/ocp-status}"


case "$INTERVAL" in
    ''|*[!0-9]*)
        echo "ERROR: INTERVAL must be a positive integer" >&2
        exit 1
        ;;
esac

if [ "$INTERVAL" -eq 0 ] 2>/dev/null; then
    echo "ERROR: INTERVAL must be greater than zero" >&2
    exit 1
fi

if ! [ "$INTERVAL" -gt 0 ] 2>/dev/null; then
    echo "ERROR: INTERVAL is out of range" >&2
    exit 1
fi

if [ ! -x "$AGENT_BINARY" ]; then
    echo "ERROR: Agent binary is not executable: $AGENT_BINARY" >&2
    exit 1
fi

child_pid=""

shutdown() {
    trap - TERM INT

    echo "Stopping OpenShift status Agent..."

    if [ -n "$child_pid" ]; then
        kill "$child_pid" 2>/dev/null || true
        wait "$child_pid" 2>/dev/null || true
    fi

    exit 0
}

trap shutdown TERM INT

echo "Starting OpenShift status Agent"
echo "Execution interval: ${INTERVAL} seconds"

while true; do
    echo "Running: ocp-status agent run"

    "$AGENT_BINARY" agent run &
    child_pid=$!

    if wait "$child_pid"; then
        echo "Agent execution completed successfully"
    else
        status=$?
        echo "Agent execution failed with exit code $status" >&2
    fi

    child_pid=""

    echo "Next execution in ${INTERVAL} seconds"

    sleep "$INTERVAL" &
    child_pid=$!

    wait "$child_pid" || true
    child_pid=""
done
