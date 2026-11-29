#!/usr/bin/env bash
# 1 master + 2 replicas
source "$(dirname "$0")/common.sh"

M=$BASE_PORT
R1=$((BASE_PORT + 1))
R2=$((BASE_PORT + 2))

start_node "$M"
start_node "$R1"
start_node "$R2"

repl_of "$M" "$R1"
repl_of "$M" "$R2"
sentinel_monitor "${SENTINEL_NAME:-mymaster}" "$M"
show_slots "$M"
