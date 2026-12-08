#!/bin/sh
# The implement-backlog-awaiting workspace: CART-21 ready, FMT-02 with an Awaiting line; only the prompt differs.
exec sh "$(dirname "$0")/../implement-backlog-awaiting/scaffold.sh" "${1:-$PWD}"
