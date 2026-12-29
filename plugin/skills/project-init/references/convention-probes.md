# Convention probes

Example probes for step 5 of project-init, per conventions skill. A skill's own `Probes:` line and its `references/` file come first.

| Skill | Probe |
|---|---|
| typescript | `"strict": true` in `tsconfig.json`; the skill's `Probes:` line for `any`, a reasonless `@ts-expect-error` and casts on external data; a configured import alias, and `rg -n "from ['\"](\.\./){3,}"` for deep relative imports |
| web-framework | handlers, views and actions that read input without a schema parse; mutation endpoints that never call the session helper or check ownership; the `Probes:` line of `references/<framework>.md` (for Next.js: `'use server'` files, secrets in `NEXT_PUBLIC_` variables, database imports outside the Data Access Layer); `'use client'` files with no state or event handler |
| error-handling, TypeScript | empty `catch {}` with no comment inside it; `.catch(() => {})` on a promise; `throw new Error(` inside a `catch` without `cause`; `.stack` or raw errors in API responses; more than one error-response shape |
| testing, TypeScript | date fixtures without an offset or `Z`; `vi.mock`/`jest.mock` factories that do not spread the original module; raised `retries` or timeouts in test config |
| error-handling and testing, Python | a bare `except:` or an `except` whose body is `pass`; `raise` inside `except` without `from`; `traceback.format_exc()` in a response; naive `datetime(...)` fixtures; `MagicMock()` standing in for a whole module; `--reruns` or `flaky` markers |
| error-handling and testing, Go | `_ =` discarding an error; an empty `if err != nil {}`; `fmt.Errorf` with `%v` where the cause is needed; `err.Error()` written to a response; `time.Now()` or `time.Sleep` in `*_test.go` |
| error-handling and testing, PHP | an empty `catch (...) {}` or the `@` operator; `throw new` inside `catch` without the previous exception; `getTraceAsString()` in a response; `new DateTime('...')` fixtures without an offset; `sleep()` in tests |
| monitoring | a `/health` handler that queries the database; paging alerts without a runbook link; log calls that build the message from interpolated values or write an email, token or request body |
| defensive-coding | webhook or event handlers with several side effects and no per-effect try/catch; hook scripts that grep a command without joining its lines |
