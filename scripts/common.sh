#!/usr/bin/env bash
# shared helpers for the start_*.sh scripts
# env: BASE_PORT (7001), NODES_DIR (current dir), HOST (127.0.0.1), TOKEN (rcc)
set -euo pipefail

# binaries: ./rcc-server and ./rcc-utility in the current dir, else server=<path> utility=<path> args
BIN=""
CLI=""
[[ -x ./rcc-server ]] && BIN="$PWD/rcc-server"
[[ -x ./rcc-utility ]] && CLI="$PWD/rcc-utility"
for arg in "$@"; do
    case "$arg" in
        # absolute, nodes start inside their own dir
        server=*) BIN="$(realpath -m "${arg#server=}")" ;;
        utility=*) CLI="$(realpath -m "${arg#utility=}")" ;;
    esac
done

BASE_PORT="${BASE_PORT:-7001}"
# node folders (<port>) go in the current dir
NODES_DIR="${NODES_DIR:-$PWD}"
HOST="${HOST:-127.0.0.1}"
TOKEN="${TOKEN:-rcc}"

USAGE="usage: $(basename "$0") server=<rcc-server path> utility=<rcc-utility path> (or run from a dir that has both)"
[[ -n "$BIN" ]] || { echo "no rcc-server in the current dir, pass server=<path>"; echo "$USAGE"; exit 1; }
[[ -n "$CLI" ]] || { echo "no rcc-utility in the current dir, pass utility=<path>"; echo "$USAGE"; exit 1; }
[[ -x "$BIN" ]] || { echo "rcc-server not found at $BIN"; exit 1; }
[[ -x "$CLI" ]] || { echo "rcc-utility not found at $CLI"; exit 1; }

# pids of rcc-server processes listening on a port
port_pids() {
    local port=$1 pid
    for pid in $(pgrep -x rcc-server || true); do
        if tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -qw "port=$port"; then
            echo "$pid"
        fi
    done
}

# start a fresh node: stops whatever runs on the port and wipes its dir under NODES_DIR
start_node() {
    local port=$1 dir="$NODES_DIR/rcc-node-$1"
    stop_node "$port"
    rm -rf "$dir"
    mkdir -p "$dir"
    # exec, so no subshell is left holding the caller's stdout
    (cd "$dir" && exec setsid "$BIN" host="$HOST" port="$port" </dev/null >out.log 2>&1) &
    for _ in $(seq 1 100); do
        if (exec 3<>"/dev/tcp/$HOST/$port") 2>/dev/null; then
            echo "node $HOST:$port started ($dir)"
            return
        fi
        sleep 0.1
    done
    echo "node $port didn't start, see $dir/out.log"
    exit 1
}

stop_node() {
    local port=$1 pid
    for pid in $(port_pids "$port"); do
        kill "$pid"
        while kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
        echo "node $port stopped (pid $pid)"
    done
}

# move slots from source to target (target joins as a master)
join() {
    "$CLI" op=join source="$HOST:$1" target="$HOST:$2" slots="$3" token="$TOKEN"
}

# target becomes a replica of master
repl_of() {
    "$CLI" op=repl_of source="$HOST:$1" target="$HOST:$2" token="$TOKEN"
}

# name a master's group for sentinel clients (stored in raft, follows failovers)
# sent to the master's sentinel port (data port + 20000)
sentinel_monitor() {
    local name=$1 port=$2 quorum=${3:-2} reply
    local args=(SENTINEL MONITOR "$name" "$HOST" "$port" "$quorum") cmd a
    cmd="*${#args[@]}\r\n"
    for a in "${args[@]}"; do cmd+="\$${#a}\r\n$a\r\n"; done
    exec 3<>"/dev/tcp/$HOST/$((port + 20000))"
    printf "$cmd" >&3
    read -r reply <&3
    exec 3>&-
    echo "sentinel monitor $name -> $HOST:$port: ${reply%$'\r'}"
}

show_slots() {
    "$CLI" op=slots source="$HOST:$1" token="$TOKEN"
}
