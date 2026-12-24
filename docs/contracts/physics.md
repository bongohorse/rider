# Physics contract

Binding rules for all physics and gameplay-simulation work on pinned Defold 1.14.0 / integrated Box2D 3.1.0. [G1 baseline](g1-baseline.md) holds the measured API/unit matrix; [engine pitfalls](engine-pitfalls.md) the recurring traps; [engine references](../ENGINE_REFERENCES.md) the official sources.

**Contents:** [API and platform](#api-and-platform) · [Units](#units) · [Lifecycle and tick owner](#lifecycle-and-tick-owner) · [Course objects](#course-objects) · [Ownership and reset](#ownership-and-reset) · [Collisions and sensors](#collisions-and-sensors) · [Scenario and result data](#scenario-and-result-data) · [Pause, slow motion and live tuning](#pause-slow-motion-and-live-tuning) · [Command playback and ghosts](#command-playback-and-ghosts)

## API and platform

- Defold game objects own bodies and worlds; no custom physics extension, second Box2D, manual world step or backend substitution. A missing required API blocks the affected issue and needs evidence and a decision.
- Extend the [G1 baseline](g1-baseline.md) API table only when a gym issue actually uses another operation: API/signature, source version, backend, native/HTML5/Android evidence, semantics, test ID, result and limitation.
- Terrain is chain shapes from polyline data; obstacles are hull collision objects (D8, confirmed by A18: abutting hulls cause seam bumps). Verify filtering, contact/sensor behavior and high-speed CCD when a feature relies on them.

## Units

- Record units of position, velocity, acceleration, force, impulse, torque, angle and angular velocity for every used API, and whether `physics.scale` applies. Convert exactly once at a named adapter boundary.
- Gym scale: `physics.scale = 0.01`, so 100 engine units are one metre. Internal angles are radians; UI may show degrees. Label displayed speed units. Camera, GUI, terrain data, debug drawing and contact points also state their units.
- Binding conversions verified at 1.14.0 (source observations; new adapters still need a runtime test):

| API group | Conversion |
| --- | --- |
| Body position, linear velocity, anchors, wheel limits, shape/chain vertices | Scaled by the binding (engine units in Lua) |
| Body torque / angular impulse | Not scaled (raw N m) |
| Wheel joint max motor torque | Scaled by the binding; differs from body torque |
| Motor speed, angular velocity | rad/s, no scaling |

- Air pitch damping (#211): torque −k·ω on the chassis with ω from `b2d.body.get_angular_velocity` (rad/s) and `b2d.body.apply_torque` (raw N m), so k is N m s with no scale factor; the single conversion point is `feel.body_torque`. Applied in `vehicle.apply` inside the owner's `fixed_update` (no extra loop): only with no wheel and no chassis contact, lean exactly 0, k > 0, an awake chassis with |ω| > 0.01 rad/s (the binding's `apply_torque` wakes the body: [`script_box2d_body_v3.cpp` L450-456](https://github.com/defold/defold/blob/a81dbb0478e8b73931dc2d671563204f6ac0ef82/engine/gamesys/src/gamesys/scripts/box2d/v3/script_box2d_body_v3.cpp#L450-L456)), and never on the reset tick (reset drops cached contacts). Pause runs no fixed step, so nothing is applied while paused.
| Joint translation getter | Prismatic only; measure wheel/chassis positions instead |

- Validate gravity/fall distance and joint distance with a deliberate scale change to catch double conversion. Define tolerances before running.

## Lifecycle and tick owner

- Baseline: 60 Hz fixed timestep (`physics.use_fixed_timestep = true`, `engine.fixed_update_frequency = 60`) and four solver substeps. Substeps are not gameplay ticks; `physics.max_fixed_timesteps` is 3D-only.
- One tick owner: capture input, apply one normalized command per physics tick, let Defold simulate, read state at the verified callback point. No second loop; never assume ordering between script instances.
- Measure render frequency, fixed callbacks and physical progress separately. A 30 FPS render fallback does not change 60 Hz physics. Changing the physics basis needs a documented comparison and approval.
- The player frame-rate cap (#417: 30/60/90/120/144/Unlimited) is one `sys.set_update_frequency` request owned by the loader; it changes `update()`/render cadence only, never `fixed_update` (test `fps417`).
- Never create/destroy bodies or joints in contact callbacks; queue mutations into a proven safe window.
- On stalls/background: no unlimited catch-up, clear held input after inactivity, resume without forced extra steps. Visual interpolation stays unchanged unless measured pacing problems require it ([platform matrix](../PLATFORM_MATRIX.md)).

## Course objects

- `main/game/gadgets.lua` owns the bodies and joints of balls, boxes, barrels, boulders, pads, seesaws, bridges, hanging weights and chains. It runs inside the controller's one fixed tick, like crates, plates and gates. Their bodies get their shapes only after the first physics step ([pitfall 12](engine-pitfalls.md#entries)).
- Zones and pads (turbo, motor zone, spring, conveyor) are decided once per tick in the pure `gadget_logic.lua`. The result is one velocity change that applies to the chassis and both wheels alike (or to one loose body), so a zone never works against the suspension. A zone acts only below its set speed; it never brakes.
- A running conveyor is a kinematic body: each tick it starts at its place with the belt's speed, so it stays where it is and Box2D's friction carries boxes and crates, uphill as far as they grip. What rolls (the buggy, balls, barrels, boulders) would only spin on it, so the belt pushes it as a zone. At speed 0 it is ordinary ground.
- A motor zone removes the drive (`command.motor_off`); brakes and lean stay.
- A perfect start adds the same velocity change to chassis and wheels (`command.push`, m/s² along the buggy, [game design](../GAME_DESIGN.md#start)).
- Box2D turns no body faster than 0.25π per step, 47 rad/s: a wheel of the buggy cannot roll faster than 13 m/s, and above that its tyre drags with full friction. So above the motor's own speed or in the air the wheels glide with friction `vehicle.GLIDE`; the brake brings the grip back at once. The player's buggy always does that (`free_roll`, [vehicle](vehicle.md)), the presets A–F only while a turbo's speed lasts (`command.boost`).
- What breaks under a hit gives way: whatever flew into it gets back 80 % of the speed it lost in that step (`gadget_break.KEEP`), so the buggy bursts through a glass wall.
- The rider's head sensor ends a run on every solid body except rubber (`vehicle.soft`). Other sensors, such as the area a gate watches, do not count.
- A rope bridge is a row of planks joined end to end and to both edges; `gadget_spans.lua` lays them out as they hang at rest. A hanging weight is one body on a joint; its chain is a picture and has no contact.
- A chain between two things (#695) is one distance joint with a limit from 0 to the length of the rope and a spring of 0 Hz: slack it does nothing, taut it pulls, it never pushes. Its links are a picture that hangs between the two ends and lies on the road; nothing collides with them. An end that holds nothing is bolted to the world. When what it holds breaks, the chain lets go of it in the same step and hangs from its other end. Retry unties every chain before the crates move and ties it again with the bodies it had at the start.
- What breaks is decided once per tick in the pure `gadget_break.lua` from the contacts of the last step: *hit* means an approach of at least 4 m/s with at least 12 N s, *weight* means more than 150 N of contact for the set time (for a loose box 150 N plus 1.5 times its own weight, because the contact it stands on counts too). First everything is decided, then it breaks, so the order in the list does not matter. A broken part leaves the world between two steps, together with its joints. Its pieces are pictures only, so nothing new collides.
- Contact data has two units: Defold gives `normal_velocity` in its own length unit (times `physics.scale` is m/s) and impulses in N s. Pinned Box2D 3.1 counts `total_normal_impulse` twice, so the code halves it (measured on boxes at rest, 79 N and 283 N).
- Retry takes every course object out of the world before the first one comes back, always in the same order, after the buggy, crates and gates. Otherwise the engine's own order would depend on what had broken before. Lua cannot reset everything: Box2D hands out contact and tree ids again in the order the last run gave them back (`id_pool.c`) and links contacts that begin in one step by id (`world.c`). So how well a replay of the same commands repeats a run depends on the course and on all runs before it in the same world. Measured over a bridge and through breaking boxes, 27 moments of Retry from early to late: 0 m in all 11 replays up to 99 ticks, 1.4 or 2.9 cm in 2 of 10 from 100 to 115 ticks and in all 6 later ones. In mixed order (15 more) 8 were 1.4 cm off, also after a short run once a long one had come before. 24 more in mixed order: 0 m in all 6 right after a recording and all 5 after about 60 ticks, 1.4 and 2.9 cm in 2 of 13 after 20 to 26 ticks; in 31 runs of the test itself, counted from its logs, 2 were off after 20 ticks (1.4 and 2.6 cm), none right after the recording, 6 of 31 after 100 ticks. No moment is safe. `gadget_breaks.cjs` therefore asks every one of its four replays for the tolerance of `replay.lua` (0.05 m) and at least two of them for less than 1 mm. Where the buggy also pushes a loose box along, small differences grow: from 0 m to several metres, and `replay.lua` reports DIVERGED. No check promises more for such a course, and nothing may rely on it: a ghost of a run has to store where the buggy was, not what was pressed. Two changes to Retry were tried and make the difference rarer, not zero: taking the buggy and the crates out of the world together with the objects (today they come back while the objects are still in it) and bodies that never sleep. With both, 13 of 45 replays were still 1.4 cm off. Each body comes back with a fresh sleep timer; what broke is mended, the joints are built anew and every zone state is forgotten.

## Ownership and reset

- `b2d.get_body` returns a borrowed handle; deleting its component/object invalidates it. Keep vehicle and terrain in the same proxy world; separate top-level worlds do not interact.
- Record owner/create/destroy/reset/validity for objects, bodies, shapes, chains, joints, listeners, timers, touch IDs, GUI, camera, Lua modules and test state as each is introduced. Never double-destroy or dereference invalid handles; engine cleanup and Lua reference cleanup are separate evidence.
- Defold 1.14.0 uses shared Lua state: session state lives in explicit instances, not globals or module singletons. Unloading a collection does not clear Lua state.
- Retry resets the running world in place (D9); proxy reload only for track switches. Retained bodies may be reused only with valid handles and fully restored canonical state.

Reset sequence:

1. Block input and clear touch assignments.
2. Stop pending actions; drain/cancel deferred mutations safely.
3. Restore/rebuild objects and joints in a safe window.
4. Reset UI, camera, timer, listeners and session state.
5. Invalidate replaced handles; reject stale generations.
6. Restore canonical configuration, poses and velocities; verify READY.
7. Re-enable input; old touches must not apply a new command.

Test explicit joint cleanup and deletion of a body or collection with attached joints. Confirm actual unload/load/init completion events, never fixed sleeps. Serialize reset/switch requests and coalesce duplicates explicitly. Each session has a generation checked by pending timers, callbacks, commands and messages. Async reloads follow RUNNING → STOPPING → UNLOADING → LOADING → INITIALIZING → READY → RUNNING, with ERROR on timeout/failure; ERROR stays paused with diagnostics. Test A → B → A switching and interrupted resets; stale generations must never mutate the world.

## Collisions and sensors

- Document chassis, wheel, terrain, obstacle and sensor groups/masks when a feature introduces them; decorations have no physics. Do not assume default filtering.
- The head sensor is a script-created sensor shape on the chassis (A7): gym default off displays contact, on triggers reset; challenges default on. Its reset lifecycle is covered by the A3/A7 regressions.

## Scenario and result data

- Grow schemas only as the gym needs. Versioned records include scenario/schema version, platform/build SHA/engine, canonical configuration and hash, commands indexed by physics tick, checkpoints/tolerances, result and artifacts.
- Reject NaN/Inf, missing fields, unsupported versions, out-of-range values and corrupt saves visibly. Cross-platform comparisons are tolerance-based, not bit-exact.

## Pause, slow motion and live tuning

- A20 (verified on pinned 1.14.0, test `a20`): the loader, as proxy owner, is the only writer of the world proxy's `set_time_step` (`mode = 0`, factors 1.0 / 0.5 / 0.25, 0 = pause); the controller stays the tick owner. The proxy scales its world's dt and time scale ([`comp_collection_proxy.cpp` L430-445](https://github.com/defold/defold/blob/a81dbb0478e8b73931dc2d671563204f6ac0ef82/engine/gamesys/src/gamesys/components/comp_collection_proxy.cpp#L430-L445)); the world runs no fixed step at a time scale ≤ 0.001 and otherwise steps with (1/60) × factor ([`gameobject.cpp` L3187-3206](https://github.com/defold/defold/blob/a81dbb0478e8b73931dc2d671563204f6ac0ef82/engine/gameobject/src/gameobject/gameobject.cpp#L3187-L3206)), which is the Box2D step dt ([`comp_collision_object_box2d.cpp` L691, L710](https://github.com/defold/defold/blob/a81dbb0478e8b73931dc2d671563204f6ac0ef82/engine/gamesys/src/gamesys/components/box2d/comp_collision_object_box2d.cpp#L691)). Rendering and `update` (dt 0) continue while paused.
- **Pause** stops every fixed step: no physics, `fixed_update`, bounds/crash/FINISH evaluation or queued resets. Input still reaches the world ([`OnInput`](https://github.com/defold/defold/blob/a81dbb0478e8b73931dc2d671563204f6ac0ef82/engine/gamesys/src/gamesys/components/comp_collection_proxy.cpp#L849)), so the owner drops drive, Retry, section and preset input while paused and clears held keys, touch pointers and drags on pause and on resume; a key held through the pause needs a new press. Resume sets the factor only after the owner has acknowledged and cleared its input.
- **Slow motion is a time scale with smaller steps, not a replay:** the world keeps 60 fixed callbacks per engine second, each 1/120 or 1/240 s. Per-step limits (Box2D's rotation cap of 0.25π per full step, engine pitfall 6; four solver substeps per step) therefore change with the factor, so trajectories are close to, not identical with, 1.0; `a20` reports a throttle-from-rest comparison at all three factors. Values captured at a factor other than 1.0 are not comparable with the measurement protocols: telemetry, station reports and the feedback copy record the factor and the count of ticks not at 1.0, and every automated debug case except `a20` and `a21` (whose comparable replays assert 0 scaled ticks) asserts a 1/60 s step on every tick. Every world switch (station, Edit/Play, import) starts at 1.0; Edit worlds always run at 1.0.
- Single-step is not implemented; never fake it in the UI.
- Live tuning classifies each parameter as LIVE, NEXT_RESET or REBUILD, validates finite values/ranges/units and applies changes atomically at a tick boundary.
- The camera choice (A/B) and the live camera settings (#443, `camera_settings.lua`) are render-only player settings, not tuning: the controller, the single camera owner, applies them in `update`; they never reach a body, the fixed tick, a replay identity or a record (test `cam443`: identical fixed-tick physics and MATCH replays across live switches).

## Command playback and ghosts

- Use the smallest adapter the issue needs (A21 preset comparison, A22 regressions); no general replay product.
- Record canonical configuration, creation order, initial poses/velocities and first command tick. Apply exactly one command per tick through the live vehicle path, with live input disabled.
- Define missing/duplicate/out-of-order tick policy and outcome tolerances before running; compare at two render rates (e.g. 30/60 FPS) with 60 Hz physics.
- A good trace and a deliberately bad trace must each produce their expected outcome. Ghosts use recorded transforms as a visual reference; no bit-exact re-simulation or split screen.
- A21 (test `a21`): the controller records from a station start (format version 1, [gym notes](../../main/gym/README.md#record-and-replay)) and replays as one more command source in the same `fixed_update`, one recorded command per tick through `vehicle.apply` with live input ignored. Tick policy: one entry per fixed tick; a missing or repeated tick invalidates the recording (replay refused), out-of-order entries cannot be stored, the player stops on a gap. Tolerances, declared before running: same preset and tuning, chassis position ≤ 0.05 m and angle ≤ 0.05 rad on every tick (MATCH, else DIVERGED); other presets report the deviation (COMPARED). Ticks at a factor other than 1.0 or live tuning make a run not comparable; pause freezes recorder, player and ghost. The ghost is sprite-only (no collision object or body). Recordings live on the controller instance and are discarded with the world (station switch, Edit/Play, import).
- A22 (test `a22`, [gym notes](../../main/gym/README.md#regression-traces-a22)): regression traces are stored A21 format-v1 recordings of preset A (unmodified) from station starts, replayed by the same player (`replay.install` validates the whole trace first; a short or malformed trace is refused). Outcomes (jump distance, top speed, air jump) and the per-tick pose MATCH are checked against tolerances frozen before the first recording; a perturbed trace and a perturbed preset value must fail. Evidence is limited to HTML5 debug Chromium, 60 Hz physics at 1.0 and 30/60 FPS render; traces change only through the documented deliberate regeneration.
