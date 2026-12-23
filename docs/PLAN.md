# Rider plan

Goal, direction and lasting decisions. What is being worked on is on GitHub ([current state](README.md#current-state)). The former roadmap with its waves and milestones is in the [Git history](https://github.com/bongohorse/rider/blob/3cef0575e18b56d899a35ffa71bf6b8912119fda/docs/PLAN.md).

**Contents:** [Goal](#goal) · [Direction](#direction) · [Decisions](#decisions) · [Later](#later)

## Goal

Rider is a 2D buggy game inspired by Trials and early TrackMania, built with Defold and its Box2D. You open it and drive: jumps, gaps, balance and short retries. The second half of the game is the level editor, with which Claudio builds courses himself. Design intent is in [GAME_DESIGN.md](GAME_DESIGN.md).

## Direction

Proposed by Claude and approved by Claudio on 2026-12-23 with changes (quotes in [#743](https://github.com/bongohorse/rider/issues/743)). It is a working order that he can change at any time:

1. **It is a game first.** A plain address opens a course with a good buggy; developer tools stay out of the way. This replaces the always visible debug HUD of 2026-11-07 and the stop after every milestone.
2. **Driving feel** until Claudio likes it. He judges by driving.
3. **Look:** painted worlds, effects and one style for every screen.
4. **Editor:** everything needed to build good courses without asking an agent, starting with the objects he approved on 2026-11-08 ([#689](https://github.com/bongohorse/rider/issues/689) and following).
5. **Small and simple:** remove what is not used, keep rules short.

An open issue is something that will be built. Moving it to later solves nothing, so there is no such pile; how to close is in the [issue guide](ISSUES.md#life-of-an-issue).

## Decisions

- **D1** The Driving Gym keeps its measuring stations for physics work. It is not the start of the game.
- **D2** Crashing on the head ends a run on courses; the rule can be switched.
- **D3** GitHub issues and pull requests hold the work ([issue guide](ISSUES.md)).
- **D4** The browser (HTML5) is the main test platform; Claudio does the drive tests.
- **D5** `main` deploys to `bongohorse.github.io/rider` on every merge that affects the game or its tooling. This authorisation is permanent.
- **D6** Android first, iOS after the Play Store launch. No platform-specific gameplay logic.
- **D7** Defold with its integrated Box2D, pinned in the [toolchain lock](TOOLCHAIN_LOCK.md). No custom physics extension, no manual world stepping.
- **D8** Terrain is chain shapes from polyline data, obstacles are hulls. Do not build drivable terrain from abutting hulls.
- **D9** Retry resets the running world without reloading the collection.
- **D10** Feel before infrastructure: tests, documents and tooling grow only with what the game needs.
- **D11** Game text and agent documents are English.
- **D12** Reference phone: Xiaomi Mi 10T Pro ([platform matrix](PLATFORM_MATRIX.md)).
- **D13** Frame target 60 FPS (16.67 ms).

## Later

Not work yet, only the order Claudio gave: ghost of the best run and onboarding once the game stands ("erst muss unser grundgerüst stehen", 2026-11-07); a check on real and weaker Android phones before a store release; Play Store; then iOS.

Older documents call the first challenge and first app build Phase B, the performance check Phase E and iOS Phase G. Before any app build is handed out, the Automation Bridge and the debug resources are proven absent from it ([automation contract](contracts/automation.md)).
