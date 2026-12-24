# Approved toolchain and native Bridge baseline

Canonical machine record: [toolchain-lock.json](../tools/toolchain-lock.json).

Defold/Bob **1.14.0**, engine `a81dbb0478e8b73931dc2d671563204f6ac0ef82`, integrated **Box2D 3.1.0**, JDK **Eclipse Temurin 25.0.4.1+1**. Bob is independently hashed on every build. In CI `tools/g1/jdk.py` downloads the JDK archive from the fixed address in the lock and checks its SHA-256, then setup-java unpacks that file. `ci_selector` is only the name setup-java gives it. `build.py` verifies the exact effective Temurin build and fails on any other. Such a failure requires a reviewed toolchain update, not automatic acceptance of another JDK.

JDK source: until 2026-12-24 setup-java asked `api.adoptium.net` for the address of the same archive. Adoptium took that service offline on that day because of a security incident ([report](https://safedep.io/blog/adoptium-ci-secrets)). The pinned archives are the ones from August 2026: GitHub dates them 2026-08-21, their signatures of 2026-08-18 are valid for the key bundled in setup-java (`3B04D753…65F8F04B`), and the Linux archive is identical to an installation of 2026-10-17. For a new JDK change `build`, `ci_selector`, both addresses and both SHA-256 values together; Renovate does not propose it.

Bob source: Defold's archive `d.defold.com/archive/stable/<engine sha>/bob/bob.jar`, keyed by engine sha; it served the pinned bytes (sha256 match, Last-Modified 2026-10-12) on 2026-10-20. Defold re-created the GitHub release 1.14.0 on 2026-10-19 at `d295ed4` ([#13508](https://github.com/defold/defold/pull/13508): iOS/macOS `Info.plist` only) and re-uploaded its assets; the recorded ones now differ (release `bob.jar` `d8cbe667…`). The pin stays engine `a81dbb0` with the same Bob SHA-256 `90da8341…`; only the download URL changed (2026-10-20).

The [G1 baseline run](https://github.com/bongohorse/rider/actions/runs/38697533465) passed all eight physics cases in both configurations on Linux headless, Windows headless and HTML5 debug. Browser: Playwright 1.64.1, Chromium 156.0.8078.4. Native graphics/input and Android install/device behavior are not approved by this evidence. Native Bridge baseline is now recorded below.

The manifest selects only integrated Defold physics libraries. Extender already rebuilds the engine in G1. Its returned source/version and platform logs are retained with each build; no custom physics SDK is substituted. Runner labels fix the OS family, while each CI run records the actual image.

Version changes require review and rerunning affected platform cases. Preserve the existing exact pins; Renovate does not automerge. New dependencies need purpose, version/commit, source, license, update/removal path and platform evidence. Do not use floating ZIP URLs. Engine/Bob/extension update coverage needs verified extraction; GitHub Actions coverage alone does not establish it. Native build caches must include engine/SDK, target, variant and extension identity; retain a clean-build baseline. Network/buildserver failures are BLOCKED, not permission to substitute another toolchain.

## Native Bridge / matching wrapper

Source release 2.5.0, immutable commit `567c7efb2f72626af71967984bd33dde856f0d36`, source archive SHA-256 `94807c707dd2814f5038fc26a9a20bcb4428a18b5e6d581d031507926a003958`. That exact tag supplies Python package 3.0.0, native-reported 2.0.0, actual API 2. Baseline native input/state/screenshot and started-release-negative evidence: [38701899289](https://github.com/bongohorse/rider/actions/runs/38701899289); shared CLI confirmation [38702661582](https://github.com/bongohorse/rider/actions/runs/38702661582). [Bridge details](contracts/bridge.md) record version metadata inconsistency, the explicit user implementation instruction and unresolved license provenance.

Windows CI graphics uses independently pinned [Mesa source asset identity](../tools/ci-graphics-lock.json), only in disposable per-process copies. The engine remains the pinned Defold build; this adds no physics engine or production rendering dependency.
