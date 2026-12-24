# Level visuals contract (#537)

Binding vocabulary and data model for level materials, depth, light, backgrounds, decorations and local textures under [#121](https://github.com/bongohorse/rider/issues/121). Decisions are Claudio's of 2026-11-05 unless noted; the [#536 experiment](https://github.com/bongohorse/rider/issues/536) tested them. Issue labels hold task state.

**Contents:** [Boundary](#boundary) · [Vocabulary](#vocabulary) · [Track material](#track-material) · [Depth look](#depth-look) · [Vehicle position](#vehicle-position) · [Facing](#facing) · [Run order](#run-order) · [Light](#light) · [Vehicle shadow](#vehicle-shadow) · [Backgrounds and foreground](#backgrounds-and-foreground) · [Driving effects](#driving-effects) · [Effects](#effects) · [Decorations](#decorations) · [Local textures](#local-textures) · [Format and compatibility](#format-and-compatibility) · [Assets](#assets) · [Measurement](#measurement) · [Task map](#task-map)

## Boundary

Everything here is visual. It never writes collision, physics, replay or the follow camera. Visual consumers may read camera and vehicle GO transforms. The collision plane and driving line stay where the compiled level puts them. The [road-look contract](road-look.md) still owns parameter set v1, the projection, resources and 3D look controls; this contract owns what later tasks add to them.

## Vocabulary

| Term | Meaning |
| --- | --- |
| Driving line | The compiled terrain line the wheels touch. |
| Surface | The top of the track, seen from above. |
| Side Band (Band) | The strip that follows the driving line down the front face, such as a grass edge. |
| Side Fill (Fill) | The body below and behind the Band, such as earth. |
| Level material | One Surface, Band and Fill choice for a whole level. |
| Override | A replacement for one of those three in the level material. |
| Rim, End | Internal geometry derived by the renderer, not authored. They replace nothing a level stores. |
| Depth | The horizontal parallax control per layer. Background vertical position and parallax are independent controls. |

## Track material

- A level has one material, with optional Surface, Band and Fill overrides. Materials per section, material changes along the track and dark zones are later work.
- **Surface** repeats along the track and shows one cross-section over its width, without repeating across it.
- **Band** follows the driving line and shows once. It repeats along the track and is transparent below its art. On very steep slopes it compresses along the line; the Smooth Tool ([#564](https://github.com/bongohorse/rider/issues/564)) is the remedy, not a slope limit.
- **Fill** lies in world coordinates and repeats, so it never stretches. Claudio chose this on 2026-11-05: "texture verzerrung will ich nicht". Broad lighter and darker areas lie over it. A Fill without rows, joints or plates (`LOOSE` in `material.lua`, today Meadow) is also shown turned by 90 degrees in patches, so its stones do not repeat in rows (#661).
- Surface and Band meet in one colour at the fold, without a hard light edge.
- The textured route keeps its 52-byte vertex and no new vertex stream. Levels without a material stay byte-identical at 36 or 48 bytes, according to their profile.
- The Surface art may have a frayed transparent far edge above an opaque lower zone. The contact side stays opaque, so the wheels never appear to touch a hole. Above image row 24 of 128 the art blends over whatever lies behind the run: the background or an earlier run. Below it the art lies over Fill.

## Depth look

Claudio chose these values on 2026-11-05. No level has a material before this work, so the rule is:

- The first material choice replaces the level-wide look with these defaults and enables the authored profile, also on a legacy level. Each choice is stored at once as one Undo step (#604). Section overrides stay. [#542](https://github.com/bongohorse/rider/issues/542) stores the material and enables the profile, [#573](https://github.com/bongohorse/rider/issues/573) sets these values, and [#543](https://github.com/bongohorse/rider/issues/543) offers it.
- A level without a material keeps its values and parameter set v1.
- Parameter set v2 is valid only on a level with a material; without one it is refused.

| Value | Default | Range |
| --- | --- | --- |
| `width` | 0.6 m | 0.05–4 |
| `perspective` | 6 | 0–6 |
| `angle` | 45° | 0–75 |
| `side` | 64 m | 0.25–64 |
| `shading` | 1.15 | 0–2 |
| `vehicle_position` | 0.5 | 0–1 |

These ranges come from the #536 prototype, where Claudio used them. He confirms them with the GO of [#573](https://github.com/bongohorse/rider/issues/573). They form parameter set v2:

- v2 is stored as `road_look.params.version` 2. It has the fields of v1 plus `vehicle_position`, and a wider range for the listed values.
- The `road_look.version` container, the section override version and the `authored-v1` profile ID stay at their present values. An older reader refuses `params.version` 2.
- Section overrides of `width`, `side` and `shading` use the v2 ranges on a level with v2.
- `vehicle_position`, `perspective` and `angle` are level-wide.
- Set v1 keeps its ranges and meaning.

The formula in [road-look.md](road-look.md#projection-and-spaces) stays, with the body shift below. These [road-look.md](road-look.md) limits hold only for v1: the denominator of at most 1.05 with no folds, and the 2 m bound for local styles. In v2 the denominator lies between 0.4 and 1.6, [Facing](#facing) handles folds, and bounds use a width of up to 4 m.

## Vehicle position

`vehicle_position` sets where the driving line lies on the Surface: `0` at the front edge, `1` at the back edge. The renderer moves the complete visible body by `vehicle_position × width` in front of the line, using the local width where a section override sets one, so the vehicle stays on the middle there too. The shift needs no new geometry, and projected bounds include it. The value exists only in v2, so levels without a material have no shift.

## Facing

On a level with a material, a face that turns away from the camera is hidden, never drawn over a face in front of it. This covers run-end caps on both sides and the Surface. A level without a material keeps its present streams, so these faces stay drawn there, as they always were. The Surface folds at `tan(angle) / (perspective / 40)` above the camera centre: about 6.7 m with the values above, so zoomed-out views depend on this rule.

## Run order

Where two runs overlap, the one that is lower in that overlap is in front (Claudio's idea of 2026-11-05). Height is compared only inside the overlap, so a bridge stays behind a long climb that passes under it. All sections of a run share one draw position, so runs that truly cross keep one order: the rule holds where one run is lower throughout. This applies on all routes, in Play and in Edit. Terrain stays behind all other world objects.

## Light

Static light bakes into existing colour data and never follows the camera. It comes softly from the upper left: rising faces brighten and falling faces darken, while flat ground stays neutral. It fades within a few metres below the driving line, and the Surface darkens slightly towards its back edge. `shading` sets the strength, and a section override sets it locally. Starting values from the prototype, which [#541](https://github.com/bongohorse/rider/issues/541) may tune:

| Value | Start |
| --- | --- |
| Light direction | (-0.55, 0.83) |
| Gain limits | 0.62–1.22 |
| Fade below the line | `exp(-drop / 2.5 m)` |
| Body darkening | `mix(0.7, 1, exp(-drop / 5 m))` |
| Surface back edge | 0.86 |

What stands behind the road shades it ([#661](https://github.com/bongohorse/rider/issues/661)): the ground shader darkens the Surface under the eight nearest decorations placed "Behind" with a picture of at least 1.4 m² at their size, except lamps and hidden things. Beyond eight, a shadow comes in over 3 m of the way, so none pops up. The shadow starts at the back edge, leans to the right away from the sun and ends a little below the driving line. `main/decorations/renderer.lua` (`shade`) picks them once a frame from what is on screen; the render script hands them to the ground as the constant `shade`. Nothing is baked into a level. Only a level with a material has these shadows. The ground is drawn in perspective and decorations are not, so far from the middle of the screen a shadow's back edge lies a little beside its tree.

## Vehicle shadow

A soft ellipse lies on the driving line below the vehicle and follows the slope. It gets smaller and lighter with height. Over a gap with no ground below it disappears. It reads wheel positions and driving lines, not physics state, and its lookup must stay cheap on a full-size level. Starting values, which Claudio judges in the [#572](https://github.com/bongohorse/rider/issues/572) drive test:

| Value | Start |
| --- | --- |
| Width | 1.7 × wheel distance, with a 5:1 ellipse |
| Strength | 0.5 on the ground, 0.08 at the fade height |
| Size | 100% on the ground, 40% at the fade height |
| Fade height | 4 m |

## Backgrounds and foreground

- A level has up to five background layers and one foreground, stored as one level-wide block: master enabled state, preset ID and, per layer, visibility, image, Depth and Auto. The master Background ON/OFF suppresses all six slots without changing their individual choices (Claudio, 2026-11-06).
- One unitless Depth in **−0.25..1** drives horizontal scroll with factor `1 − Depth`: 1 fixes X to the screen, 0 moves at world speed, and a negative value moves faster in front. Auto is the default: from farthest background to nearest, **0.9, 0.75, 0.55, 0.35, 0.15**; foreground **−0.1**. Auto does not erase manual Depth. [#546](https://github.com/bongohorse/rider/issues/546) defines horizontal mapping; [#548](https://github.com/bongohorse/rider/issues/548) validates it.
- For background slots 1–5, vertical motion is independent of Depth ([#605](https://github.com/bongohorse/rider/issues/605)): normalize camera Y around the midpoint of the level’s vertical bounds, using at least a 12 m input span, clamp continuously to `[-1, 1]`, and multiply by `0.75 m × (1 − Auto Depth for the slot)`. With absent vertical settings the viewport centre stays inside the image’s middle eighth even beyond the level bounds, so every active image intersects the viewport at both extremes. Near slots travel more than far slots by default. Optional `vertical_position` in **−4..4 m** shifts the image up for positive values; optional unitless `vertical_parallax` in **0..1** replaces `1 − Auto Depth` in this formula, independently of Auto. Missing values use position 0 and the original slot amount exactly. At all allowed settings the sample at viewport centre stays inside the actual 12 m image: its maximum offset is `4 + 0.75 = 4.75 m < 6 m`, including outside level bounds. These controls apply only to slots 1–5; slot 6 refuses both fields. Play reads compiled level bounds; Edit reads the document’s derived bounds after committed edits. These inputs are read-only; no camera, physics or simulation writes. Foreground slot 6 retains #603’s behavior.
- Background images preserve aspect ratio at a 12 m reference height, repeat horizontally in world metres, and clamp vertically to their actual edge pixels including alpha. Camera centre and orthographic extents are read-only inputs; units convert once at the GO boundary. Changing Depth never moves the camera, bodies or driving line.
- Vertical motion never shows a gap. Empty/disabled layers create no quad objects or image resources and run no UV updates. Live OFF releases owned image/buffer references; the engine may retain its bounded mesh VB pool until world teardown (engine pitfall 11). Shared immutable materials stay with the loader to avoid shader churn (pitfall 10).
- The foreground is anchored to the screen bottom vertically and scrolls only horizontally with Depth. Its complete image height maps to the viewport, preserving aspect ratio and including its transparent silhouette; camera Y and vehicle overlap never crop it or select an extended edge row. It draws below the HUD and touch controls.
- Around the vehicle, the foreground uses a screen-space ordered Bayer cutout with a broad smooth falloff and 25% coverage at the centre. The pixel pattern is fixed to the framebuffer, with no time or random phase. Only the visual vehicle GO position is read; no physics, camera or simulation writes. Claudio judges the see-through quality in the #603 drive test.
- A missing image falls back to the preset.
- The HTML5 editor library has a Background tab beside the Texture tab (#706): four original presets, a master switch and per-slot visibility, Depth and Auto. Its **Layer images and height** panel sets the image preset per slot, plus vertical position and vertical parallax for slots 1–5 (shown in the editor's inspector dock, #686). Each choice is stored at once as one Undo step (#604), a Depth or vertical slider drag previews and stores on release, Undo replaces Discard, and Auto retains the manual Depth. Canvas modal dialogs temporarily hide the library and the panel and drop an unreleased drag preview; changing the document or leaving Edit closes the panel. Art and Auto values require Claudio's drive test.
- The authored block is `editor.backgrounds`: `{version: 1, preset, enabled, layers}` with exactly six layer slots, each containing `visible`, `auto` and manual `depth`. An optional `image: {preset, hash?}` chooses another built-in preset's corresponding slot or names a local SHA-256 image with that preset fallback. Authoring either optional vertical field raises only this block to `version: 2`; version 1 remains accepted and unchanged when those fields are absent. Version 1 refuses vertical fields, and older readers refuse version 2. The editor/compiler 15 and station schema 7 containers remain sufficient because they already delegate background validation to this versioned block. Resource paths are resolved internally and never saved. Missing local bytes warn and preserve the reference. Applying the block raises editor/compiler to 15 and compiled station schema to 7; material-only files remain 14/schema 6, and untouched legacy files retain their versions. Unknown versions, fields, IDs and invalid sparse slots are refused without rewriting the source.

## Driving effects

- `main/game/effects.lua` (#742) shows what already happens: dust and crumbs behind a driven wheel on the ground, a burst on a landing, the finish gate and its confetti. It only reads wheel contacts, speed and the finish; it never writes physics, scoring, replay or the camera.
- The dust takes its colour from the Surface of the level material, so it matches every world.
- After the finish of a shipped course the buggy brakes to a stop and the world runs on for three seconds (`run_runtime.ROLL_OUT`), so the confetti falls; then the loader stops it as before. Crashing or leaving the course does not end the roll-out, the player's Retry does.
- The finish gate replaces the plain finish line and its label on levels with a material. Its base stands on the authored finish line; the crossing test stays with the run.
- `tools/art/effects.py` generates `main/effects/`; `--check` compares the committed files. Particle work stays within the project limits of 64 effects and 1024 particles.


## Effects

Fire, smoke, steam, sparks, a waterfall, snow, leaves, fireflies, bubbles, confetti and a firework (#656) are course objects of the kind `effect`: placed from the library, changed in Properties, copied, mirrored and kept in passages like any other. The ready ones are only settings, so a new look needs no code. Pictures only: an effect has no body, nothing in the game reads it and it moves no course bounds (whose floor ends a run). A course whose only objects are effects starts no object runtime and drives exactly as without them (`mechanisms.idle`).

- **Route (#665):** one fixed mesh of 200 squares (`main/gadgets/effect/quads.buffer`) and a vertex shader that puts each particle where its age belongs (`effect.vp`). The game sends one time value per effect and frame. So every setting can change while it plays, the cost for the game does not grow with the number of particles, a paused run stands still, and an effect that comes into view has always been running. The built-in ParticleFX stays for the dust, the landing and the finish: its settings can only be changed in the Defold editor.
- **Settings** (`gadget_kinds.lua`): picture, when it plays, layer, three colors over its life or one each, opacity, amount per second, life, size at first and at the end, width of the source, direction, spread, speed, fall, air, wobble, turning. At most 200 are in the air per effect; with a long life fewer are born per second, and Properties says so.
- **When:** always, or in one burst each time the buggy comes within 4 m beside and 15 m above or below. In the editor such a burst repeats, so one sees what it does.
- **Layers:** behind the road, behind the buggy, in front.
- **Less motion** (system setting): steady effects are still pictures, bursts do not play; in the editor a burst is a still picture too.
- **Cost:** one mesh and one draw call per effect in view; outside the view it does not exist. A course has room for 48 objects, effects included. The road may use 128 of the engine's 160 meshes; if there is no room, the effect is left out.
- **Mixing:** every mesh of the world pass gives premultiplied colors (`world.render_script`), because sprites leave that blending behind (#632). Glow and sparks cover less of what is behind them, so they shine.
- `tools/art/gadgets.py` makes the pictures (`shapes.png`, in the order of `course_effects.SHAPE`), the mesh and the library tiles.
## Decorations

- A decoration belongs to the track, not to world XY: terrain source ID, position along the run, offset from the line, placement, tilt flag and asset ID.
- Placements are Behind, Front and Body. Body is darkened inside the terrain body.
- Anchors resolve to a position and angle on compiled samples, and a track edit refits them on release.
- The preset set lives in `main/decorations/` and `tools/art/decorations.py` generates it: Meadow, Quarry, Volcano and City (#742). Meadow has the full range (trees, plants, animals, rocks, props, fences); the other three add what belongs only to them: cactus, dry bush and red rock; dead tree, lava rock and basalt spire; street tree, lamp, barrier and tyres. `main/decorations/assets.lua` lists the stable asset IDs and sizes; an unknown asset ID is refused and the file stays unchanged.
- Wind (#662): trees, bushes, grass and flowers sway; rocks, signs and other props stand still. `main/decorations/motion.lua` names what moves, how far (at most 0.1 m to each side at the top, at size 1) and how fast. The picture is bent in the vertex shader `main/decorations/decoration.vp`: the foot stays, neighbours follow one after the other, and grass and bushes lean after a passing buggy, up to five times as far. The controller only sends the time and the buggy's position once a frame, so a plant costs no script work on or off the screen. It is an effect of the picture alone: poses, levels, physics and replay do not change. The wind also blows in Edit (a selected plant stands still), stops while a run is paused, slows down in slow motion and is off if the browser reports that the player wants reduced motion.
- Animals (#663): cow, sheep and pig, drawn by `tools/art/animals.py`. Each is one asset with several pictures (`cow.png`, `cow-b.png`, …) that the atlas plays as a loop: chewing, a swinging tail, the head down to the grass. A herd does not move in step: each starts elsewhere in its loop and runs up to a tenth faster or slower. They have no collider and take no notice of the buggy. If the browser reports that the player wants reduced motion they stand still.
- Draw order: Behind lies behind the terrain mesh (z −3), so the mesh hides it where they overlap. Body lies over the terrain and behind everything else (z −1.5), darkened. Front lies in front of vehicle and pickups (z 3). Sprites outside the view are disabled. The terrain budget counts each decoration as a sprite and a GameObject with what the course already uses, so an over-limit course is refused with the limit and a correction.
- The HTML5 editor's Decor tab (library) opens the tool: palette, placement, tilt and offset. A click places on the nearest visible run within 8 m; a click on an object selects it, and a drag moves it along the track. Each finished action is one Undo step and saves like other edits. Selected objects can be copied, deleted, hidden in Edit and locked; lock protects source fields at the document boundary. Hidden objects draw faint in Edit and stay selectable, and they still render in Play, like other hidden source objects. A budget refusal blocks only growth, so an over-budget level stays correctable.
- Items may hold optional `scale` (0.25–3) and `generated`. Populate in the tool (`main/decorations/populate.lua`) fills the whole track or a stretch between two clicked x positions from an asset set, density, spacing, size range, slope limit and seed. It uses a private random stream, skips 5 m around START and FINISH and writes ordinary anchored items in one Undo step. A re-run replaces unlocked generated items in the stretch; hand-placed and locked items stay. A result over the limit places nothing.
- A fence is an item with `to` after `distance` and a fence asset: a strip mesh on one part of the source, standing upright 1 m with a repeating 2 m texture whose U runs on with arc length, so no gap shows. It compiles to `decorations.fences` as points. Its offset is vertical. Fences are limited to 32 a level; a longer one is thinned to 256 points, keeping both ends. They count one mesh and one GameObject each in the budget. The tool's Fence button takes a start and an end click on one terrain piece; a drag slides the fence and keeps its length.
- Every committed edit re-resolves anchors in the same Undo step, never during a drag, and a Populate is not re-run. Each resolved item records its pose in optional `at`. An item whose source is deleted or too short keeps that pose: it draws red in Edit, gets a warning with a jump target and stays out of Play, until a drag moves it onto a run or it is deleted.
- Decorations have no collider and no effect on physics or replay. Rendering stays within the 1024 sprite and game object pools, with an actionable refusal.
- The authored block is `editor.decorations`: `{version: 1, next_id, items}` with up to 512 items `{id: "dN", source: "oN", distance, offset, placement, tilt, asset}`. `source` is the stable ID of a terrain piece: a line, curve or terrain prefab. `distance` is in metres along that piece from its entry, a jump gap adding nothing. `offset` is at most 8 m along the line's upward normal. `placement` is `behind`, `front` or `body`. With `tilt` the object follows the segment, read left to right; without it the object stays upright.
- The block needs editor/compiler 16. It compiles to `decorations` in station schema 8: `{version: 1, items: [{position, angle, placement, asset}]}`, world transforms that the renderer reads. An anchor whose source is missing or too short stays in the source and is left out of the compiled list. The block touches no field the simulation reads, and bounds ignore it. Removing the last decoration removes the block and lowers the document again, so older readers keep opening it. Opening compiled geometry as lines (no usable source) has no anchors and drops the compiled decorations from that copy; the file stays unchanged.

## Local textures

- Imported images stay in a browser-local store with a size budget, keyed by content hash. Levels hold references only, which protects the 256 KiB source limit.
- Local textures are not exported with a level. Claudio promotes an image to a built-in preset through GitHub ([#556](https://github.com/bongohorse/rider/issues/556)).
- A missing texture shows its preset and a warning. A failed store never touches the level save.

## Format and compatibility

- A saved reference is a stable preset ID or a local content hash, never a path. An unknown preset ID is refused. A local hash whose data is missing falls back to the level's preset, with a warning.
- A layer or surface that references a local hash also names the preset it falls back to.
- A task that adds a stored block or value raises the version in that task; `road_look.params.version` 2 carries parameter set v2.
- The level material is `editor.material`: `{"version":1,"preset":"meadow","surface":"quarry"}`, where `surface`, `band` and `fill` are optional overrides. It needs editor and compiler version 14 and the authored profile, and compiles to `material` in station schema 6. New documents stay at version 13 until they get a material, so older readers keep opening them.
- Unknown versions and values are refused and the original file stays unchanged, as in [road-look.md](road-look.md#production-compatibility). Older levels stay byte-identical until an explicit Apply.
- `terrain_material` in the URL works only in debug builds, as a test override.

## Assets

- Original generated assets are the normal source and need recorded generation inputs and provenance. Do not wait for supplied final art.
- Claudio may supply assets to complement or replace them; those need recorded permission.
- Kenney assets are test fixtures, separate from the original presets. They stay until Claudio explicitly asks to remove them.
- Nothing is copied from a third-party game's assets or look, and Claudio's reference stills stay out of the repository.
- Claudio approves art direction.

## Measurement

- The 1 MiB Fit payload and 16 MiB CPU working limits in `main/game/terrain_budget.lua` stay.
- A preset's two 512×128 textures and one 512×512 texture with mipmaps cost about 2.1 MB, measured as uploads in a debug build. [#539](https://github.com/bongohorse/rider/issues/539) ships the texture profile that gives terrain textures mipmaps. [#544](https://github.com/bongohorse/rider/issues/544) measures real cost and the profile's effect on the sprite atlas.
- Software-rendered frame times prove nothing about a device. Real GPU and phone cost stays NOT RUN until Claudio's device session.

## Task map

| Section | Tasks |
| --- | --- |
| Track material | [#538](https://github.com/bongohorse/rider/issues/538), [#539](https://github.com/bongohorse/rider/issues/539), [#540](https://github.com/bongohorse/rider/issues/540), [#543](https://github.com/bongohorse/rider/issues/543) |
| Depth look | [#573](https://github.com/bongohorse/rider/issues/573) |
| Vehicle position | [#571](https://github.com/bongohorse/rider/issues/571) |
| Facing | [#570](https://github.com/bongohorse/rider/issues/570) |
| Run order | [#577](https://github.com/bongohorse/rider/issues/577) |
| Light | [#541](https://github.com/bongohorse/rider/issues/541) |
| Vehicle shadow | [#572](https://github.com/bongohorse/rider/issues/572) |
| Backgrounds and foreground | Epic [#565](https://github.com/bongohorse/rider/issues/565) |
| Decorations | Epic [#567](https://github.com/bongohorse/rider/issues/567) |
| Local textures | Epic [#566](https://github.com/bongohorse/rider/issues/566) |
| Format and compatibility | [#542](https://github.com/bongohorse/rider/issues/542), [#548](https://github.com/bongohorse/rider/issues/548), [#557](https://github.com/bongohorse/rider/issues/557), [#552](https://github.com/bongohorse/rider/issues/552) |
| Measurement | [#544](https://github.com/bongohorse/rider/issues/544) |
