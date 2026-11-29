#!/usr/bin/env bash
# one node, all slots
source "$(dirname "$0")/common.sh"

P1=$BASE_PORT

start_node "$P1"
show_slots "$P1"
