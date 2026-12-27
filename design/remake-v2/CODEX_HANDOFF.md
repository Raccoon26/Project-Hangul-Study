# GPT-6.2 Sol HIGH — native UI implementation handoff

Do not rewrite the app or data pipeline as a shortcut. The approved reference and
interactive prototype are the visual source of truth, not the mock learning algorithms.

1. Read root AGENTS.md, latest main, existing DATA-stage notes and this entire folder.
   Inspect open data PRs; do not modify their branches. Establish a clean baseline
   and run the repository's required unit, data validation and native UI checks.
2. Audit the 58 entries in SCREEN_MAP.json against current SwiftUI, model and navigation
   files. Map screen states to native views, add missing states and routes incrementally,
   maintain accessibility identifiers and existing Japanese localization keys.
3. Adopt design tokens, reusable headers, lists, bottom controls and navigation first.
   Implement home/curriculum and vocabulary/repeat, then grammar/production/lessons,
   listening/review, search/records and settings/error states. Each slice must be testable.
4. Preserve progress, stable IDs, dataset revisions, existing content, lesson/session
   boundaries, SRS policy, purchase identifiers and privacy. Use existing data adapters
   and playback, not JavaScript fixture data. For a 50-word chapter use bounded sessions
   if the production engine has a smaller limit. Do not bump limits or schemas unreviewed.
5. Build real state-driven screens, not static images of designs. Make adaptive layouts
   for iPhone SE through large iPhone, light/dark, dynamic type, VoiceOver, reduced motion,
   keyboard/safe area and interrupted playback. Copy exact hierarchy/colors, not browser
   device frame, annotation rails, demo labels or illustrative stats.
6. Acceptance: reveal-before-rating, only unknown IDs in subsequent rounds, stop at zero,
   exact resume after termination, defer incorrect grammar items, no listening answer
   leak before actual successful playback, independent practice and SRS, correct due and
   record units, empty/error/retry, no accidental purchase/notification, all original
   tests and offline/data gates pass. Include screenshot comparison for every screen/state,
   test evidence and clear limitations. Do not claim iOS checks without a real simulator.
7. Work on its own codex/<stage>-<purpose> branch from current main with scoped commits.
   Open PR, wait for required CI and branch protection; do not bypass checks or merge
   before the user approves the design and native implementation scope. No force push.
