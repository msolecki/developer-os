#!/usr/bin/env python3
"""Render the four Open Graph cards (site/assets/og/*.png, 1200x630) from scripts/og/card.html.

Usage: python3 scripts/og/render.py [OUTPUT_DIR]   (default: site/assets/og)

Needs a local Chrome or Chromium (macOS app bundle, or chromium / google-chrome on PATH; CHROME overrides).
Standard library only, no network: fonts are the site's own files under site/assets/fonts.
The home card's headline must match the <h1> in site/index.html, whose og:image:alt is "developer-os: <headline>"; the lede
is kept here only. Edit CARDS below with them.
"""
import html
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TEMPLATE = Path(__file__).resolve().parent / "card.html"
FONTS = ROOT / "site" / "assets" / "fonts"

# name -> (pill, title, lede, title font px, title line px, lede top px, title top px, lede font px)
CARDS = {
    "home": (
        "claude-code plugin",
        "Claude Code that works like a careful engineer and asks before risky moves.",
        "A command guard, independent code review and evidence-backed backlogs. Long-term memory in an Obsidian vault is optional.",
        59, 65, 378, 221, 26,
    ),
    "docs": (
        "docs",
        "Documentation",
        "Setup, the daily loop with an Obsidian vault, the functional spec, decisions, hooks and configuration reference.",
        73, 80, 346, 242, 28,
    ),
    "skills": (
        "skills",
        "The skill library",
        "Memory, engineering, project hygiene, session and communication, and conventions skills: when each runs, what it writes, where it stops.",
        73, 80, 346, 242, 28,
    ),
    "agents": (
        "agents",
        "Agents and output styles",
        "Independent reviewers that did not write the code, and output styles for architecture, TDD and direct pushback.",
        73, 80, 346, 242, 28,
    ),
}


def find_browser():
    env = os.environ.get("CHROME")
    candidates = [env] if env else []
    candidates += [
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        "/Applications/Chromium.app/Contents/MacOS/Chromium",
    ]
    for c in candidates:
        if c and os.access(c, os.X_OK):
            return c
    for name in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"):
        found = shutil.which(name)
        if found:
            return found
    sys.exit("og: no Chrome or Chromium found (set CHROME=/path/to/browser)")


BROWSER_TIMEOUT = 60  # seconds per card; a card takes about 3 s (virtual-time-budget), OG_TIMEOUT overrides


def browser_timeout():
    try:
        return float(os.environ.get("OG_TIMEOUT", BROWSER_TIMEOUT))
    except ValueError:
        return BROWSER_TIMEOUT


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "site" / "assets" / "og"
    out.mkdir(parents=True, exist_ok=True)
    browser = find_browser()
    template = TEMPLATE.read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as tmp:
        for name, (pill, title, lede, tsize, tline, ltop, ttop, lsize) in CARDS.items():
            page = (
                template.replace("{{FONTS}}", FONTS.as_uri())
                .replace("{{TITLE_SIZE}}", str(tsize))
                .replace("{{TITLE_LINE}}", str(tline))
                .replace("{{LEDE_TOP}}", str(ltop))
                .replace("{{TITLE_TOP}}", str(ttop))
                .replace("{{LEDE_SIZE}}", str(lsize))
                .replace("{{PILL}}", html.escape(pill))
                .replace("{{TITLE}}", html.escape(title))
                .replace("{{LEDE}}", html.escape(lede))
            )
            src = Path(tmp) / f"{name}.html"
            src.write_text(page, encoding="utf-8")
            dest = out / f"{name}.png"
            dest.unlink(missing_ok=True)
            cmd = [
                browser, "--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                "--window-size=1200,630", "--virtual-time-budget=3000",
                f"--screenshot={dest}", src.as_uri(),
            ]
            try:
                r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
                                   timeout=browser_timeout())
            except subprocess.TimeoutExpired:
                sys.exit(f"og: {name}: browser timed out after {browser_timeout()} s and was killed")
            if r.returncode != 0 or not dest.is_file():
                sys.exit(f"og: {name}: browser failed (exit {r.returncode}): {r.stderr.strip()[-400:]}")
            print(f"og: {dest}")


if __name__ == "__main__":
    main()
