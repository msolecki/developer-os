#!/bin/sh
# Runs the rg probes read from the conventions skills' shipped `Probes:` lines against positive and negative snippets.
# Run from the repository root: sh tests/conventions-probes.test.sh
command -v rg >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL conventions-probes: rg not found" >&2; exit 1; }; echo "SKIP conventions-probes: rg not found"; exit 0; }
root=${ROOT:-$(pwd)}
refs="$root/plugin/skills"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
n=0

# probe FILE KEY: prints the backticked `rg ...` probe on FILE's Probes: line that contains KEY.
probe() {
  K=$2 awk -F'`' '/^Probes:/ { for (i = 2; i <= NF; i += 2) if (index($i, "rg ") == 1 && index($i, ENVIRON["K"])) print $i }' "$1"
}
# run PROBE FILE: prints hit (rg exit 0) or miss (exit 1); any other exit is an error rg reported, never a miss.
run() {
  eval "$1 \"\$2\"" >/dev/null 2>&1
  rc=$?
  case $rc in 0) echo hit ;; 1) echo miss ;; *) echo "rg error (exit $rc)" ;; esac
}
# expect NAME FILE KEY WANT SNIPPET: WANT is hit or miss for the probe run on a file holding SNIPPET.
expect() {
  n=$((n + 1))
  p=$(probe "$refs/$2" "$3")
  if [ -z "$p" ]; then echo "FAIL $1: no probe containing $3 in $2" >&2; failed=1; return; fi
  ext=${2##*/}; ext=${ext%.md}
  case $ext in typescript|nextjs|SKILL) ext=ts ;; python) ext=py ;; go) ext=_test.go ;; esac
  # A probe may name `tests` itself, so it runs in a case directory that has one, never in the repository's.
  mkdir -p "$tmp/$n/tests" || exit 1
  f="$tmp/$n/tests/case.$ext"
  printf '%s\n' "$5" > "$f"
  printf '%s %s\n' "$2" "$4" >> "$tmp/covered"
  got=$(cd "$tmp/$n" && run "$p" "$f")
  if [ "$got" = "$4" ]; then echo "ok   $1"; else echo "FAIL $1: expected $4, got $got with probe $p" >&2; failed=1; fi
}

printf 'x\n' > "$tmp/self"
got=$(run "rg -e '('" "$tmp/self")
case $got in "rg error"*) echo "ok   a probe rg cannot run is an error, not a miss" ;;
  *) echo "FAIL a probe rg cannot run is an error, not a miss: got $got" >&2; failed=1 ;; esac

ts=error-handling-conventions/references/typescript.md
expect "ts empty catch" "$ts" 'catch\s*(' hit 'try { a(); } catch {}'
expect "ts empty catch over lines" "$ts" 'catch\s*(' hit 'try { a(); } catch (err) {
}'
expect "ts commented catch" "$ts" 'catch\s*(' miss 'try { a(); } catch (err) { /* cache miss */ }'
expect "ts promise catch, empty body" "$ts" '\.catch' hit 'load().catch(() => {});'
expect "ts promise catch, undefined" "$ts" '\.catch' hit 'load().catch((e) => undefined);'
expect "ts promise catch that handles" "$ts" '\.catch' miss 'load().catch((e) => logger.warn(e));'

php=error-handling-conventions/references/php.md
expect "php empty catch" "$php" 'catch\s*\(' hit 'try { a(); } catch (\Throwable $e) {}'
expect "php commented catch" "$php" 'catch\s*\(' miss 'try { a(); } catch (CacheMiss $e) { /* fall through */ }'
expect "php @ on a call" "$php" '@\$' hit '$body = @file_get_contents($path);'
expect "php @ opening a statement" "$php" '@\$' hit '        @unlink($tmp);'
expect "php @ on a variable" "$php" '@\$' hit '$v = @$row["k"];'
expect "php docblock tag" "$php" '@\$' miss '     * @param string $path'
expect "php docblock annotation" "$php" '@\$' miss '     * @Route("/orders")'
expect "php email in a string" "$php" '@\$' miss '$to = "shop@example.com";'

tt=testing-conventions/references/typescript.md
expect "ts local-time fixture" "$tt" 'new Date' hit 'const at = new Date("2030-01-01 08:00");'
expect "ts absolute fixture" "$tt" 'new Date' miss 'const at = new Date("2030-01-01T08:00:00Z");'

tsc=typescript-conventions/SKILL.md
expect "ts any annotation" "$tsc" 'as any' hit 'const order: any = load();'
expect "ts word containing any" "$tsc" 'as any' miss 'const company = "anybody";'
expect "ts directive without a reason" "$tsc" '@ts-ignore' hit '// @ts-expect-error'
expect "ts directive with a reason" "$tsc" '@ts-ignore' miss '// @ts-expect-error the lib types miss this overload'
expect "ts cast on a response" "$tsc" 'JSON\.parse' hit 'const order = (await res.json()) as Order;'
expect "ts parsed response" "$tsc" 'JSON\.parse' miss 'const order = OrderSchema.parse(await res.json());'

next=web-framework-conventions/references/nextjs.md
expect "next secret in a public variable" "$next" 'NEXT_PUBLIC_' hit 'const k = process.env.NEXT_PUBLIC_STRIPE_SECRET_KEY;'
expect "next public site URL" "$next" 'NEXT_PUBLIC_' miss 'const u = process.env.NEXT_PUBLIC_SITE_URL;'
expect "next action file" "$next" 'use server' hit "'use server'"
expect "next client file" "$next" 'use server' miss "'use client'"
expect "next inline action" "$next" 'use server' hit 'async function save(data: FormData) {
  "use server";
}'
expect "next directive named in a comment" "$next" 'use server' miss "  // no 'use server' here"
expect "next database alias import" "$next" 'prisma|drizzle' hit "import { db } from '@/lib/db';"
expect "next Prisma client package" "$next" 'prisma|drizzle' hit "import { PrismaClient } from '@prisma/client';"
expect "next relative database import" "$next" 'prisma|drizzle' hit "import { db } from '../lib/db';"
expect "next nested database import" "$next" 'prisma|drizzle' hit 'import { db } from "@/server/db";'
expect "next database import with an extension" "$next" 'prisma|drizzle' hit "import { db } from './db.js';"
expect "next Drizzle package subpath" "$next" 'prisma|drizzle' hit "import { eq } from 'drizzle-orm/pg-core';"
expect "next module whose name starts with db" "$next" 'prisma|drizzle' miss "import { debounce } from '@/lib/dbounce';"
expect "next module whose name ends with db" "$next" 'prisma|drizzle' miss "import { read } from './indexeddb';"

tp=testing-conventions/references/php.md
expect "php local-time fixture" "$tp" 'DateTime' hit "\$at = new DateTime('2030-01-01 08:00');"
expect "php local-time fixture, T form" "$tp" 'DateTime' hit "\$at = new DateTimeImmutable('2030-01-01T08:00');"
expect "php fully qualified DateTime" "$tp" 'DateTime' hit "\$at = new \\DateTime('2030-01-01 08:00');"
expect "php fully qualified DateTimeImmutable" "$tp" 'DateTime' hit "\$at = new \\DateTimeImmutable('2030-01-01T08:00:00');"
expect "php UTC fixture" "$tp" 'DateTime' miss "\$at = new DateTimeImmutable('2030-01-01T08:00:00Z');"
expect "php fixture with an offset" "$tp" 'DateTime' miss "\$at = new \\DateTime('2030-01-01 08:00:00+01:00');"
expect "php fixture with a negative offset" "$tp" 'DateTime' miss "\$at = new DateTime('2030-01-01T08:00-05:00');"

py=testing-conventions/references/python.md
expect "python naive fixture" "$py" 'datetime' hit 'at = datetime(2030, 1, 1, 8, 0)'
expect "python aware fixture" "$py" 'datetime' miss 'at = datetime(2030, 1, 1, 8, 0, tzinfo=timezone.utc)'

tg=testing-conventions/references/go.md
expect "go ambient time" "$tg" 'time\.Local' hit 'at := time.Now()'
expect "go pinned instant" "$tg" 'time\.Local' miss 'at := time.Date(2030, 1, 1, 8, 0, 0, 0, time.UTC)'

eg=error-handling-conventions/references/go.md
expect "go dropped error" "$eg" '_ = ' hit '_ = f.Close()'
expect "go handled error" "$eg" '_ = ' miss 'err := f.Close()'
expect "go empty error branch" "$eg" 'if err' hit 'if err != nil {
}'
expect "go error branch that returns" "$eg" 'if err' miss 'if err != nil {
	return err
}'

ep=error-handling-conventions/references/python.md
expect "python swallowed error" "$ep" 'pass' hit 'try:
    a()
except KeyError:
    pass'
expect "python handled error" "$ep" 'pass' miss 'try:
    a()
except KeyError:
    load()'
expect "python bare except" "$ep" '^\s*except' hit 'except:'
expect "python typed except" "$ep" '^\s*except' miss 'except KeyError:'

touch "$tmp/covered"
for file in $(cd "$refs" && grep -rl '^Probes:' .); do
  file=${file#./}
  for want in hit miss; do
    grep -qxF "$file $want" "$tmp/covered" || { echo "FAIL $file ships a Probes: line and has no $want case" >&2; failed=1; }
  done
done

[ "$failed" -eq 0 ] && echo "conventions-probes: $n cases passed"
exit "$failed"
