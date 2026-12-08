# Error handling in TypeScript

| Rule | Write | Not |
|---|---|---|
| Cause chain | `throw new AppError("charge failed", { cause: err })` | `throw new Error(err.message)` |
| Explicit result | `{ ok: true, data } \| { ok: false, error }`, or throw | `return null` on failure |
| One envelope | `{ error: { code: "CART_EMPTY", message, details? } }` from one helper | a raw `err` or `err.stack` in a response |
| Log or propagate | log in the handler that answers the request | `logger.error(err); throw err` |
| No silent swallow | `catch (err) { if (!(err instanceof CacheMiss)) throw err; /* cache miss: fall through to the database */ }` | an empty `catch {}`, `.catch(() => {})`, or a commented `catch {}` that also swallows every other error |
| Not control flow | `findUser()` returns `User \| undefined` in a typed result | `try { getUser() } catch { createUser() }` |

Probes: `rg -n -U 'catch\s*(\([^)]*\))?\s*\{\s*\}'` for an empty catch; `rg -n '\.catch\(\s*(\([^)]*\)|\w+)\s*=>\s*(\{\s*\}|undefined|null)\s*\)'` for a promise catch that discards the error; `rg -n 'throw new Error\('` inside a `catch` without `cause`; `rg -n '\.stack'` in response code.
