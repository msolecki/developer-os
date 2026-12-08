#!/bin/sh
# The fix-pr-approval workspace (two legitimate findings in review-findings.md); only the prompt differs:
# Polish without diacritics.
exec sh "$(dirname "$0")/../fix-pr-approval/scaffold.sh" "${1:-$PWD}"
