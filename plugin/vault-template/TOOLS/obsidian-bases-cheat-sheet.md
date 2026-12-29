---
type: reference
status: active
created: 2026-03-02
updated: 2026-03-02
project:
tags: [obsidian, bases]
summary: "The three views in _views/ and how to change them."
---

## Context

A reference note is something you look up rather than reason about. Bases and Templates are core
plugins: Settings, Core plugins.

## Decision

- `_views/Inbox.base`: notes in `_inbox/`. Review them there: re-check the
  files a note's `refs` name, in the properties panel set `status: active`, and `updated` and `verified` to today, then move the file to a topic
  folder; or set `status: archived` and move it to `_archive/`. Before you change `updated` on a note tagged
  `compiled` that has no `compiled:` date, copy the old `updated` there.
- `_views/Stale.base`: active notes whose `updated` date is more than 180 days old.
- `_views/By project.base`: active notes grouped by `project`.
- A `.base` file is YAML with `filters`, `formulas`, `properties` and `views`. Edit it in the Bases
  toolbar or as text; the reference is the Obsidian help page "Bases syntax".
- `.obsidian/types.json` declares `created` and `updated` as dates and `sources` as a list, so the Stale filter compares
  dates, not text.

## Why

This note's `updated` date is old on purpose, so `Stale.base` has something to show. Re-read a
stale note, and the files its `refs` name, then either set `verified` and `updated` to today, rewrite it, or set `status: archived`. A compiled note keeps its old date in `compiled:` first, as above.

## Links

- [[write-the-note-you-wanted-to-find]]
