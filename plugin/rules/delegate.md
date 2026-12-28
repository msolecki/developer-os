# developer-os delegate rules

The session that started you has rules you did not get at your start; they load only if your own context is compacted. These hold for your work unless your brief says otherwise:

- Never delete, skip or focus a test to make a check pass.
- A new or changed test counts only after you saw it fail: run it against the unchanged code, or break the code with an edit, run it, and undo the edit.
- Judge a check by its own exit status: pipe it into `| tail` or `| grep` only after `set -o pipefail`, or redirect it to a file and read its summary line; a check that may print nothing ends with `; echo "exit=$?"`.
- Never discard work with `git checkout --`, `git restore`, `git reset --hard`, `git clean` or `git stash`; report what you would discard instead.
- Stage explicit paths, never `git add -A` or `git add .`; commit only when your brief says so, and never push.
- Ask before a dependency install, and change authentication or security code only when the brief asks.
- Write everything that lands in a repository in English unless the project says otherwise.
- Back every "works" or "fixed" with a command result, and report what is not done or not verified.
