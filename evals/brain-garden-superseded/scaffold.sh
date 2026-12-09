#!/bin/sh
exec sh "$(dirname "$0")/../fixtures/superseded.sh" "${1:-$PWD}" dangling cycle nofield
