# Backlog

<!-- Item format and rules: the developer-os audit-to-backlog skill. Finished items move to
     TODO-done.md. Delete the EXAMPLE-01 item below once you add real ones: it is not work, and the
     docs-sync skill reports it as template residue. -->

## P0

## P1

- [ ] EXAMPLE-01 · P1 · Retry webhook deliveries with backoff
  - Where: `src/webhooks/deliver.ts:40`
  - Problem: a failed delivery is dropped without a retry.
  - Evidence: `deliver()` returns after the first non-2xx response (`src/webhooks/deliver.ts:52`).
  - Fix: retry with exponential backoff, then mark the delivery failed.
  - Size: S
  - Done when: a failed delivery is retried 3 times with exponential backoff, then marked failed.
  - Check: `test -f src/webhooks/deliver.test.ts && grep -q 'retries a failed delivery' src/webhooks/deliver.test.ts && pnpm vitest run src/webhooks/deliver.test.ts -t 'retries a failed delivery'`

## P2

## P3

## Implementation sessions

<!-- 5–7 related items per session, never mixing P0 and P3, e.g. Session 1: SEC-01, SEC-02 -->
