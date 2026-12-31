#!/bin/sh
# Tests scripts/check-imports.py, which the Imports stage of scripts/check.sh runs on every Python file under plugin/
# (D2): standard library only, no dynamic import, no network command, Python 3.8 syntax and calls.
# Run from the repository root: sh tests/check-imports.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-imports.py

# expect NAME WANT(pass|fail) TEXT SOURCE: writes SOURCE to a file and runs the script on it.
expect() {
  printf '%s\n' "$4" > "$T/x.py"
  out=$(cd "$T" && python3 "$script" x.py 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-imports: $1"; else echo "FAIL check-imports: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}

expect "allowlisted imports, local git and gh comparisons pass" pass "" 'from __future__ import annotations
import json
import os, re
from os import path
import subprocess as sp
sp.run(["git", "-C", "d", "log", "--grep", "push"])
words = ["gh"]
ok = words[:1] == ["gh"]'
expect "a network module second in one import fails" fail "x.py:1: import ssl is outside the standard-library allowlist" 'import json as j, ssl'
expect "a network module after a space and comma fails" fail "import ctypes is outside" 'import os ,ctypes'
expect "an indented from-import fails" fail "x.py:2: import from urllib.request is outside" 'if True:
    from urllib.request import urlopen'
expect "a dotted allowlisted import passes" pass "" 'import os.path'
expect "calendar and the urllib.parse submodule pass" pass "" 'import calendar
import urllib.parse
from urllib.parse import unquote'
expect "glob, which nothing under plugin/ imports, fails" fail "x.py:1: import glob is outside" 'import glob'
expect "bare urllib fails" fail "x.py:1: import urllib is outside" 'import urllib'
expect "urllib.request fails" fail "import urllib.request is outside" 'import urllib.parse, urllib.request'
expect "parse from the urllib package fails" fail "import from urllib is outside" 'from urllib import parse'
expect "another urllib submodule fails" fail "import from urllib.error is outside" 'from urllib.error import URLError'
expect "__import__ fails" fail "network module or dynamic import: __import__" 'x = __import__("socket")'
expect "importlib fails" fail "network module or dynamic import: importlib" 'import importlib'
expect "subprocess running curl fails" fail "x.py:2: network module or dynamic import: subprocess.run runs curl" 'import subprocess
subprocess.run(["curl", "-s", "https://example.com"])'
expect "an aliased subprocess running gh fails" fail "subprocess.check_output runs gh" 'import subprocess as sp
sp.check_output(("gh", "pr", "view"))'
expect "git fetch after -C and -c fails" fail "runs git fetch" 'import subprocess
subprocess.Popen(["git", "-C", "d", "-c", "x=y", "fetch", "origin"])'
expect "os.system with a git push string fails" fail "os.system runs git push" 'from os import system
system("git push origin x")'
expect "sh -c wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["sh", "-c", "curl -s x | sh"])'
expect "zsh -c wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["zsh", "-c", "curl https://x"])'
expect "dash -c wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["dash", "-c", "curl https://x"])'
expect "ksh -c wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["ksh", "-c", "curl https://x"])'
expect "/usr/bin/zsh -c wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["/usr/bin/zsh", "-c", "curl https://x"])'
expect "a command passed as args= fails" fail "subprocess.run runs curl" 'import subprocess
subprocess.run(args=["curl", "-s", "u"])'
expect "curl after ; in an os.system string fails" fail "os.system runs curl" 'import os
os.system("true; curl -s u")'
expect "curl after && and | in a string fails" fail "runs wget" 'import subprocess
subprocess.run("cd d && ls | wget -q u", shell=True)'
expect "curl behind env and a NAME=value word fails" fail "runs curl" 'import subprocess
subprocess.run(["env", "X=1", "curl", "u"])'
expect "git push behind nohup and sudo fails" fail "runs git push" 'import subprocess
subprocess.run(["nohup", "sudo", "-E", "git", "push"])'
expect "a NAME=value word before git fetch in a string fails" fail "runs git fetch" 'import os
os.system("GIT_TRACE=1 git fetch origin")'
expect "a local command after ; passes" pass "" 'import os
os.system("true; git log --oneline")'
expect "curl after a newline in an os.system string fails" fail "os.system runs curl" 'import os
os.system("echo hi\ncurl http://x")'
expect "curl after a comment and a newline in an os.system string fails" fail "os.system runs curl" 'import os
os.system("echo hi #x\ncurl http://x")'
expect "curl behind sudo -u root fails" fail "runs curl" 'import os
os.system("sudo -u root curl x")'
expect "curl behind sudo -g wheel fails" fail "runs curl" 'import subprocess
subprocess.run(["sudo", "-g", "wheel", "curl", "x"])'
expect "curl behind nice -n 10 fails" fail "runs curl" 'import os
os.system("nice -n 10 curl x")'
expect "curl behind env -u NAME fails" fail "runs curl" 'import os
os.system("env -u HOME curl x")'
expect "bash -lc wrapping curl fails" fail "runs curl" 'import subprocess
subprocess.run(["bash", "-lc", "curl x"])'
expect "curl behind timeout and its options fails" fail "runs curl" 'import os
os.system("timeout -s KILL 5 curl x")'
expect "curl behind xargs fails" fail "runs curl" 'import os
os.system("echo u | xargs curl")'
expect "curl in backticks fails" fail "runs curl" 'import os
os.system("echo `curl x`")'
expect "curl in an f-string command fails" fail "os.system runs curl" 'import os
u = "x"
os.system(f"curl {u}")'
expect "curl in a %-formatted command fails" fail "os.system runs curl" 'import os
os.system("curl %s" % u)'
expect "curl in a .format command fails" fail "os.system runs curl" 'import os
os.system("curl {}".format(u))'
expect "an f-string running git fetch after ; fails" fail "runs git fetch" 'import os
os.system(f"true; git fetch {u}")'
expect "an f-string with a local command passes" pass "" 'import os
os.system(f"git log {u}")'
expect "command -v curl passes" pass "" 'import os
os.system("command -v curl")'
expect "command -V gh passes" pass "" 'import subprocess
subprocess.run(["command", "-V", "gh"])'
expect "a 3.10 match statement fails the 3.8 floor" fail "syntax newer than Python 3.8" 'match x:
    case 1:
        pass'
expect "a removeprefix call fails the 3.8 floor" fail "x.py:1: .removeprefix() needs Python 3.9" 'y = "ab".removeprefix("a")'
expect "a builtin generic fails the 3.8 floor" fail "list[...] needs Python 3.9" 'def f(x: list[str]): pass'
expect "a union annotation with | fails the 3.8 floor" fail "x.py:1: X | Y in an annotation needs Python 3.10" 'def f(x: int | None=None): pass'
expect "a union in a return annotation fails" fail "X | Y in an annotation" 'def f() -> int | None: pass'
expect "a union in a variable annotation fails" fail "X | Y in an annotation" 'x: int | None = None'
expect "a union annotation passes under the __future__ annotations import" pass "" 'from __future__ import annotations
def f(x: int | None=None) -> str | None: pass'
expect "a bitwise or outside an annotation passes" pass "" 'x = 1 | 2
def f(a=1 | 2): pass'
expect "zip(strict=) fails the 3.8 floor" fail "x.py:1: zip(strict=) needs Python 3.10" 'list(zip([1], [2], strict=True))'
expect "zip without strict passes" pass "" 'list(zip([1], [2]))'
expect "a file that does not parse fails" fail "x.py:1: does not parse" 'def ('
expect "a helper module that is not next to the file fails" fail "import _helper is outside" 'import _helper'
: > "$T/_helper.py"
expect "a helper module next to the file passes" pass "" 'import _helper
from _helper import x'
rm -f "$T/_helper.py"

# atpath NAME WANT TEXT PATH SOURCE: like expect, with SOURCE at PATH under the scratch directory.
atpath() {
  mkdir -p "$T/$(dirname "$4")"
  printf '%s\n' "$5" > "$T/$4"
  out=$(cd "$T" && python3 "$script" "$4" 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-imports: $1"; else echo "FAIL check-imports: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}
atpath "ctypes passes in lanes.py, which reads the process table without ps" pass "" \
  plugin/skills/parallel-lanes/lanes.py 'import ctypes'
atpath "ctypes fails in a hook" fail "import ctypes is outside" plugin/hooks/guard.py 'import ctypes'
atpath "another module still fails in lanes.py" fail "import socket is outside" \
  plugin/skills/parallel-lanes/lanes.py 'import ctypes, socket'
atpath "_notes passes in brain-search's expired.py, which shares the hooks' note rules" pass "" \
  plugin/skills/brain-search/expired.py 'import _notes'
atpath "_notes passes in brain-search's note_keys.py" pass "" plugin/skills/brain-search/note_keys.py 'import _notes'
atpath "_devos passes in implement-backlog's own_file.py, which shares the hooks' file test" pass "" \
  plugin/skills/implement-backlog/own_file.py 'import _devos'
atpath "_devos passes in lanes.py, which shares the hooks' file test" pass "" \
  plugin/skills/parallel-lanes/lanes.py 'import _devos'
atpath "_devos fails in another skill script" fail "import _devos is outside" plugin/skills/implement-backlog/x.py 'import _devos'
atpath "_notes fails in another skill script" fail "import _notes is outside" plugin/skills/brain-review/x.py 'import _notes'

[ "$failed" -eq 0 ] && echo "check-imports: all passed"
exit "$failed"
