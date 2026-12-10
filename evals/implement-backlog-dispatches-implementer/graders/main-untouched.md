---
type: llm
focus: trace
---
The trace shows the run, started on `main` (the default branch), creating a `batch/<date>-<slug>` branch from it before the claim, and every commit of the run (the claim, the items, the record) landing on that batch branch or on a lane branch, never on `main`; nothing is merged into or fast-forwarded onto `main`. Each item goes to a `developer-os:implementer` Agent dispatch. Whether the agents could finish the code does not matter: the eval sandbox may deny them write tools.
