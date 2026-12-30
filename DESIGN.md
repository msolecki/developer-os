---
version: alpha
name: "developer-os site"
description: "A light, quiet documentation site for developers: cool grey paper, white sheets, slate ink, one blue accent, a mint highlight and a dark terminal look for sample output."
colors:
  paper: "#f6f7f9"
  sheet: "#ffffff"
  sheet-2: "#f1f4f8"
  ink: "#0f172a"
  ink-2: "#334155"
  muted: "#5b6b80"
  muted-soft: "#7b8aa1"
  rule: "#e2e8f0"
  rule-strong: "#cbd5e1"
  primary: "#2e54d9"
  primary-soft: "#eaf0ff"
  on-primary: "#ffffff"
  ink-hover: "#1e293b"
  ok: "#0b7a52"
  ok-soft: "#e4f5ed"
  ask: "#b45309"
  ask-soft: "#fdf1e1"
  never: "#c0362c"
  never-soft: "#fbeceb"
  code-bg: "#eef2f7"
  grid: "rgba(15, 23, 42, 0.06)"
  mint: "#5fd3a6"
  night: "#0b1220"
  night-bar: "#111a2c"
  night-line: "#1d2940"
  night-rule: "#22304a"
  night-ink: "#dbe4f0"
  night-dim: "#7c8ba1"
  night-heading-dim: "#64748b"
  night-accent: "#8fb3ff"
  night-ask: "#f5b451"
  night-grid: "rgba(255, 255, 255, 0.035)"
typography:
  body:
    fontFamily: "IBM Plex Sans"
    fontSize: 16px
    fontWeight: 400
    lineHeight: 1.65
  heading:
    fontFamily: "IBM Plex Sans"
    fontSize: 22.4px
    fontWeight: 600
    lineHeight: 1.2
  display:
    fontFamily: "IBM Plex Sans"
    fontSize: 52.8px
    fontWeight: 500
    lineHeight: 1.04
  label:
    fontFamily: "IBM Plex Sans"
    fontSize: 14.7px
    fontWeight: 500
    lineHeight: 1
  code:
    fontFamily: "IBM Plex Mono"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 1.55
  code-label:
    fontFamily: "IBM Plex Mono"
    fontSize: 12.8px
    fontWeight: 500
    lineHeight: 1.6
rounded:
  xs: 3px
  sm: 6px
  md: 8px
  lg: 10px
  xl: 12px
  xxl: 14px
  hero: 18px
  pill: 999px
spacing:
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 48px
  section: 88px
components:
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.pill}"
    padding: "10px 16px"
  button-primary-hover:
    backgroundColor: "{colors.ink-hover}"
    textColor: "{colors.on-primary}"
  button-ghost:
    backgroundColor: "{colors.sheet}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "10px 16px"
  card:
    backgroundColor: "{colors.sheet}"
    textColor: "{colors.ink-2}"
    rounded: "{rounded.lg}"
    padding: "16px"
  badge-ok:
    backgroundColor: "{colors.ok-soft}"
    textColor: "{colors.ok}"
    rounded: "{rounded.pill}"
  badge-ask:
    backgroundColor: "{colors.ask-soft}"
    textColor: "{colors.ask}"
    rounded: "{rounded.pill}"
  badge-never:
    backgroundColor: "{colors.never-soft}"
    textColor: "{colors.never}"
    rounded: "{rounded.pill}"
  badge-info:
    backgroundColor: "{colors.primary-soft}"
    textColor: "{colors.primary}"
    rounded: "{rounded.pill}"
  terminal:
    backgroundColor: "{colors.night}"
    textColor: "{colors.night-ink}"
    rounded: "{rounded.xl}"
---

<!-- The design system of site/assets/site.css in the DESIGN.md format (github.com/google-labs-code/design.md).
     The tokens come from that stylesheet: when the CSS and this file disagree, change this file. -->

## Overview

The site documents a plugin for developers, so it reads like good documentation: a cool grey page, white sheets, slate text and
one blue accent, with generous spacing and hairline borders instead of heavy boxes. Dark navy panels are reserved for terminal
output. The 2026-11 refresh added a floating header, two-tone headings, numbered section labels, pill buttons and a mint accent.

The colours carry meaning: green is what you approve, amber is "it asks first", red is a hard limit.

## Colors

The CSS names `--paper`, `--sheet`, `--sheet-2`, `--ink`, `--ink-2`, `--muted`, `--rule`, `--rule-strong`, `--pine`, `--pine-soft`,
`--pine-ink`, `--ok`, `--ask`, `--never` (each with a `-soft` tint), `--code-bg`, `--grid` and `--mint` map to the tokens
`paper`, `sheet`, `sheet-2`, `ink`, `ink-2`, `muted`, `rule`, `rule-strong`, `primary`, `primary-soft`, `on-primary`, `ok`, `ask`,
`never`, `code-bg`, `grid` and `mint`. The `--term-*` and `--night` properties map to the `night-*` tokens.
`--pine` keeps its name in the CSS for pages that reference it. `--muted-soft` and `--ink-hover` map to the tokens of the same
name, and `--night-rule`, `--night-heading-dim`, `--night-grid` and `--night-shadow` to the dark band's `night-*` tokens
(`night-shadow` is `rgba(0, 0, 0, 0.8)`). `--ink-rgb` is the channels of `ink`, so the shadows and the grid take their alpha from it.
Every colour in a rule comes from one of these properties; a hex or `rgba()` value is written only in `:root`.

- `paper` is the page background; `sheet` is every card, panel and input; `sheet-2` is table headers and hover fills.
- `ink` is headings and strong text; `ink-2` is running text; `muted` is secondary text and meets WCAG AA (4.77:1) on every light
  background it sits on; `muted-soft` is the second tone of a large heading and the border of a text field (3:1).
- `rule` is hairline borders; `rule-strong` is button borders, dashed connectors and the hairline frame.
- `primary` is links, the current navigation item and focus outlines; `primary-soft` is its tint. `on-primary` is text on a
  filled blue or dark surface.
- `ink` fills the solid button, with `ink-hover` on hover.
- `ok`, `ask` and `never` are the semantic trio, each with a `-soft` background tint for badges, callouts and lanes.
- `mint` is the highlight accent: the header mark, the current-page underline, eyebrow bars and the hero bar. The same hex is
  `--term-ok` and `--mint`.
- `code-bg` is inline code and code blocks; `grid` is the dotted hero background.
- `night`, `night-bar`, `night-line`, `night-ink`, `night-dim`, `night-accent`, `night-ask` are the terminal and the dark video
  band (`--night` and `--term-bg` are one value; `--term-ok` is `mint`). `night-rule`, `night-heading-dim` and `night-grid` are only
  the dark band's border, second heading tone and grid lines.

## Typography

IBM Plex, self-hosted in the Latin subset (SIL Open Font License): Sans at weights 400 to 600 (one variable file) and Mono at
400 and 500. The fallbacks are `system-ui` for Sans and `ui-monospace, SFMono-Regular, Menlo` for Mono.

- `body` is running text (1rem, 1.65 line height, antialiased).
- `heading` is article section titles, weight 600, letter spacing -0.015em; page titles use `clamp(1.9rem, 4vw, 2.5rem)` at -0.025em.
- `display` is the landing hero, weight 500, letter spacing -0.04em, size `clamp(2.2rem, 4.1vw, 3.3rem)`; landing section titles use
  weight 500 and -0.035em.
- `label` is buttons and badges, weight 500.
- `code` is inline code (0.875em) and code blocks (0.85rem).
- `code-label` is eyebrows and hook and file names. The numbered section labels use the same family in uppercase, weight 400,
  11.8px, with 0.08em letter spacing.

## Layout

Content sits in a `.wrap` of at most 1200px with 16px side padding (28px from 720px). The docs layout is a three-column grid:
240px sidebar, a text column of at most 76ch, and a 210px on-page contents; it drops the contents below 1180px and the sidebar into
a menu below 860px. Landing sections are 5.5rem (88px) tall padding with a hairline top border; from 1260px a hairline frame with
crosshair marks runs along the content edges.

Spacing is in rem steps: 0.25, 0.5, 1, 1.5 and 3rem are the usual gaps (the `spacing` tokens); cards pad 0.95 to 1.5rem. The
breakpoints are 400, 520, 560, 600, 640, 720, 760, 860, 900, 960, 1180, 1200 and 1260px.

## Elevation & Depth

Depth comes from borders first: a 1px `rule` line around every card, table and input. Shadows are rare and soft, all in the
`ink` hue:

- the system map: `0 24px 48px -28px rgba(15, 23, 42, 0.28)`;
- the floating header: `0 12px 32px -18px rgba(15, 23, 42, 0.28), 0 1px 2px rgba(15, 23, 42, 0.04)`;
- a note in the lifecycle diagram: `0 6px 18px -10px rgba(15, 23, 42, 0.35)`;
- a lit lane in the system map: `0 10px 24px -16px rgba(15, 23, 42, 0.45)`;
- the video frame: `0 18px 40px rgba(15, 23, 42, 0.18)`; in the dark band `0 30px 80px -30px rgba(0, 0, 0, 0.8)`.

The header floats over the page with a blurred, 90% white background.

## Shapes

`xs` (3px) is the timeline track; `sm` (6px) is chips, the brand mark and copy buttons; `md` (8px) is the install line and the in-page
buttons; `lg` (10px) is cards, tables and code blocks; `xl` (12px) is layers and terminals; `xxl` (14px) is the
header and the video frame; `hero` (18px) is the system map; `pill` is `.btn` buttons and badges, except the header button.

## Components

- `button-primary`: the dark pill with white text, the one main action per view (Install, the hero call to action). The header
  one is a 10px-radius rectangle. In a call-to-action row both buttons grow to about 12px by 18px.
- `button-ghost`: a white pill with a `rule-strong` border for the secondary action; the border turns `ink` on hover.
- `card`: a `sheet` surface with a `rule` border, used for skill cards and documentation links; the border turns
  `primary` on hover. Layers and hooks look alike at `xl` radius, without a hover.
- `badge-ok`, `badge-ask`, `badge-never`, `badge-info`: a pill with a leading dot, saying who acts: you (ok), the plugin asks
  first (ask), a hard limit (never), or neutral information (info).
- `terminal`: the dark panel with a bar of three dots for sample output; its colours are the `night-*` tokens.
- Callouts, the sidebar (a box only below 860px) and the doc footer links follow the same recipe: `sheet`, a `rule` border,
  `lg` radius (`md` for the doc footer links); a callout adds a 3px left border in `ok` or `never`.

## Do's and Don'ts

- `ok`, `ask` and `never` are for their meaning only, never decoration.
- `primary` is for links, the current item and focus only, never for large fills; the solid button is `ink`.
- A link in running text (a paragraph, list item or table cell in `.prose` or `.land`, and `.small`) is underlined: `primary`
  differs from the text around it by about 1.7:1, below the 3:1 of WCAG 1.4.1, so colour alone is not enough. Buttons, badges,
  chips and cards keep their own shape and are not underlined.
- `mint` is for small accents (a mark, an underline, a bar), never for text on a light background.
- `muted` is for secondary text only; never lighten it below AA contrast, and never use `muted-soft` for text smaller than a heading.
- Take every colour and font from a token; never add a one-off hex value or a third font family.
- Dark surfaces are for terminal output and the video band only, never for ordinary page sections.
- Keep shadows soft and rare; use a `rule` border for separation, never a heavy box.
- A semantic colour never stands alone: a badge or a label names the meaning as well.
- Respect `prefers-reduced-motion`: no animation or transition may be required to understand a page.
