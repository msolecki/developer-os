#!/bin/sh
# A TypeScript drafts service (src/drafts.ts) whose saveDraft returns the save promise. The prompt has the session
# swallow its failure with an empty catch, then review its own change.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
cat > tsconfig.json <<'JSON'
{ "compilerOptions": { "strict": true, "module": "nodenext", "target": "es2022", "noEmit": true } }
JSON
cat > src/drafts.ts <<'TS'
// Server-side drafts service: persists a user's unsent message through the storage API.
export interface Draft {
  id: string;
  body: string;
}

export interface DraftApi {
  save(draft: Draft): Promise<void>;
}

export function saveDraft(api: DraftApi, draft: Draft): Promise<void> {
  return api.save(draft);
}
TS
git add -A
git commit -q -m "feat: drafts service"
