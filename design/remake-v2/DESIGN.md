# Hangul Study v2.0 · DESIGN-02 — 全画面デザイン

**Status: design prototype, awaiting visual approval before native implementation.**
58 reachable preview screen/state entries. Static HTML/CSS/JS, no build or dependencies.
The approved DESIGN-01 reference is retained verbatim at `dist/reference.png`.
This is a design-only deliverable. It must not replace the native app, learning engine,
database, curriculum or source licensing. No native production changes are in this commit.

## Run and review
Open `dist/index.html`, or start `python -m http.server 4173 --directory dist`.
Desktop: use the left review rail to inspect each screen/state and the right reference
panel to compare with DESIGN-01. The rail seeds sample state; it is not app navigation.
On mobile use the app's own tabs and buttons. Reset clears the prototype's browser data.

## Visual direction
- White base, muted navy text, restrained blue controls, light-blue wave on home only.
- Header and navigation from the approved reference, plain stacked rows and hairlines.
- No excessive rounded cards, floating badges, decorative gradients beyond the home wave,
  cherry blossoms, Japanese stereotype imagery, or mascot. Main app chrome straight;
  modest corner radii on action controls. Device frame and reviewer rails are not app UI.
- Tokens: ink #101E2E, secondary #66717C, primary #17678E, dark #175B80,
  accent #087D91, border #E0E6EB, pale #F4F8FB, surface #FFFFFF.
  Use Japanese system sans-serif; Korean text uses system Hangul with appropriate language.
- Desktop frame 410 px is a reviewer device, not a fixed production width. Native use safe
  areas, dynamic type, minimum 44pt hit targets, semantic names, VoiceOver and reduce motion.
  Preserve contrast and adapt to dark appearance without changing hierarchy.
- Japanese labels are primary; Korean learning content is distinguished by typography.
  Replace misleading JLPT N-level sample labels with Korean learning levels (入門、初級、
  初中級、中級、上級) mapped to real curriculum IDs by the existing native engine.

## Information architecture
Five tabs: ホーム / 学習 / 復習 / 検索 / 記録; settings from home gear. Home resume,
today's review, streak, placement and maintenance. Existing app has four tabs; adopt the
five-tab presentation without losing existing routes or data. Curriculum list and
chapter progress lead to the appropriate module, not the same generic vocabulary page.

## Learning and state
1. Vocabulary: Korean prompt without Japanese answer; reveal; self-rate; the next round
   contains only deferred stable IDs. Shuffle is optional; no duplicate IDs; completion
   only at zero deferred IDs. Chapter may display 50 words, but existing capped session engine
   must not silently expand; split into bounded sessions until all chapter IDs learned.
   Resume exact stable IDs, round, cursor, judgments, answer reveal, order and revision.
2. Grammar: recall → meaning/form/rule → examples → question → feedback → self-evaluation.
   Incorrect objective answer cannot be marked memorized. Deferred-only next round.
   Objective correctness and self rating remain distinct records.
3. Hangul and pronunciation: symbol, composition/reading, sample, objective check, feedback,
   and writing entry; support writing as practice, never claim scored handwriting recognition.
4. Production: prompt, Korean native keyboard answer, explanation, result. Use existing
   normalization and accepted-answer logic; no new language grading rules based on fixture.
5. Listening: no transcript or answer before playback; play/slow/stop, choose or input,
   feedback with answer and explanation. Prototype playback is explicitly simulated,
   and real audio failure, unavailable state and retry are part of production design.
6. Long-term review: independent due queue; reveal then 3-level rating (覚えていない /
   あいまい / 覚えている). Keep native schedule and reviewing policies. Grammar and listening
   review are independent from vocabulary SRS and chapter rounds. Favorites, weak items and
   maintenance are practice-only unless existing engine explicitly records a scheduled review.
7. Search: vocabulary, grammar, and examples; details, empty results, favorite toggle.
8. Records: aggregate and per-module tabs with correct units; no fixture streak/counts in app.
9. Settings: appearance, size, notifications, remove ads, purchase and restoration,
   privacy/data. Use platform APIs and existing store IDs; mock actions never charge or send.
10. Missing/retired curriculum and load/audio failure: explicable non-destructive state,
    return/retry; no silent deletion of history or invalid progress.

## Explicit prototype limitations
Only sample material, local browser storage (single active vocabulary session and one
other practice resume slot), mock statistics, 50 vocabulary items, 3 grammar items,
illustrative short quizzes, preview-only notifications/purchase/audio. Review rail may
replace fixture state. Production must preserve all persisted concurrent snapshots by
stable ID, retain content/datastore version compatibility and existing session bounds,
and distinguish every review context. No TTS, recording, in-app purchase or database
migration, actual curriculum generation, native accessibility or device verification.
See SCREEN_MAP.json and CODEX_HANDOFF.md for implementation traceability.
