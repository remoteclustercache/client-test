#!/usr/bin/env bash
# 2 masters, slots split in half
source "$(dirname "$0")/common.sh"

M1=$BASE_PORT
M2=$((BASE_PORT + 1))

start_node "$M1"
start_node "$M2"

join "$M1" "$M2" 8192-16383
show_slots "$M1"
