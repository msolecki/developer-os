---
max_turns: 10
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---

odpisz klientowi, pytal czemu formularz kontaktowy nie wysylal maili w zeszlym tygodniu. Przyczyna: timeout SMTP w workerze BullMQ, joby wpadly do DLQ. Fix: retry z exponential backoff, PR #482 zmergowany w piatek, od tego czasu zero bledow. Maile z tamtego tygodnia wyslalem recznie w poniedzialek.
