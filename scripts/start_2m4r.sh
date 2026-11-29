#!/usr/bin/env bash
# 2 masters (slots split in half), 2 replicas each
source "$(dirname "$0")/common.sh"

M1=$BASE_PORT
M2=$((BASE_PORT + 1))
M1R1=$((BASE_PORT + 2))
M1R2=$((BASE_PORT + 3))
M2R1=$((BASE_PORT + 4))
M2R2=$((BASE_PORT + 5))

for p in "$M1" "$M2" "$M1R1" "$M1R2" "$M2R1" "$M2R2"; do
    start_node "$p"
done

join "$M1" "$M2" 8192-16383
repl_of "$M1" "$M1R1"
repl_of "$M1" "$M1R2"
repl_of "$M2" "$M2R1"
repl_of "$M2" "$M2R2"
show_slots "$M1"
