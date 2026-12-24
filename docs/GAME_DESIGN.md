# Rider — game design brief v0

**Purpose:** a 2D mobile driving game about mastering a lively buggy on readable obstacle tracks. Precise control, adjustable arcade assists and quick retries matter more than realism. Claudio read v0 and supplied the direction below on 2026-10-15. Feel and fairness are decided through playable tests, not an upfront questionnaire.

**Contents:** [Core loop and duration](#core-loop-and-duration) · [Controls and feel trials](#controls-and-feel-trials) · [Crash, recovery and checkpoints](#crash-recovery-and-checkpoints) · [Tricks](#tricks) · [Start](#start) · [Identity and fun acceptance](#identity-and-fun-acceptance)

## Core loop and duration

Observe → accelerate/brake and adjust attitude → land or fail → retry → improve. The Driving Gym is unrestricted practice with stations, live parameters and presets: **no time limit, countdown, inactivity deadline or fixed session length**. Optional measurement timers never end practice.

Finished levels may vary; **60 seconds to 5 minutes is an exploratory range**, not an agreed target or time limit. Start Phase B with a short, roughly one-minute prototype and tune its length through playtests. Its elapsed-time/best-time display measures a run; any future timed challenge needs its own explicit design. No fixed overall play-session duration is prescribed.

## Controls and feel trials

Keyboard first; mobile has four simultaneous actions: throttle, brake/reverse, lean left/right. Brake wins over simultaneous throttle; reverse engages near standstill. All sources use the same tick commands. Touch offers mirrored four-zone layouts; no placement winner has been chosen yet.

**Tilt lean (A14)** passed Claudio's phone test and stays opt-in, default off; whether it remains in the finished game is decided later. Keep touch available; permission denial or unsupported sensors must have a visible fallback and cannot count as a successful tilt test.

Presets (A baseline, B/C, candidates D/E/F) and adjustable assists exist for comparison by driving. No winning preset, assist strength or final crash-fairness verdict is required before implementation. Centralize driving/camera values with explicit units. Camera look-ahead/zoom should make obstacles and landings readable, including reverse and 20:9 layouts. No realistic tire model or ragdoll is needed for the gym.

## Crash, recovery and checkpoints

A chassis-attached head sensor provides the first crash candidate. Gym crash-reset defaults **off** (display only); a switch enables reset. Challenges initially enable it. Claudio tests whether head contact alone is fair; do not treat that rule or every rotation as a proven final failure condition.

**Recovery (implemented, still a playtest default):** R and the on-screen touch Retry restart at the current station's safe start. Author generous per-track safety bounds: leaving the visible camera is not out-of-bounds. Falling below/leaving those bounds resets through the same safe in-world path, even with head-crash reset off, and displays the reason. Do not auto-reset slow, stationary or stuck-looking experiments. Offer manual Retry instead; tune bounds from actual failures.

Retry restores canonical vehicle/world/input/camera/attempt state without collection reload (verified in A3); proxy reload is for track changes. Start the first challenge **without checkpoints**; if full restarts obstruct learning later sections, trial an authored checkpoint and compare feedback. A later checkpoint restores a defined safe section start and obstacle/input state, rather than an arbitrary physics snapshot. These are testable defaults, not claimed playtest results.

## Tricks

Tricks bring a bonus ([#667](https://github.com/bongohorse/rider/issues/667)); what it buys is Claudio's later decision, for now it is shown and counted. `main/game/tricks.lua` recognises them from completed physics steps (thresholds and points are constants at its top), `trick_runtime.lua` feeds it; neither changes physics, input or a recording.

- **Airtime:** 0.8 s without a wheel or the body on the ground, from 1.8 s a big one. **Flip:** a turn in the air of 360° less 40°, because take-off and landing slope differently; it is called at once. **Wheelie:** 1.2 s forwards on the rear wheel with the nose 8° above the ground. **Clean landing:** both wheels down within 0.2 s, no bounce, no body contact.
- A trick counts once both wheels stand for 0.25 s. A crash, a reset or 2 s on the roof lose it; at the finish line whatever is going on counts as it stands.
- The bonus stands in the strip while driving, on the result card and in `window.riderRun.tricks`; `window.riderTricks` holds the details. It works on own levels too.

## Start

An official run begins with 3, 2, 1, GO! ([#668](https://github.com/bongohorse/rider/issues/668)): three beats of half a second, on every start and Retry. `main/game/start.lua` holds the numbers.

- Until GO the buggy stands, whatever is held; the clock starts at GO by itself. A course that has just been opened waits for the first touch of a control before it counts.
- Stepping on the gas from 0.1 s before to 0.2 s after GO is a perfect start: a push of 4 m/s² for half a second and a callout. Gas held from earlier, or a press in the last beat before the window, brings nothing and costs nothing. A pedal or finger still down at Retry works at GO without a new press. Braking ends the push.
- The countdown and the push come from the presses of each physics step alone, so the same presses give the same start. The push is part of the drive command (`command.push`) and acts on chassis and wheels alike.
- Practice, own levels, replays and Gym stations start at once, as before.

## Identity and fun acceptance

Trials contributes attitude/landing mastery; early TrackMania contributes routes that can be understood, solved and improved. Rider combines a springy buggy, physics obstacles and mobile retries, later in one illustrated 2D toy style with parallax. Differentiation is a design intention, not validated market evidence.

The first challenge combines braking, a controlled jump and timing/lean. Held throttle must fail a passage while skilled input succeeds reliably. Claudio judges control, landing consistency, readable/fair failure, challenge, retry, real simultaneous touch and motivation to try again. Technical checks cannot approve fun; iterate feel before adding features. Budgets/interpolation: see [platform matrix](PLATFORM_MATRIX.md); iOS follows the Play Store launch.
