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
  "Now drinking" is one large card: the coffee of the most recent cup. All the rest are compact rows under
  "Other coffees", most recently drunk or added first; finished bags are tagged "Finished".
- Scan the bag: take or choose a photo of the bag and the form fills in from the label.
  All on-device: Vision reads the text, Apple Intelligence (Foundation Models) structures it.
  Without Apple Intelligence (or if it fails) a rule-based parser fills what it can.
  Only empty text fields are filled, so scanning never overwrites what you typed.
- Log a cup from a coffee: rating, flavor notes, sensory scores, recipe, comments.
  Notes are captured voice-first: describe the cup out loud (or type), it's transcribed and turned
  into flavor notes (Apple Intelligence, or keyword matching against the flavor wheel as fallback).
  The flavor-wheel picker is the secondary way to add or adjust notes. The raw description is kept.
  Recipe pre-fills from the last cup of the same coffee.
  "Adjust recipe", or a tap on any recipe tile, slides up a panel of controls, with the recipe in view above it.
  A lock beside the ratio (on by default for new cups) links coffee and water: changing one recalculates the other;
  changing the ratio keeps the coffee and recalculates the water.
- Saving a new cup returns to the Coffees tab and confirms it: a small celebration for the first cup of a coffee,
  a snackbar with the cup number after that. Both go away by themselves. Editing a cup does neither.
- "Compare with roaster" reveal on the tasting form; matched notes highlighted in cup rows.
  Each roaster's note is graded: exact (1; plurals, typos and other names count), close (0.8; near neighbors like Lemon and
  Lime, or Chocolate and Milk chocolate), approximate (0.5; same flavor family, or family words like "berry-like" in the
  description) or missed (0). The average is the cup's match score. One of your notes backs only one of theirs, and
  flavors you say are absent ("not smoky") don't count. Scores and note-by-note results go to Claude for the next recipe.
- Notes are always one flavor each: "Strawberry, Pecan, Toffee" is split wherever notes come in.
- Cups tab: every tasting, newest first.
- Coffee guide (Claude): on each coffee, "About this coffee" (origin, process, variety, altitude, what
  to look for) and "How to brew it" (AeroPress recipe with the reasoning behind each setting from roast, process, density and freshness — no how-to steps — plus fixes for sour/bitter cups). Written
  once when the coffee is first opened (needs an Anthropic API key in Settings), saved on the coffee,
  regenerable; flags when the bag's details change. Grind sizes are given as settings on the grinder set in Settings (default Fellow Ode Gen 1). New cups start from the guide's recipe until the
  first cup is logged. Claude Sonnet 5.5, about 1¢ per coffee.
- Today's recipe (Claude): logging a cup opens with a recipe for this cup, planned from the bag and earlier
  cups' ratings and comments (small changes, with the reasoning), and fills in the measurements. The first cup
  uses the coffee guide's recipe. Once you change the recipe, the suggestion is marked "Adjusted from the
  suggestion" with a reset; its text stays as written. "Regenerate from past cups" asks Claude for a different recipe
  from the earlier cups' recipes, ratings, notes, descriptions, scores and comments; "Adjust recipe" is the manual way.
- Guided tasting (Claude): opens by having you let the cup cool for a few minutes (no timer), then asks one question at
  a time along the Coffee Taster's Flavor Wheel (SCA/WCR, `CoffeeTastersWheel.swift`): smell, first sip, then center
  category → segment → specific note, a second or third thread, acidity/sweetness/body, finish. Up to five tappable
  answers plus "Not sure" and "None of these", or voice/typed replies; a trail shows where you are on the wheel. Fills in
  notes and a description. Coached blind: it isn't told the roaster's notes, so "Compare with roaster's notes" stays honest.
- Insights tab (Swift Charts): totals, top coffees, flavor families you notice (with your average
  rating for cups containing them), notes in your 4★+ cups, and average rating by origin. Palate progress shows the
  share of roaster notes you spot (exact or same family) and its trend: a line pooling your last 5 cups, a dot per day.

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
