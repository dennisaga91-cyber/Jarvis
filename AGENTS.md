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

## Technology evaluation and multiple local runtimes

- A previous technology choice is a hypothesis to re-check, not an immutable requirement. When a relevant alternative appears, research current official documentation and compare quality, functionality, model support, Android integration, security, cost, maintenance, and device performance before recommending or changing the architecture.
- Do not equate an LLM model with its inference runtime or hardware backend. Keep model choice, runtime choice, and CPU/GPU/NPU selection separate.
- Multiple free/open-source runtimes may be integrated side by side when practical. Never claim a runtime is selectable or functional until its real adapter, model artifact, downloads, validation, and device path exist.
- Model artifacts are runtime-specific unless official documentation explicitly guarantees compatibility. Keep each runtime's model files, revisions, metadata, and checksums separate.
- Never replace or delete an existing working runtime just because a new candidate is added. Preserve user choice and downloaded models.
- Runtime comparison must include output quality and functional capabilities, not only tokens/second or memory. Use the same prompts and comparable model revisions/settings, document quantization differences, and distinguish measured results from assumptions.
- A model may propose an action/tool call, but the JARVIS application remains responsible for authorization and visible confirmation. Never allow a runtime integration to bypass existing safety gates or silently route local prompts/media to a cloud provider.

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
- Do not use `--allow-all-tools`, `--yolo`, unrestricted Autopilot or broad filesystem/network permissions. Grant only the minimum permission needed for a specific task.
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
