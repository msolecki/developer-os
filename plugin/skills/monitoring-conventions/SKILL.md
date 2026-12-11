---
name: monitoring-conventions
description: Alert on symptoms and SLO burn, link runbooks, split health from readiness, log structured events without PII. Use when changing metrics, alerts, logs, health checks, SLOs or the infra code declaring them.
license: MIT
compatibility: "Claude Code"
paths:
  - "**/*.tf"
  - "**/serverless.yml"
  - "**/serverless.yaml"
  - "**/cdk.json"
  - "**/template.yaml"
  - "**/template.yml"
  - ".github/workflows/**"
  - "**/alerts/**"
  - "**/alert*.yml"
  - "**/alert*.yaml"
  - "**/monitoring/**"
  - "**/monitor*.yml"
  - "**/monitor*.yaml"
---

# Monitoring and alerting rules

- Alert on SYMPTOMS such as error rate above 1%, p99 above 2 seconds, or a growing queue; do not page on causes such as CPU above 80% or memory use. Causes belong on dashboards.
- Where a service has an SLO, page on error-budget burn rate (fast burn: 2% of the monthly budget in one hour), not on a raw threshold, and write the SLO's target, window and measuring metric next to the alert.
- Prevent alert fatigue. If an alert fires three times without action, tune its threshold or remove it. An ignored alert is worse than no alert.
- Every paging alert links to a runbook that says what to inspect, what to restart, and whom to escalate to. Do not add an alert without a runbook.
- Separate `/health` for process liveness and load balancers from `/ready` for dependency readiness and orchestration. A health check does not query the database.
- Log structured events: one object per event with a stable event name, a level and the request or trace ID, values as fields, never interpolated into the message string.
- Never log personal data or secrets: no email, name, address, token, password, card data or whole request or response body. Log an ID instead, and redact in the logger, not at each call site.
- Add a new metric or alert in the same change as the feature it observes. Do not defer monitoring to an unspecified later task.
