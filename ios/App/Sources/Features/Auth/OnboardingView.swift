import SwiftUI

/// Onboarding — 6-step first-run wizard: interests, AI preferences,
/// capabilities, notifications, personalisation, ready.
/// Standalone chrome (custom back circle); the host wires presentation.
struct OnboardingView: View {
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var settings = SettingsStore.shared
    private var motionReduced: Bool { reduceMotion || settings.animationReduced }

    private enum OnboardingStep: Int, CaseIterable {
        case interests, aiPreferences, capabilities, notifications, personalisation, ready
    }

    // MARK: State

    @State private var step: OnboardingStep = .interests

    // Interests (multi-select, >= 1 to continue)
    @State private var selectedInterests: Set<String> = []
    /// The twelve topics. Shared with Profile's personalization page rather
    /// than copied there: two lists that must agree always drift.
    static let interestOptions = [
        "Writing", "Coding", "Research", "Business", "Design", "Education",
        "Science", "Language", "Productivity", "Entertainment", "Marketing", "Data"
    ]

    // AI preferences (sensible defaults pre-selected). PHASE 2 parity with
    // Android: the "Reasoning effort" card is gone — reasoning-mode vocabulary
    // is not ordinary-user configuration. The answers that DO have a consumer
    // (Home's suggestions read the pinned capabilities; the greeting reads the
    // name) are committed by `commit()` on the way out.
    @State private var responseStyle = "Standard"
    @State private var personality = "Professional"

    // Capabilities (multi-select, >= 1 to continue)
    @State private var selectedCapabilities: Set<String> = []

    // Notifications (defaults per spec)
    @State private var notifyTasks = true
    @State private var notifyFiles = true
    @State private var notifyAssistants = false
    @State private var notifyNews = false

    // Personalisation
    @State private var displayName = ""
    @State private var accentChoice = 0

    // Ready progress — the one aurora moment
    @State private var readyProgress: CGFloat = 0
    @State private var readyAnimated = false

    struct CapabilityOption {
        let title: String
        let caption: String
        let variant: NativeIllustrationVariant
    }

    /// Shared with Profile's personalization page, same reason as the topics.
    static let capabilityOptions: [CapabilityOption] = [
        CapabilityOption(title: "Draft and write", caption: "Emails, posts, docs and scripts", variant: .companion),
        CapabilityOption(title: "Research the web", caption: "Live sources with citations", variant: .research),
        CapabilityOption(title: "Analyse images", caption: "Charts, screenshots and scans", variant: .vision),
        CapabilityOption(title: "Write and fix code", caption: "Debug, explain and refactor", variant: .code),
        CapabilityOption(title: "Summarise documents", caption: "Long files into key points", variant: .documents),
        CapabilityOption(title: "Brainstorm ideas", caption: "Names, angles and wild cards", variant: .ideas)
    ]

    private var chipColumns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 180 : 104), spacing: Aero.Spacing.xs)]
    }

    private let totalSteps = 6

    var body: some View {
        GeometryReader { viewport in
            let short = viewport.size.height < 440 ||
                (viewport.size.height < 620 && dynamicTypeSize.isAccessibilitySize)
            VStack(spacing: 0) {
                if !short { header }
                ScrollView {
                    if short { header }
                    VStack(alignment: .leading, spacing: Aero.Spacing.m) {
                        stepContent
                    }
                    .padding(.horizontal, Aero.Spacing.m)
                    .padding(.top, Aero.Spacing.m)
                    .padding(.bottom, Aero.Spacing.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if short && step != .ready { continueBar }
                }
                .scrollDismissesKeyboard(.interactively)
                if !short && step != .ready { continueBar }
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(
            LinearGradient(
                colors: [Color(red: 1, green: 0.70, blue: 0.43).opacity(settings.highContrast ? 0 : scheme == .dark ? 0.05 : 0.22), Aero.background, Aero.background],
                startPoint: .topLeading,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
    }

    // MARK: Header (progress + back)

    private var header: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.s) {
            HStack {
                if step.rawValue > 0 {
                    Button {
                        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
                        withAnimation(motionReduced ? nil : Aero.spring) { step = previous }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Aero.text)
                            .frame(width: 44, height: 44)
                            .gsCapsuleGlass(.compactControl)
                            .contentShape(Circle())
                    }
                    .buttonStyle(KineticPressStyle())
                    .accessibilityLabel("Previous step")
                } else {
                    Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                }
                Spacer()
            }
            ProgressView(value: Double(step.rawValue + 1) / Double(totalSteps))
                .tint(Aero.accent)
            Text("Step \(step.rawValue + 1) of \(totalSteps)")
                .font(Aero.caption())
                .foregroundStyle(Aero.textMuted)
        }
        .padding(.horizontal, Aero.Spacing.m)
        .padding(.top, Aero.Spacing.s)
    }

    // MARK: Steps

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .interests: interestsStep
        case .aiPreferences: aiPreferencesStep
        case .capabilities: capabilitiesStep
        case .notifications: notificationsStep
        case .personalisation: personalisationStep
        case .ready: readyStep
        }
    }

    // Step 1 — interests

    private var interestsStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            onboardingOrb
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                    Text("Your smarter world starts here")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("Tell GS what inspires you. Your companion will shape itself around the way you think.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
            }
            StaggerIn(index: 1) {
                LazyVGrid(columns: chipColumns, alignment: .leading, spacing: Aero.Spacing.xs) {
                    ForEach(Self.interestOptions, id: \.self) { interest in
                        AeroChip(text: interest, selected: selectedInterests.contains(interest)) {
                            GSHaptics.select()
                            withAnimation(Aero.snappy) {
                                if selectedInterests.contains(interest) {
                                    selectedInterests.remove(interest)
                                } else {
                                    selectedInterests.insert(interest)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var onboardingOrb: some View {
        AnimatedGsIllustration(imageName: "GSCompanionOrb", size: 138, breathDuration: 2.7, rotationDegrees: 1.0, lift: -2, startDelay: 0.16)
        .frame(maxWidth: .infinity)
        .frame(height: 190)
    }

    // Step 2 — AI preferences

    private var aiPreferencesStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                    Text("Tune your AI")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("Set the defaults, every chat can override them.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
            }
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s + 4) {
                        SectionHeader(title: "Response style")
                        chipRow(["Concise", "Standard", "Detailed"], selection: $responseStyle)
                    }
                }
            }
            StaggerIn(index: 2) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s + 4) {
                        SectionHeader(title: "Personality")
                        chipRow(["Professional", "Friendly", "Playful"], selection: $personality)
                    }
                }
            }
        }
    }

    private func chipRow(_ options: [String], selection: Binding<String>) -> some View {
        LazyVGrid(columns: chipColumns, alignment: .leading, spacing: Aero.Spacing.s) {
            ForEach(options, id: \.self) { option in
                AeroChip(text: option, selected: selection.wrappedValue == option) {
                    GSHaptics.select()
                    withAnimation(motionReduced ? nil : Aero.snappy) { selection.wrappedValue = option }
                }
            }
        }
    }

    // Step 3 — capabilities

    private var capabilitiesStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                    Text("What should GS do first?")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("Choose at least one starting skill.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
            }
            StaggerIn(index: 1) {
                VStack(spacing: Aero.Spacing.s) {
                    ForEach(Self.capabilityOptions, id: \.title) { option in
                        capabilityRow(option)
                    }
                }
            }
        }
    }

    private func capabilityRow(_ option: CapabilityOption) -> some View {
        let selected = selectedCapabilities.contains(option.title)
        return Button {
            withAnimation(Aero.snappy) {
                if selected {
                    selectedCapabilities.remove(option.title)
                } else {
                    selectedCapabilities.insert(option.title)
                }
            }
        } label: {
            HStack(spacing: Aero.Spacing.s + 4) {
                NativeGsIllustration(size: 34, variant: option.variant, accessibilityLabel: "\(option.title) illustration")
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(Aero.title())
                        .foregroundStyle(Aero.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(option.caption)
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(selected ? Aero.accent : Aero.outline)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Aero.container))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Aero.accent, lineWidth: 1)
                    .opacity(selected ? 1 : 0)
            )
        }
        .buttonStyle(KineticPressStyle())
    }

    // Step 4 — notifications

    private var notificationsStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                    Text("Stay in the loop")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("Quiet by default, only what you ask for.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
            }
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s + 4) {
                        SectionHeader(title: "Notifications")
                        toggleRow("Task completions", isOn: $notifyTasks)
                        toggleRow("File processed", isOn: $notifyFiles)
                        toggleRow("Assistant updates", isOn: $notifyAssistants)
                        toggleRow("Product news", isOn: $notifyNews)
                    }
                }
            }
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(Aero.body())
            .foregroundStyle(Aero.text)
            .tint(Aero.accent)
    }

    // Step 5 — personalisation

    private var personalisationStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                    Text("Make it yours")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("A name and a colour, that's all it takes.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
            }
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s + 4) {
                        SectionHeader(title: "Your name")
                        TextField("What should GS call you?", text: $displayName)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                            .textContentType(.name)
                            .font(Aero.body())
                            .foregroundStyle(Aero.text)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Aero.container))
                            .overlay(Capsule().stroke(Aero.outline, lineWidth: 1))
                    }
                }
            }
            StaggerIn(index: 2) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s + 4) {
                        SectionHeader(title: "Accent")
                        HStack(spacing: Aero.Spacing.m) {
                            accentCircle(index: 0, color: Aero.accent, checkColor: Aero.onAccent)
                            accentCircle(index: 1, color: Aero.text, checkColor: Aero.background)
                            accentCircle(index: 2, color: Aero.accentDeep, checkColor: Aero.onAccent)
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private func accentCircle(index: Int, color: Color, checkColor: Color) -> some View {
        Button {
            GSHaptics.select()
            withAnimation(Aero.snappy) { accentChoice = index }
        } label: {
            ZStack {
                Circle().fill(color)
                if accentChoice == index {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(checkColor)
                }
            }
            .frame(width: 44, height: 44)
            .overlay(
                Circle().stroke(Aero.outline, lineWidth: accentChoice == index ? 2 : 1)
            )
        }
        .buttonStyle(KineticPressStyle())
    }

    // Step 6 — ready (the one aurora moment)

    private var readyStep: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.m) {
            onboardingOrb
            StaggerIn(index: 0) {
                VStack(alignment: .leading, spacing: Aero.Spacing.s) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Aero.container)
                            Capsule()
                                .fill(LinearGradient(colors: Aero.aurora, startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * readyProgress)
                        }
                    }
                    .frame(height: 8)
                    Text("Your smarter world is ready.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                }
                .onAppear { animateReady() }
            }
            StaggerIn(index: 1) {
                Text("You're all set, \(readyName).")
                    .font(Aero.headline())
                    .foregroundStyle(Aero.text)
            }
            StaggerIn(index: 2) {
                Button {
                    commit()
                } label: {
                    Text("Enter GS AI")
                        .font(Aero.title())
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                        .foregroundStyle(Aero.onAccent)
                }
                .buttonStyle(KineticPressStyle())
            }
        }
    }

    private var readyName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "friend" : trimmed
    }

    private func animateReady() {
        guard !readyAnimated else { return }
        readyAnimated = true
        withAnimation(motionReduced ? nil : .linear(duration: 1.2)) {
            readyProgress = 1
        }
    }

    /// Persist everything the wizard collected, then hand back to the host.
    ///
    /// Before this, the name typed on the personalisation step lived only in
    /// `@State` and fed the local "You're all set" line, so Home kept greeting
    /// that person as "there" even though they had just told the app their
    /// name — only the sign-up form wrote to AccountStore. Both stores are now
    /// written on every exit path, mirroring Android's `OnboardingProfileStore.save`.
    private func commit() {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            AccountStore.shared.setDisplayName(trimmedName)
        }
        OnboardingProfileStore.shared.save(
            interests: selectedInterests,
            capabilities: selectedCapabilities,
            responseStyle: responseStyle,
            personality: personality
        )
        onComplete()
    }

    // MARK: Bottom bar

    private var continueDisabled: Bool {
        switch step {
        case .interests: return selectedInterests.isEmpty
        case .capabilities: return selectedCapabilities.isEmpty
        default: return false
        }
    }

    private var continueBar: some View {
        Button {
            GSHaptics.tap()   // committed — the wizard advances
            guard let next = OnboardingStep(rawValue: step.rawValue + 1) else {
                commit()
                return
            }
            withAnimation(motionReduced ? nil : Aero.spring) { step = next }
        } label: {
            Text("Continue")
                .font(Aero.title())
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                .foregroundStyle(Aero.onAccent)
        }
        .buttonStyle(KineticPressStyle())
        .disabled(continueDisabled)
        .opacity(continueDisabled ? 0.4 : 1)
        .padding(.horizontal, Aero.Spacing.m)
        .padding(.vertical, Aero.Spacing.s)
    }
}

// MARK: - Staggered entrance (private per-file helper)

private struct StaggerIn<Content: View>: View {
    let index: Int
    @ViewBuilder var content: () -> Content

    @State private var appeared = false

    var body: some View {
        content()
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 16)
            .onAppear {
                withAnimation(Aero.spring.delay(Aero.stagger(index))) {
                    appeared = true
                }
            }
    }
}
