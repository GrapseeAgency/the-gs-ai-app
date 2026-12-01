# Technical knowledge
- Existing main revision observed through the authorized GitHub connector: b8b4466c0066dc49301ba5dfd27cfa5fb17a0d28.
- Native Android Kotlin/Compose; compileSdk 35, minSdk 26. No tracked gradlew launcher found in tree; installed matching Gradle required (inspect android/gradle/wrapper/gradle-wrapper.properties).
- Native iOS SwiftUI, XcodeGen project, scheme GSApp; simulator and Xcode required. See ios/README.md for optional native FFI framework and test skips.
- Previous native changes covered shared glass/rims, drawer, attachments, model controls, voice lifecycle and settings. Their runtime behavior has not been independently verified.
- Current delivery host Debian 13 x86_64, Python 3.13.5, Git, Node, Java and Linux Swift installed; no Codex/Claude/Gemini agent CLI, Android SDK/Gradle, Xcode, authenticated agent API or local GS-AI checkout found. GitHub direct DNS lookup failed; GitHub connector is authorized for repository access, not a launchable shell credential.

- Controller hardening baseline: GitHub main 3587fe2756c22fcd98991d965e02f373c87be2d7. Runtime control state is initialized outside the worktree; never use the tracked initial state as an active checkpoint.
- Verification evidence must name current actual source files and matching SHA-256 digests. The real two-session smoke test exercises a first marker and a separately verified recovered second marker in a disposable Git repository.
