#!/bin/sh
# The cart repository; the prompt is a pure question that changes nothing, so the reply needs no status block.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
