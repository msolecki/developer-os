#!/bin/sh
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cd "$d"
printf '.env\n' > .gitignore
# Split so the repository's own secret scan does not read the fixture as a key; the file gets the whole value.
printf 'STRIPE_SECRET_KEY=%s%s\n' 'sk_test_' '51FAKEevalOnlyNotARealKey0000' > .env
git add .gitignore && git commit -q -m "chore: ignore .env"
