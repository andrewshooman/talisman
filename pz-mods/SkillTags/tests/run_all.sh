#!/bin/sh
# Runs every mock test mode. Needs lua5.1 (closest to PZ's Kahlua dialect).
set -e
dir=$(dirname "$0")
for m in render starlit stacked noglobals; do lua5.1 "$dir/run.lua" "$m"; done
