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
- Scan the bag: take or choose a photo of the bag and the form fills in from the label.
  All on-device: Vision reads the text, Apple Intelligence (Foundation Models) structures it.
  Without Apple Intelligence (or if it fails) a rule-based parser fills what it can.
  Only empty text fields are filled, so scanning never overwrites what you typed.
- Log a cup from a coffee: rating, flavor notes, sensory scores, recipe, comments.
  Notes are captured voice-first: describe the cup out loud (or type), it's transcribed and turned
  into flavor notes (Apple Intelligence, or keyword matching against the flavor wheel as fallback).
  The flavor-wheel picker is the secondary way to add or adjust notes. The raw description is kept.
  Recipe pre-fills from the last cup of the same coffee.
- "Compare with roaster" reveal on the tasting form; matched notes highlighted in cup rows.
  Matches are exact (same note) or close (same flavor family: another note in that family, or
  family words like "berry-like" anywhere in the description), with a line explaining each close match.
- Notes are always one flavor each: "Strawberry, Pecan, Toffee" is split wherever notes come in.
- Cups tab: every tasting, newest first.
- Coffee guide (Claude): on each coffee, "About this coffee" (origin, process, variety, altitude, what
  to look for) and "How to brew it" (AeroPress recipe with the reasoning behind each setting from roast, process, density and freshness — no how-to steps — plus fixes for sour/bitter cups). Written
  once when the coffee is first opened (needs an Anthropic API key in Settings), saved on the coffee,
  regenerable; flags when the bag's details change. Grind sizes are given as settings on the grinder set in Settings (default Fellow Ode Gen 1). New cups start from the guide's recipe until the
  first cup is logged. Claude Sonnet 5.5, about 1¢ per coffee.
- Today's recipe (Claude): logging a cup opens with a recipe for this cup, planned from the bag and earlier
  cups' ratings and comments (small changes, with the reasoning), and fills in the measurements. The first cup
  uses the coffee guide's recipe.
- Tasting coach (Claude): "Not sure? Let Claude guide you" on the cup form opens a guided tasting. Claude asks one
  question at a time (aroma, acidity, sweetness, flavors from family to specific note, body, finish), with tappable
  answers or voice/typed replies, then fills in notes and a description. Coached blind: it isn't told the roaster's
  notes, so "Compare with roaster's notes" stays an honest test. No timing; start whenever the cup has cooled a bit.
- Insights tab (Swift Charts): totals, top coffees, flavor families you notice (with your average
  rating for cups containing them), notes in your 4★+ cups, and average rating by origin.

## v2 — Learning (next)

- Blind tasting flow: pick notes first, then reveal roaster notes and score the match.
- Guided drill-down picker (category → subcategory → note) instead of a flat grid.
- Insights: which notes I reliably detect, which I miss, by origin/process (Swift Charts).
- Per-note learning cards: what "stone fruit" or "black tea" tastes like and how to practice it.

## Future direction: wine (and other drinks)

Noted 2026-11-22. I may expand this beyond coffee to **wine**, with the same two goals:
log what I drink, and get better at identifying tasting notes. Not being built yet, but
design decisions should avoid locking the app into coffee-only.

What carries over directly: the bag/bottle → many tastings split, rating, "would buy again",
picking my notes then comparing with the producer's notes, the note picker UI, and learning insights.

What differs for wine:
- **Item details**: producer, wine name, grape(s)/blend, region/appellation, vintage, colour/style
  (red, white, rosé, sparkling, orange, fortified), ABV, price — instead of roaster/process/roast level.
- **Preparation**: serving temperature, decant time, glass — instead of the AeroPress recipe.
- **Structure scores**: acidity, tannin, body, sweetness, alcohol, finish length (WSET-style)
  — partly overlaps the coffee profile (acidity, sweetness, body).
- **Vocabulary**: a separate aroma wheel (primary fruit/floral/herbal, secondary oak/yeast,
  tertiary earth/leather/nut) instead of the coffee flavor wheel.

Likely shape when we get there: a `beverage` type on the item, beverage-specific detail and
prep fields, and one flavor vocabulary per beverage. The tasting/notes/comparison/insights
layer stays shared.

## Later / maybe

- iCloud sync (models already use defaults + optional relationships to stay CloudKit-compatible).
- Cloud vision model (e.g. Claude) for label scanning if on-device accuracy isn't good enough
  on real bags — would add networking and an API key.
- Home screen widget: "what am I drinking now".
