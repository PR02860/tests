
#!/bin/sh

set -u

AGENT_BINARY="${AGENT_BINARY:-/usr/local/bin/ocp-status}"
INTERVAL="${INTERVAL:-60}"
RUN_TIMEOUT="${RUN_TIMEOUT:-300}"

if [ ! -x "$AGENT_BINARY" ]; then
    echo "ERROR: Agent binary is not executable: $AGENT_BINARY" >&2
    exit 1
fi

if [ "$#" -gt 0 ]; then
    exec "$AGENT_BINARY" "$@"
fi

validate_seconds() {
    name="$1"
    value="$2"

    case "$value" in
        ''|*[!0-9]*)
            echo "ERROR: $name must be a positive integer" >&2
            exit 1
            ;;
    esac

    if ! [ "$value" -gt 0 ] 2>/dev/null; then
        echo "ERROR: $name must be greater than zero or is out of range" >&2
        exit 1
    fi
}

validate_seconds INTERVAL "$INTERVAL"
validate_seconds RUN_TIMEOUT "$RUN_TIMEOUT"

child_pid=""
watchdog_pid=""

shutdown() {
    trap - TERM INT

    echo "Stopping OpenShift status Agent..."

    if [ -n "$watchdog_pid" ]; then
        kill -TERM "$watchdog_pid" 2>/dev/null || true
        wait "$watchdog_pid" 2>/dev/null || true
    fi

    if [ -n "$child_pid" ]; then
        kill -TERM "$child_pid" 2>/dev/null || true
        wait "$child_pid" 2>/dev/null || true
    fi

    exit 0
}

trap shutdown TERM INT

echo "Starting OpenShift status Agent"
echo "Execution interval: ${INTERVAL} seconds"
echo "Agent execution timeout: ${RUN_TIMEOUT} seconds"

while true; do
    echo "Running: ocp-status agent run"

    "$AGENT_BINARY" agent run &
    child_pid=$!

  
    (
        sleep "$RUN_TIMEOUT" &
        timer_pid=$!

        trap '
            kill "$timer_pid" 2>/dev/null || true
            wait "$timer_pid" 2>/dev/null || true
            exit 0
        ' TERM INT

        wait "$timer_pid" || exit 0

        if kill -0 "$child_pid" 2>/dev/null; then
            echo "ERROR: Agent execution timed out after ${RUN_TIMEOUT} seconds" >&2

            kill -TERM "$child_pid" 2>/dev/null || true

          
            sleep 2

            if kill -0 "$child_pid" 2>/dev/null; then
                kill -KILL "$child_pid" 2>/dev/null || true
            fi
        fi
    ) &
    watchdog_pid=$!

    if wait "$child_pid"; then
        echo "Agent execution completed successfully"
    else
        status=$?
        echo "Agent execution failed or timed out (exit code $status)" >&2
    fi

    child_pid=""

  
    kill -TERM "$watchdog_pid" 2>/dev/null || true
    wait "$watchdog_pid" 2>/dev/null || true
    watchdog_pid=""

    echo "Next execution in ${INTERVAL} seconds"

    sleep "$INTERVAL" &
    child_pid=$!
    wait "$child_pid" || true
    child_pid=""
done
