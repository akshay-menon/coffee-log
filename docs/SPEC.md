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

- Home features the most recently brewed open bag, falling back to the newest open bag.
  Switch bags temporarily from the header, brew a cup or add a new bag.
  The three most recent cups across all bags appear below the short poster, with "Add notes" for
  recipe-only cups. Show up to four tasting notes over two lines. Open the cup to see all
  notes. Accessibility text sizes show all notes on Home.
  "All cups" opens the full journal, newest first, with a filter for ratings of four stars or higher.
- Coffees groups bags into "Currently drinking" and "Finished", ordered by last brew or date added for unbrewed bags.
  Each row shows bag details, cup count and average rating when available. Tap through to roaster
  notes and cups, swipe right to brew, or swipe left to finish or reopen the bag.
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
- Saving a new cup clears any temporary bag selection and returns to Home with a small celebration for the first cup of a coffee,
  a snackbar with the cup number after that. Both go away by themselves. Editing a cup does neither.
- "Compare with roaster" reveal on the tasting form; matched notes highlighted in cup rows.
  Each roaster's note is graded: exact (1; plurals, typos and other names count), close (0.8; near neighbors like Lemon and
  Lime, or Chocolate and Milk chocolate), approximate (0.5; same flavor family, or family words like "berry-like" in the
  description) or missed (0). The average is the cup's match score. One of your notes backs only one of theirs, and
  flavors you say are absent ("not smoky") don't count. Scores and note-by-note results go to Claude for the next recipe.
- Notes are always one flavor each: "Strawberry, Pecan, Toffee" is split wherever notes come in.
- All new Anthropic requests use Claude Opus 5.6 with medium reasoning effort. Existing cached
  guides, plans, research and summaries retain their normal refresh rules.
- Coffee guide (Claude): on each coffee, "About this coffee" (origin, process, variety, altitude, what
  to look for) and "How to brew it" (AeroPress recipe with the reasoning behind each setting from roast, process, density and freshness — no how-to steps — plus fixes for sour/bitter cups). Written
  once when the coffee is first opened (needs an Anthropic API key in Settings), saved on the coffee,
  regenerable; flags when the bag's details change. Grind sizes are given as settings on the grinder set in Settings (default Fellow Ode Gen 1). New cups start from the guide's recipe until the
  first cup is logged. Costs depend on tokens and web searches.
- Settings → AeroPress library contains 10 recipe references and 8 brewing principles. Guides and
  next-cup plans draw on these references, the current bag's cups and up to three successful
  brews of other coffees with matching roast and process. The latter contribute measurements only.
  The Guide and “Why this recipe?” show links to references selected for that recommendation.
- With an Anthropic key, saving a new bag starts web research by default. Settings → Research new bags
  online switches it off. Two independent requests allow up to four paid searches using only the coffee
  name, roaster, origin, region, producer, variety, roast and process. Look for the roaster's own
  guidance with two searches and one product page fetch. Preserve separately cited brewing details
  from that page. Reserve two searches for r/JamesHoffmann, r/AeroPress and specialist discussions.
  Label roaster matches as exact or similar, and mark community reports as anecdotal.
  Use only cited results with a matching HTTPS search result. Research is cached per bag and reused
  until identifying details change. Search failures fall back to the local references and can be
  retried at the next generation after 15 minutes. Previously saved guides remain until refreshed.
  Run `bash Tests/BrewResearch/run.sh` for offline tests.
- After a 4- or 5-star cup, Next brew offers a one-setting comparison alongside the recommendation.
  Try this change adjusts the draft by 15–30 seconds or 1–2 °C. Switch back before saving at any
  time. Older saved plans offer a local variation without regenerating the recipe.
- The Fellow Ode picker and both Claude recipe schemas share 31 dial positions. For example,
  2.2 means two clicks past 2. The app checks new and cached recommendations before use,
  refreshes invalid recipes on demand and preserves past logs. Other grinder models retain free text.
  [Fellow's AeroPress recipe](https://fellowproducts.com/pages/how-to-aeropress) supplies a
  burr-specific starting point for its 20 g dose. Run `bash Tests/OdeDial/run.sh` for offline checks.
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
- Insights opens with a personal coffee profile. Favorites are cups rated 4★ or higher or marked
  “Would buy again”. A local summary works without a key. With a key and at least two favorite cups,
  Claude compares aggregate counts for favorites and other rated cups (origins, roasts, processes and
  the drinker's flavor notes). The summary is cached on the device across launches and refreshed on
  opening Insights when those counts change. Unbrewed bags and recipe edits don't trigger a request.
  The illustrated title is chosen locally from the most frequent flavor family in favorites. Each cup
  counts once per family. A family needs two cups, and an established title changes only when another
  family leads by at least two cups or the original family stops qualifying.
- Insights shows coffee and cup totals and the average across rated cups, followed by three detail links and an inline gallery.
  Palate progress shows exact, close, same-family and missed roaster notes, a five-cup rolling trend,
  daily scores, strong families and missed notes. Flavor families and Origins you enjoy each show
  the first entry in rating order on a Pocket poster, even when viewing frequency. Ties favor more
  rated cups, then more total cups, then alphabetical order. The flavor poster uses the family's
  color and print, with a citrus slice for Citrus. The origin poster uses lavender and contour rings.
  Both the score and frequency views are computed locally. Top coffees shows
  the three coffees with the highest average ratings, newest bag first on ties. Each print opens
  the corresponding coffee directly. Origins you enjoy highlights the highest rated and most brewed origins
  on the overview. The detail opens on Highest rated and can switch to Most brewed. Origins are
  grouped as entered, including blends. Opening Origins with rated data and a key requests a separate
  one-sentence Claude summary about brew frequency or ties using only origin labels, counts of
  total and rated cups, and average ratings.
  It uses the same on-device caching and local fallback as the profile.
  Both rankings use only rated cups for averages and all
  logged cups for frequency. Each family counts at most once per cup.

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
