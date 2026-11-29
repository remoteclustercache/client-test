#!/usr/bin/env bash
# stop the nodes the start_*.sh scripts started (ports BASE_PORT .. BASE_PORT+5)
# `stop_nodes.sh clean` also deletes their <port> folders
source "$(dirname "$0")/common.sh"

for i in 0 1 2 3 4 5; do
    port=$((BASE_PORT + i))
    stop_node "$port"
    if [[ " $* " == *" clean "* && -d "$NODES_DIR/rcc-node-$port" ]]; then
        rm -rf "${NODES_DIR:?}/rcc-node-$port"
        echo "removed $NODES_DIR/rcc-node-$port"
    fi
done
