# Coffee Log — UX & Polish Plan

A focused plan to make Coffee Log feel more intuitive, tactile, and joyful—and less like a stock settings form wrapped around an AI chatbot.

---

## 1. Split "Log a cup" into a two-phase ritual: **Brew → Taste**
**Status:** Done

- **Two-phase cup flow (`TastingEditView`):** Separate the brewing moment from the tasting moment with a clean `Brew` / `Taste` phase switcher at the top (so you can brew first and transition to tasting once the cup cools, or jump straight to Taste when logging retroactively).
- **Compact Recipe Card:** Replace stacked `Stepper` rows as the primary brew view with a scannable recipe card (Dose, Water, Ratio, Temp, Grind, Time, Inverted) + an inline expandable *"Adjust recipe"* panel. *(Skipped built-in brew timer in favor of using a scale timer.)*
- **Read-only Cup Journal Card (`TastingDetailView`):** Tapping a logged cup in `TastingHistoryView` or `CoffeeDetailView` opens a clean, read-only Tasting Detail view (recipe summary, flavor chips, roaster comparison, sensory profile, comments, and the saved `coachTranscript` if one exists) with an *Edit* button in the toolbar.

---

## 2. Strip out the "AI Slop" framing — make Claude invisible, contextual, and punchy
**Status:** Done

- **Remove `sparkles` spam and AI disclaimers (`CoffeeGuideSections`):** Remove the dedicated *"Coffee guide · Written by Claude · Regenerate"* banner section and the generic *"It can get small details wrong"* disclaimer. Put a quiet refresh icon in the *"About this coffee"* section header and an outdated badge only when bag details actually changed.
- **Make "Today's recipe" a concise callout, not a wall of prose (`TastingEditView`):** Show a single compact adjustment callout directly attached to the recipe card (e.g. summary + *"Why this recipe?"* sheet for full technique & per-setting reasoning), instead of pushing the recipe off-screen behind paragraphs of text.
- **Redesign `TastingCoachView` as focused tasting cards, not a chat thread:** Present one calm, centered tasting prompt at a time with large tactile option pills, a live mic/text answer bar, subtle step progress, and a toolbar button to peek at the conversation log if needed. Remove `"Claude"` and `sparkles` branding from buttons and prompts in `VoiceNotesInput` and `TastingCoachView` (e.g., *"Guided tasting"* instead of *"Not sure? Let Claude guide you"*).

---

## 3. Give the app a tactile, warm visual identity
**Status:** Done

- **Hero header on `CoffeeDetailView`:** Bag photo hero card with coffee name, roaster, origin/process tags, and days off-roast; compact 2-column metadata grid; floating bottom *"Brew a cup"* bar.
- **Optional sensory scores & haptic rating:** Make acidity/sweetness/body/bitterness unset by default (instead of silently saving `3`), replace cramped 190pt segmented pickers with tappable 5-dot/pill bars with `sensoryFeedback`, and add a compact visual profile on the Cup Card.
- **Warm typography & surfaces:** Pair serif headings (`.design(.serif)`) with monospaced brew metrics (`15g · 230g · 93°C · 2:00`) and soft warm card surfaces.

---

## 4. Effortless daily "Now Drinking" loop & spoiler-free blind tasting
**Status:** Done

- **Active Rotation vs. Archive:** Add an `isFinished` flag on `Coffee` (default `false`, CloudKit-safe). Pin currently drinking bag(s) at the top of `Coffees` as rich cards with one-tap *"Brew"* and freshness indicators; move finished bags to an Archive section.
- **Spoiler-free Roaster Notes:** Blur/hide `Roaster's notes` on `CoffeeDetailView` behind a tap-to-peek spoiler pill until at least one cup is logged (or with a toggle), keeping blind tasting honest.

---

## 5. Turn the Flavor Wheel & Roaster Reveal into the joyful centerpiece
**Status:** Done

- **Two-step tactile Flavor Picker + Search:** Show flavor families first as colorful cards/pills with search at the top; tap a family to pick specific notes (matches `SPEC.md` v2 and scales cleanly to wine later).
- **Rewarding Roaster Reveal:** Animate roaster chips revealing with haptics on exact (`✓`) and close (`≈`) matches, plus an encouraging plain-English summary.
- **Palate Progress in `InsightsView`:** Track roaster-match rate over time and highlight *"Families you spot reliably"* vs. *"Notes you tend to miss"*.
