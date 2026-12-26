# Coffee Log

Personal iOS app for logging coffees and learning tasting notes. Product spec: `docs/SPEC.md`.

## Stack

- SwiftUI + SwiftData, iOS 26+, iPhone only. No third-party dependencies.
- Swift 5 language mode with Approachable Concurrency and MainActor default isolation
  (the Xcode 26+ new-project defaults).
- `CoffeeLog.xcodeproj` uses file-system synchronized groups: any file added under
  `CoffeeLog/` is compiled automatically. Do not hand-edit `project.pbxproj` to add files.

## Layout

- `CoffeeLog/Models` — SwiftData `@Model` types and enums. Every stored property has a
  default and relationships are optional, to keep iCloud/CloudKit sync possible later.
  Enums are stored as raw strings with computed accessors.
- `CoffeeLog/Views` — screens. Edit forms copy model values into `@State` and write back on Save.
- `CoffeeLog/Components` — small reusable views (chips, flow layout, rating, note picker, camera).
- `CoffeeLog/Services` — bag-label scanning. `LabelScanner` runs Vision text recognition, then
  Apple's on-device Foundation Models with a `@Generable` struct; on any model error it falls back
  to `BasicLabelParser` (rules: "Key: value" lines, country list, note lines, dates, largest text = name).
  The iOS Simulator reports the model as available but has no model assets, so the Foundation Models
  path only works on a real device with Apple Intelligence on; the simulator exercises the fallback.
- `CoffeeLog/Services/SpeechRecorder` — live speech-to-text (Speech + AVAudioEngine). Prefers
  `ModernTranscription` (iOS 26 SpeechAnalyzer + SpeechTranscriber, downloads its model on first use,
  mic audio converted to the analyzer's format); falls back to SFSpeechRecognizer, which ends itself
  after pauses, so the recorder commits the text so far and starts a new segment (one engine,
  requests swapped via `RecognitionRequestBox`). Both get `TastingNoteParser.speechVocabulary` as
  contextual strings. Keeps the screen awake while recording. Audio tap and
  recognition callbacks run off the main thread, so they're set up in `nonisolated static` helpers;
  keep it that way under MainActor default isolation. Microphone input deadlocks CoreAudio in this
  Mac's iOS Simulator ("RPC timeout"), so test voice on a real device; the typed path tests parsing.
- `TastingNoteParser` turns a description into notes: Foundation Models first, keyword/synonym
  matching with negation handling ("not smoky") as fallback.
- `CoffeeLog/Services/NoteMatcher` — graded matching of roaster notes (exact / close / approximate, with a score);
  near neighbors come from `FlavorCategory.groups`. Results feed the next-cup plan through `Tasting.recipeDescription`;
  `TasteInsights` — aggregates for the Insights tab (top coffees, families, favorite notes, origins).
- `CoffeeLog/Services/AppNavigation` — selected tab, Home stack, temporary bag selection and confirmation after logging a cup
  (`FirstCupCelebration` / `CupLoggedSnackbar`). In the environment from `ContentView`.
- `CoffeeLog/Preview Content` — in-memory sample data for `#Preview`s. In Debug builds, launching with
  `-seedSampleData` (e.g. `xcrun simctl launch <udid> com.akshaymenon.CoffeeLog -seedSampleData`)
  adds the samples to the real store, useful for checking Insights in the Simulator.

## Build & run

```bash
xcodebuild -project CoffeeLog.xcodeproj -scheme CoffeeLog -destination 'generic/platform=iOS Simulator' build
```

In the Claude desktop app, prefer the iOS Simulator build/launch tools so the app shows in the live panel.

## Future direction: wine

The app may expand from coffee to wine (see "Future direction" in `docs/SPEC.md`). Don't build
for it yet, but when adding features:
- Keep the learning layer (note picking, roaster/producer comparison, insights) independent of
  coffee-specific fields, so it can work across drinks.
- Don't hard-code `FlavorWheel` into new logic; treat it as one vocabulary that a wine aroma wheel
  could sit beside.
- Keep the AeroPress recipe separate from the tasting itself, since wine has different preparation fields.
- Prefer neutral wording in new shared code ("producer's notes", "item") where it costs nothing.

## Conventions

- Keep it lightweight: no accounts. The only network access is the Claude API for coffee guides and the tasting coach
  (`ClaudeClient` → `POST https://api.anthropic.com/v1/messages`, raw HTTPS since there's no Swift SDK;
  model `claude-sonnet-5-5`, effort `medium`, structured JSON output, `fallbacks: "default"` with the
  `server-side-fallback-2026-07-01` beta). Everything else stays on-device.
- The Anthropic API key is entered in Settings and stored in the Keychain (`APIKeyStore`). Never put a
  key in source, previews or sample data.
- Tasting coach (`TastingCoachSession` / `TastingCoachView`): multi-turn Claude chat while logging a cup, one
  question per turn as structured JSON (message, up to 5 tap options, wheel path, notes so far, done, summary), effort `low`
  for speed. Questions follow `CoffeeTastersWheel` (the SCA wheel); notes are saved under `FlavorWheel` names, the app's own list.
  It coaches blind: never send it the roaster's notes (`detailsDescription(includingRoasterNotes: false)`).
  The wheel and vocabulary are passed in (`CoachContext`), so it isn't tied to `FlavorWheel`. Transcript saved on the cup.
- Coffee guides (`CoffeeGuide`, written by `CoffeeGuideGenerator`) are generated once per coffee when it's
  first opened with a key set, stored as JSON on the coffee, and regenerated only on request.
- Next-cup plan (`BrewPlan`, written by `BrewPlanGenerator`): when logging a cup of a coffee that already has cups,
  Claude plans the recipe from the bag and earlier cups (effort `low`) and the form's measurements are filled from it.
  Saved on the coffee with the cup history it was made from (`brewPlanBasis`), so it's redone only after cups change
  or on request ("Regenerate from past cups", which also tells Claude the plan being replaced).
  With no cups yet the form uses the guide's recipe and reasoning.
- Prefer system components (Form, List, LabeledContent, ContentUnavailableView).
- Add a `#Preview` using `SampleData.container` for each new screen.
