# Rider agent rules

These rules apply to every AI agent in this repository. `CLAUDE.md` and `GEMINI.md` only import this file. Rider is Claudio's hobby project: it should be fun to play and simple to work on. Prefer the smallest change that makes the game better, and do not add process.

## Project state

- What is open, in progress or waiting for a drive test is on GitHub only: issues, their labels and pull requests ([links](docs/README.md#current-state)). Never write current state into repository files.
- `bongohorse/rider` is the only source. Do not take code or assets from earlier Rider prototypes or other projects.

## Work

1. Read the issue and the contract it touches ([index by task](docs/README.md#by-task)). Goal, decisions and direction are in [PLAN.md](docs/PLAN.md). Long documents start with a **Contents** line: jump, do not read everything, and keep that line in sync.
2. Work on what Claudio asked for or what an issue with `status: ready` describes. Claudio decides scope, priorities, feel and art.
3. One branch and [worktree](docs/TOOLING.md#worktrees) per change; set the issue to `status: in progress`. An issue already `in progress` is taken. Leave branches, worktrees and uncommitted changes of other agents and of Claudio alone.
4. A pull request holds one coherent change and may close several issues. Its text says what changed, how it was checked and what was not checked.
5. Test while you work: one focused check per feature is enough. Before the first push run `python tools/local.py check` and the browser cases of the changed area ([commands](docs/TOOLING.md#commands), [affected suites](docs/TOOLING.md#affected-suites)).
6. Someone other than the writer reads the final change read-only. Note the findings and what became of them on the pull request; real bugs are fixed before merge.
7. Merge when `required` is green on the current head and the review is noted. Merge one at a time: if a pull request that touches the same files was merged after your last green run, update the branch and wait for green again. After the merge `main` must turn green and deploy; if not, fix or revert first.
8. If Claudio has to try something, leave the issue open with `status: needs drive test` and short steps; the pull request then says `Refs #n`, not `Closes #n`. Go on with other work meanwhile.

Fix ordinary failures yourself. Ask Claudio only for decisions that are his. Report to him in short, plain German, with pictures for anything visible.

## Never

- Invent builds, tests, pictures or device results ([evidence policy](docs/contracts/evidence.md)). Synthetic input proves nothing about real phones.
- Accept feel, art or a phone test on Claudio's behalf.
- Weaken a test or assertion to get green, bypass CI, or change branch protection, secrets or credentials.
- Put secrets into logs or pull requests, run unreviewed install scripts, or widen CI permissions.
- Expose debug services or scan ports; the Automation Bridge is debug-only.
- Break saved levels, progress or records. A format change needs a new version and a migration. A changed course raises its `race_revision`; starting new best times is then correct.

## Technical boundaries

- Keep the pinned toolchain ([lock](docs/TOOLCHAIN_LOCK.md)). Renovate proposes updates, without automerge.
- Physics: Defold owns bodies and worlds, one owner of the fixed 60 Hz tick, no custom physics extension, second loop or manual stepping. Convert units once at the boundary. Read the [physics contract](docs/contracts/physics.md) and [engine pitfalls](docs/contracts/engine-pitfalls.md) before changing physics.
- Check new Defold API use against the [engine references](docs/ENGINE_REFERENCES.md) and name the source in the pull request.
- Game text and documents are English; gameplay commands stay independent of the platform.
- In shared lists (registries, CI matrices) change only your own entries.

## Agent skills

Notes for engineering skills: [issue tracker](docs/agents/issue-tracker.md), [triage labels](docs/agents/triage-labels.md), [domain docs](docs/agents/domain.md).
