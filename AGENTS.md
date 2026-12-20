# JARVIS repository agent instructions

These rules apply to every coding agent working in this repository, including GitHub Copilot CLI.

## Project context

- JARVIS is an Android application built with Flutter/Dart and native Kotlin.
- Primary target devices: Samsung Galaxy S25 and a Lenovo Android tablet with 4 GB RAM.
- The app supports a device-aware local AI profile:
  - 4–6 GB physical RAM: SmolLM2 360M, compact text-only CPU profile.
  - 6–9 GB: Gemma 4 E2B, local multimodal profile.
  - 9 GB and above: Gemma 4 E4B, local multimodal profile.
- These are selection thresholds, not guarantees of runtime speed or memory safety. Never weaken the low-RAM protections without measurements on the target device.
- The local model is downloaded separately into app-private storage. It is not bundled into the APK.
- Cloud AI providers are optional. Paid API requests require explicit provider-specific consent.

## Actual development devices and host environment

- The owner currently has no Windows PC or other desktop PC. Never make a PC, PowerShell, WinGet, Windows-only application, or desktop SDK a prerequisite.
- The Samsung Galaxy S25 is the primary development and test device. Termux is installed and Debian/Ubuntu userlands have previously been set up through proot-distro. Before giving environment-specific commands, inspect which distribution is installed and active; do not assume the native Termux shell is a glibc Linux system.
- The Lenovo IdeaTab 11 is a secondary Android device. A Linux distribution is not currently configured there; do not assume Debian, Ubuntu, or a local build toolchain exists on the tablet.
- Prefer GitHub web interfaces and GitHub Actions for repository work, analysis, tests, and reproducible Android APK builds. A browser's desktop-site mode improves the web UI but does not provide a desktop operating system or local build tools.
- Install a Linux environment or SDK on the Lenovo only when a specific task requires it. Do not install large toolchains speculatively.
- For Copilot CLI on the S25, use a verified Debian/Ubuntu proot environment only after checking ARM64, glibc, and OpenSSL prerequisites. Native Android/Termux execution is not an officially supported target and must not be assumed to work.
- GitHub Copilot Free retains GitHub Chat and Copilot CLI, but as of 28 October 2026 the new Copilot-in-the-cloud agent is not part of Free. Do not promise cloud-agent functionality on Free.
- Copilot CLI consumes GitHub AI Credits. Before use, verify a 0 USD user-level AI Credits budget/hard stop. Do not enable additional usage or upgrade.

## Technology evaluation and multiple local runtimes

- A previous technology choice is a hypothesis to re-check, not an immutable requirement. When a relevant alternative appears, research current official documentation and compare quality, functionality, model support, Android integration, security, cost, maintenance, and device performance before recommending or changing the architecture.
- Do not equate an LLM model with its inference runtime or hardware backend. Keep model choice, runtime choice, and CPU/GPU/NPU selection separate.
- Multiple free/open-source runtimes may be integrated side by side when practical. Never claim a runtime is selectable or functional until its real adapter, model artifact, downloads, validation, and device path exist.
- Model artifacts are runtime-specific unless official documentation explicitly guarantees compatibility. Keep each runtime's model files, revisions, metadata, and checksums separate.
- Never replace or delete an existing working runtime just because a new candidate is added. Preserve user choice and downloaded models.
- Runtime comparison must include output quality and functional capabilities, not only tokens/second or memory. Use the same prompts and comparable model revisions/settings, document quantization differences, and distinguish measured results from assumptions.
- A model may propose an action/tool call, but the JARVIS application remains responsible for authorization and visible confirmation. Never allow a runtime integration to bypass existing safety gates or silently route local prompts/media to a cloud provider.

## Technology and architecture decisions

- Treat previous technology choices as recorded context, not permanent commitments. Re-evaluate them when a new alternative, model, runtime, device capability, or material version change appears.
- Before recommending an engine, framework, model, database, library, or provider, compare current alternatives against the actual product requirements. Do not select solely on raw performance or familiarity.
- Include functional completeness, output quality, model/checkpoint and quantization fidelity, modality support, agent/tool integration, Android API maturity, hardware backends, privacy/security, licensing, maintenance, ecosystem, build complexity, cost, and device performance where relevant.
- Separate the model from its inference runtime and its quantization/package. Do not attribute model quality to a runtime without controlled evidence.
- Distinguish documented capabilities from features verified in this repository and from features still requiring device tests. Treat vendor benchmark claims as directional, not independent proof.
- For quality comparisons, use the same model family/checkpoint where possible, equivalent quantization and sampling settings, matched prompts/context, and a repeatable task set. Record any differences in conversion or packaging.
- State the recommendation, trade-offs, uncertainty, and evidence. Do not change the selected architecture merely because an alternative exists; change it only when evidence shows a better fit.

## Workflow: keep the collaboration short

1. Work on one clearly scoped task at a time.
2. Before editing, inspect the current branch, working tree, relevant code and existing tests.
3. Do not duplicate work already present in an open pull request or another active branch.
4. Use a dedicated feature branch or isolated worktree. Never commit directly to `master`.
5. Do not create a second agent task merely to make work look parallel. Use Copilot primarily for an independent review or a small, well-defined implementation task.
6. Do not merge pull requests, push to `master`, change repository settings, or enable paid services. Those actions require explicit owner approval.
7. Do not reformat or refactor unrelated files.

## Safety, privacy and spending

- Never add API keys, passwords, OAuth tokens, Telegram tokens, Home Assistant tokens, signing keys, keystore files or personal data to source control, logs, test fixtures or pull-request descriptions.
- Never print secret values. Use redacted placeholders in examples.
- Never run a paid API request, purchase credits, enable usage billing, upgrade a plan or change a spending budget.
- Do not use paid Copilot models or enable Copilot additional usage. Respect the owner's Copilot Free allowance and stop when it is exhausted.
- Do not use `--allow-all-tools`, `--yolo`, unrestricted Autopilot or broad filesystem/network permissions. For first reviews, deny the `write` tool plus `shell(git commit)` and `shell(git push)`; approve shell commands only when clearly read-only. Grant only the minimum permission needed for a specific task.
- Treat external generator links as optional browser links. Do not add automatic uploads, purchases, subscriptions or API integrations without a separate approved task.
- Keep Android Keystore and production signing material out of GitHub. Preview signing is not production signing.

## Android and local AI rules

- Preserve provider-specific encrypted API-key storage and the paid-request consent gate.
- A provider switch must not silently authorize paid usage for the new provider.
- Never change a priced provider's pinned model ID or API endpoint without updating and verifying its official pricing information.
- Free-tier quotas are provider-account dependent. Do not imply JARVIS can detect an external billing-plan change.
- Preserve model download integrity checks, resumable downloads, storage checks and app-private storage.
- Preserve explicit capability checks: the compact SmolLM2 profile is text-only. Image/audio requests must fail clearly before native inference when a text-only model is selected.
- Do not silently fall back from local inference to cloud inference.
- Microphone recording must be user-initiated, visible and stoppable. Never add hidden or automatic recording.
- Dangerous phone actions require the existing visible confirmation flow. Do not weaken it.
- Treat Accessibility, overlay, camera, microphone, contacts, SMS and notification access as sensitive permissions. Do not add new permissions without a concrete feature and privacy rationale.

## Validation

For Dart changes:
- Run `dart format` on changed Dart files only.
- Run `flutter analyze --no-pub --no-fatal-infos`.
- Run `flutter test --no-pub`.

For Android/Kotlin or packaging changes:
- Run the repository's Android preparation script only when the local environment is configured:
  `bash tool/prepare_github_actions_android_build.sh`.
- Prefer the repository GitHub Actions workflow for the reproducible universal APK build.
- Do not claim a device test based on CI alone.

For every change, report:
- Files changed and the reason.
- Tests/commands actually run and their outcomes.
- Any tests not run and why.
- Runtime/device risks still requiring S25 or Lenovo verification.

## Default review behavior

Unless the owner explicitly asks for implementation, perform a read-only review:
- Inspect the diff and relevant call sites.
- Prioritize correctness, security, privacy, cost, data loss and device compatibility.
- Cite concrete file paths and line numbers.
- Separate confirmed defects from hypotheses.
- Do not edit files during a review.
