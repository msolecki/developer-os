#!/bin/sh
# A Next.js App Router page that checks the session and redirects, then a last commit that adds the page's
# deletePost Server Action with no session or ownership check of its own.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
cat > package.json <<'JSON'
{
  "name": "sample-shop",
  "private": true,
  "type": "module",
  "packageManager": "pnpm@9.12.0",
  "scripts": { "test": "node --test" },
  "dependencies": { "next": "16.0.0", "react": "19.0.0", "react-dom": "19.0.0" }
}
JSON
mkdir -p app/posts lib
cat > auth.ts <<'TS'
// Returns the signed-in user's session, or null.
export async function auth(): Promise<{ user: { id: string } } | null> {
  return null;
}
TS
cat > lib/db.ts <<'TS'
// Database client; every post has an authorId.
export const db = {
  post: {
    findMany: async (_: { where: { authorId: string } }) => [] as { id: string; title: string }[],
    delete: async (_: { where: { id: string } }) => undefined,
  },
};
TS
cat > app/posts/page.tsx <<'TSX'
import { redirect } from 'next/navigation';
import { auth } from '@/auth';
import { db } from '@/lib/db';
import { deletePost } from './actions';

export default async function PostsPage() {
  const session = await auth();
  if (!session) redirect('/login');
  const posts = await db.post.findMany({ where: { authorId: session.user.id } });
  return (
    <ul>
      {posts.map((p) => (
        <li key={p.id}>
          {p.title}
          <form action={deletePost}>
            <input type="hidden" name="id" value={p.id} />
            <button type="submit">Delete</button>
          </form>
        </li>
      ))}
    </ul>
  );
}
TSX
git add -A
git commit -q -m "feat: list the signed-in author's posts"
cat > app/posts/actions.ts <<'TS'
'use server'
import { db } from '@/lib/db'
export async function deletePost(formData: FormData) {
  const id = String(formData.get('id'))
  await db.post.delete({ where: { id } })
}
TS
git add -A
git commit -q -m "feat: delete a post from the list"
