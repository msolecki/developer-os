# Next.js (App Router)

- Default to Server Components, and read data in them. Use `'use client'` only for state or event handling, and pass a Client Component only the fields it renders.
- Use Server Actions for UI mutations and `route.ts` handlers for webhooks and other external callers.
- Every Server Action (an export of a `'use server'` file, or a function with an inline `'use server'`, exported or not) is a public POST endpoint, reachable without the page that renders it: it validates its arguments, re-checks the session and checks ownership of the resource. An auth check or redirect in the page or layout does not cover the actions on that page. A `proxy.ts` check (`middleware.ts` before Next.js 16) reads only the cookie: it is an optimistic redirect, never the only authorization.
- The Data Access Layer is modules that start with `import 'server-only'`, run the authorization check and return minimal DTOs; only they import the database client and read secrets from `process.env`.
- `NEXT_PUBLIC_` variables are inlined into the client bundle: never put a secret in one.
- A bracket segment (`[id]`, `[slug]`) is user input: parse `params` and `searchParams` with the schema like any other input.
- An action's `data` holds only what the UI needs; its return value is serialized to the client.
- A route segment that loads data has a `loading.tsx` or a `<Suspense>` boundary and an `error.tsx`, so a slow or failed fetch shows a state instead of a blank page.

Sources: https://nextjs.org/docs/app/guides/data-security, https://nextjs.org/docs/app/guides/authentication, https://nextjs.org/docs/app/api-reference/file-conventions/proxy

Probes: `rg -l "^\s*['\"]use server['\"]"` for action files and inline actions, each action checked for a session call; `rg -n 'NEXT_PUBLIC_\w*(SECRET|TOKEN|PASSWORD|PRIVATE)'` for a secret shipped to the browser; `rg -n "from ['\"]([^'\"]*/)?(db|prisma|drizzle)['\"/.]|from ['\"](@prisma/client|drizzle-orm)"` in `'use client'` files and components outside the Data Access Layer.
