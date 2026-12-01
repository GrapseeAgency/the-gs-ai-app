# Authorized project objectives
Repository: GrapseeAgency/the-gs-ai-app; starting reference observed on main: b8b4466c0066dc49301ba5dfd27cfa5fb17a0d28.

Continue the user's native application cleanup: repair undersized or weak icons, missing or inconsistent glass material, poor backgrounds, native UI abnormalities, lifecycle and performance defects. Android and iOS only. Do not edit web, CI, backend or shared contracts. Preserve existing native artwork and working behavior. Find real defects, implement focused fixes, test and verify. No manufactured work or time padding. Initial total elapsed execution budget: 6 hours. Stop sooner on verified completion or no productive safe path.

Acceptance: build and focused regression tests on both supported platforms; independently reviewed device screenshots/interaction evidence for light, dark, accessibility, dynamic type and adaptive layouts; no out-of-scope changes. Build success alone does not establish visual quality. No automatic push or destructive git operations.

Audit evidence: write `.autonomous/evidence.json` inside the project as an object with `android` and `ios` arrays. Each platform must cover navigation, chat, composer, attachments, settings, library, voice, onboarding, billing and overlays. Each entry has `area`, `source`, `finding`, `verification`, `limitations` (all nonempty strings). Record actual evidence and explicitly label untested work; no fake passes. The schema check establishes coverage only; the independent review gate must validate accuracy and device behavior before completion.
