# Coffee Log — Spec

A personal iOS app for logging the coffees I drink (mostly AeroPress, from a
rotating roastery subscription) and getting better at identifying tasting notes.

Distribution: personal device / TestFlight only. No backend, no accounts.

## Goals

1. **Log** every coffee: where it's from, what it is, how I brewed it, whether I liked it.
2. **Learn** tasting notes: build vocabulary and get feedback on what I'm picking up.

## Data model

- **Coffee** — one bag.
  name, roaster, origin (country), region, producer, variety, process,
  roast level, roast date, roaster's tasting notes, photo of the bag.
- **Tasting** — one cup of a Coffee (a Coffee has many Tastings).
  date, rating (1–5), would buy again, my flavor notes, comments,
  sensory scores (acidity, sweetness, body, bitterness, 1–5),
  AeroPress recipe (dose g, water g, temp °C, grind, brew time, inverted).

Flavor notes are plain strings. Suggested notes come from a built-in flavor
wheel (`FlavorWheel.swift`), grouped into categories; custom notes are allowed.

## v1 — Logging (current)

- Coffees tab: list of bags, add/edit/delete, detail page with roaster notes and cups.
- Log a cup from a coffee: rating, flavor notes (wheel picker), sensory scores, recipe, comments.
  Recipe pre-fills from the last cup of the same coffee.
- "Compare with roaster" reveal on the tasting form; matched notes highlighted in cup rows.
- Cups tab: every tasting, newest first.

## v2 — Learning (next)

- Blind tasting flow: pick notes first, then reveal roaster notes and score the match.
- Guided drill-down picker (category → subcategory → note) instead of a flat grid.
- Insights: which notes I reliably detect, which I miss, by origin/process (Swift Charts).
- Per-note learning cards: what "stone fruit" or "black tea" tastes like and how to practice it.

## Later / maybe

- iCloud sync (models already use defaults + optional relationships to stay CloudKit-compatible).
- Scan the bag label to pre-fill a Coffee.
- Home screen widget: "what am I drinking now".
