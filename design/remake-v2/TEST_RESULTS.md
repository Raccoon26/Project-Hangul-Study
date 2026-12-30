# DESIGN-02 test evidence

Date: 2026-12-24 JST. Local static preview, browser reviewer mode.

- Browser navigation: all 58 entries of the seven grouped screen/state lists opened,
  with an app header rendered on each, zero navigation errors.
- JavaScript parsing: `node --check dist/app.js` and `node --check dist/extended.js` passed.
- Source reference integrity: Git blob SHA-1 `79ee3e8bb4e4929d1ca28ab1fe199302bc346e54`.
- The browser is a design preview, not iOS. No real playback/store/notification/data sync
  tests, native simulator/physical device testing, performance benchmark or production CI
  are claimed. Native implementation requires the gates in CODEX_HANDOFF.md.
- Vocabulary interactive 10-item test: rating disabled before reveal; 8 remembered,
  2 deferred (발생하다, 경험); round 2 contained exactly the same two items, no others;
  both remembered → completion, 0 deferred.
- Grammar: deliberately wrong choice → feedback → self-rating; remembered control disabled.
- Listening: 0 answer-choice controls before simulated playback; 3 afterwards.
- SRS: remembered/difficulty ratings disabled before reveal; enabled after reveal;
  rating advances to the second item.
