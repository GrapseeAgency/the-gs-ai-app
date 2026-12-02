import SwiftUI

/// Auth — self-contained multi-step flow: welcome → sign in / sign up →
/// email verification → two-factor, plus password reset.
/// Standalone chrome (custom back circles); the host wires presentation,
/// so there are zero router references here.
struct AuthFlowView: View {
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsStore.shared
    private var motionReduced: Bool { reduceMotion || settings.animationReduced }

    private enum AuthStep {
        case welcome, signIn, signUp, verifyEmail, twoFactor, resetPassword, resetSent
    }

    // MARK: State

    @State private var step: AuthStep = .welcome

    // Shared account fields
    @State private var fullName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var rememberMe = true
    @State private var agreedToTerms = false

    // Verification codes
    @State private var emailCode = ""
    @State private var twoFactorCode = ""
    @FocusState private var emailCodeFocus: Bool
    @FocusState private var twoFactorFocus: Bool

    // Field focus chain (Return advances to the next field like a native form)
    @FocusState private var nameFocus: Bool
    @FocusState private var emailFocus: Bool
    @FocusState private var passwordFocus: Bool
    @FocusState private var resetFocus: Bool

    // Password reset
    @State private var resetEmail = ""

    // Backup code note
    @State private var showBackupNote = false

    /// Which committed form the current verification belongs to (UI rebuild
    /// Step 3): sign-up persists name + email, sign-in persists email only.
    /// Flipped at the moment each form commits, read at the flow's single
    /// success point.
    @State private var committedSignUp = false

    private let codeLength = 6

    var body: some View {
        ZStack {
            Aero.background.ignoresSafeArea()

            ZStack {
                switch step {
                case .welcome:
                    scrollingStep { welcomeStep }.transition(stepTransition)
                case .signIn:
                    signInStep.transition(stepTransition)
                case .signUp:
                    signUpStep.transition(stepTransition)
                case .verifyEmail:
                    scrollingStep { verifyEmailStep }.transition(stepTransition)
                case .twoFactor:
                    scrollingStep { twoFactorStep }.transition(stepTransition)
                case .resetPassword:
                    resetPasswordStep.transition(stepTransition)
                case .resetSent:
                    scrollingStep { resetSentStep }.transition(stepTransition)
                }
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .gsDialog(isPresented: showBackupNote) {
            GsDialog(
                title: "Use a backup code",
                message: "Backup codes are created in Settings → Security. Enter one here any time your authenticator is out of reach.",
                confirmLabel: "Got it",
                onConfirm: {},
                onDismiss: { showBackupNote = false },
                dismissLabel: nil,
                glyph: "key",
                tone: .lilac
            )
        }
        .onAppear { GSHaptics.prepare() }
    }

    // MARK: Step transition (asymmetric slide per spec)

    private var stepTransition: AnyTransition {
        if motionReduced { return .identity }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private func go(_ next: AuthStep) {
        showPassword = false
        withAnimation(motionReduced ? nil : Aero.spring) { step = next }
    }

    // MARK: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 0) {
            Spacer()

            StaggerIn(index: 0) {
                VStack(spacing: Aero.Spacing.xs) {
                    Text("GS AI")
                        .font(Aero.displayTitle())
                        .foregroundStyle(Aero.text)
                    Text("Calm, fast and private, your AI command centre.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }

            Spacer()

            StaggerIn(index: 1) {
                VStack(spacing: Aero.Spacing.s) {
                    valueRow("zap", "One AI for everything")
                    valueRow("lock.shield", "Your data stays yours")
                    valueRow("gauge", "Native speed, editorial craft")
                }
            }

            StaggerIn(index: 2) {
                VStack(spacing: Aero.Spacing.s) {
                    Button {
                        GSHaptics.tap()
                        go(.signUp)
                    } label: {
                        Text("Create account")
                            .font(Aero.title())
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                            .foregroundStyle(Aero.onAccent)
                    }
                    .buttonStyle(KineticPressStyle())

                    Button {
                        GSHaptics.tap()
                        go(.signIn)
                    } label: {
                        Text("Sign in")
                            .font(Aero.title())
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.container))
                            .foregroundStyle(Aero.text)
                    }
                    .buttonStyle(KineticPressStyle())

                    Text("By continuing you agree to our Terms and Privacy Policy.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.top, Aero.Spacing.xs)
                }
                .padding(.top, Aero.Spacing.l)
            }
        }
        .padding(.horizontal, Aero.Spacing.m)
        .padding(.bottom, Aero.Spacing.l)
    }

    private func valueRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: Aero.Spacing.m) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(Aero.accent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Aero.container))
            Text(text)
                .font(Aero.body())
                .foregroundStyle(Aero.text)
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.surface))
        .overlay(RoundedRectangle(cornerRadius: Aero.Radius.card).stroke(Aero.outline, lineWidth: 1))
    }

    // MARK: Sign in

    private var signInStep: some View {
        formStep(back: .welcome, title: "Welcome back", subtitle: "Sign in to pick up where you left off.") {
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s) {
                        capsuleField(
                            "Email", text: $email,
                            keyboard: .emailAddress,
                            contentType: .emailAddress,
                            focus: $emailFocus
                        ) {
                            emailFocus = false
                            passwordFocus = true
                        }
                        passwordField(focus: $passwordFocus) { commitSignIn() }
                        HStack(spacing: Aero.Spacing.s) {
                            Button("Forgot password?") {
                                resetEmail = email
                                go(.resetPassword)
                            }
                            .font(Aero.label())
                            .foregroundStyle(Aero.accent)
                            .buttonStyle(KineticPressStyle())
                            Spacer()
                            Toggle("Remember me", isOn: $rememberMe)
                                .font(Aero.label())
                                .toggleStyle(SwitchToggleStyle(tint: Aero.accent))
                        }
                    }
                }
            }
            StaggerIn(index: 2) {
                VStack(spacing: Aero.Spacing.m) {
                    Button {
                        commitSignIn()
                    } label: {
                        Text("Sign in")
                            .font(Aero.title())
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                            .foregroundStyle(Aero.onAccent)
                    }
                    .buttonStyle(KineticPressStyle())
                    .disabled(email.isEmpty || password.isEmpty)
                    .opacity(email.isEmpty || password.isEmpty ? 0.4 : 1)

                    // The owner's rule, made visible: only Grapsee Mail signs
                    // in. The Google / Apple / passkey buttons that used to sit
                    // here completed the session without an identity provider
                    // behind them — a claim of OAuth this build does not have.
                    Text("Grapsee Mail is the only way to sign in — there is no other provider.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: Sign up

    private var signUpStep: some View {
        formStep(back: .welcome, title: "Create your account", subtitle: "Two minutes now, one AI for everything after.") {
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s) {
                        capsuleField(
                            "Full name", text: $fullName,
                            contentType: .name,
                            focus: $nameFocus
                        ) {
                            nameFocus = false
                            emailFocus = true
                        }
                        capsuleField(
                            "Email", text: $email,
                            keyboard: .emailAddress,
                            contentType: .emailAddress,
                            focus: $emailFocus
                        ) {
                            emailFocus = false
                            passwordFocus = true
                        }
                        passwordField(new: true, focus: $passwordFocus) { commitSignUp() }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: Aero.Spacing.xs) {
                                ForEach(0..<3, id: \.self) { segment in
                                    Capsule()
                                        .fill(segment < passwordStrength ? AnyShapeStyle(Aero.accent) : AnyShapeStyle(Aero.container))
                                        .frame(height: 6)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            Text(strengthLabel)
                                .font(Aero.label())
                                .foregroundStyle(Aero.textMuted)
                        }
                        .animation(Aero.snappy, value: passwordStrength)
                        Toggle("I agree to the Terms and Privacy Policy", isOn: $agreedToTerms)
                            .font(Aero.caption())
                            .foregroundStyle(Aero.text)
                            .toggleStyle(SwitchToggleStyle(tint: Aero.accent))
                    }
                }
            }
            StaggerIn(index: 2) {
                Button {
                    commitSignUp()
                } label: {
                    Text("Create account")
                        .font(Aero.title())
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                        .foregroundStyle(Aero.onAccent)
                }
                .buttonStyle(KineticPressStyle())
                .disabled(!signUpReady)
                .opacity(signUpReady ? 1 : 0.4)
            }
        }
    }

    private var signUpReady: Bool {
        !fullName.trimmingCharacters(in: .whitespaces).isEmpty
            && !email.isEmpty
            && password.count >= 6
            && agreedToTerms
    }

    private func commitSignIn() {
        guard !email.isEmpty, !password.isEmpty else { return }
        GSHaptics.tap()   // committed — the sign-in attempt goes out
        passwordFocus = false
        committedSignUp = false
        go(.verifyEmail)
    }

    private func commitSignUp() {
        guard signUpReady else { return }
        GSHaptics.tap()
        passwordFocus = false
        committedSignUp = true
        go(.verifyEmail)
    }

    // MARK: Identity persistence (UI rebuild Step 3)

    /// The true success points of this flow are the two closures that call
    /// `onComplete()`: the two-factor verify (the last gate after EITHER
    /// committed form) and the social buttons. Persistence lives here — at
    /// the success point, not at form commit — so an abandoned verification
    /// never leaves a stored account behind.
    ///
    /// Sign-up persists BOTH the typed full name and the email. Sign-in
    /// persists the email only: a display name stored earlier (sign-up, or a
    /// previous session) must survive a sign-in, so the name is deliberately
    /// left untouched. The social path collects no identity fields and
    /// therefore persists nothing — nothing is invented.
    private func persistAccountIdentity() {
        if committedSignUp {
            AccountStore.shared.setDisplayName(fullName)
        }
        AccountStore.shared.setEmail(email)
    }

    private var passwordStrength: Int {
        if password.count >= 10 { return 3 }
        if password.count >= 6 { return 2 }
        if !password.isEmpty { return 1 }
        return 0
    }

    private var strengthLabel: String {
        switch passwordStrength {
        case 0: return "Password strength"
        case 1: return "Weak, keep going"
        case 2: return "Good, add symbols for extra strength"
        default: return "Strong password"
        }
    }

    // MARK: Verify email

    private var verifyEmailStep: some View {
        codeStep(
            back: .signIn,
            icon: "envelope.circle.fill",
            title: "Check your inbox",
            subtitle: "We sent a 6-digit code to \(email.isEmpty ? "your email" : email).",
            code: $emailCode,
            focus: $emailCodeFocus,
            buttonTitle: "Verify",
            footer: { resendFooter },
            onVerify: {
                GSHaptics.tap()
                go(.twoFactor)
            }
        )
    }

    private var resendFooter: some View {
        Button {
            GSHaptics.tap()
            emailCode = ""
            emailCodeFocus = true
        } label: {
            Text("Resend code")
                .font(Aero.label())
                .foregroundStyle(Aero.accent)
        }
        .buttonStyle(KineticPressStyle())
    }

    // MARK: Two-factor

    private var twoFactorStep: some View {
        codeStep(
            back: .verifyEmail,
            icon: "shield.fill",
            title: "Two-factor authentication",
            subtitle: "Enter the 6-digit code from your authenticator app.",
            code: $twoFactorCode,
            focus: $twoFactorFocus,
            buttonTitle: "Verify",
            footer: { backupFooter },
            onVerify: {
                GSHaptics.tap()
                // True success point — the session starts here. Persist the
                // committed form's identity (see persistAccountIdentity).
                persistAccountIdentity()
                onComplete()
            }
        )
    }

    private var backupFooter: some View {
        Button {
            showBackupNote = true
        } label: {
            Text("Use a backup code")
                .font(Aero.label())
                .foregroundStyle(Aero.textMuted)
        }
        .buttonStyle(KineticPressStyle())
    }

    // MARK: Password reset

    private var resetPasswordStep: some View {
        formStep(back: .signIn, title: "Reset password", subtitle: "We'll email you a secure link to choose a new password.") {
            StaggerIn(index: 1) {
                AeroCard {
                    VStack(alignment: .leading, spacing: Aero.Spacing.s) {
                        capsuleField(
                            "Email", text: $resetEmail,
                            keyboard: .emailAddress,
                            contentType: .emailAddress,
                            submit: .done,
                            focus: $resetFocus
                        ) {
                            guard !resetEmail.isEmpty else { return }
                            GSHaptics.tap()
                            resetFocus = false
                            go(.resetSent)
                        }
                    }
                }
            }
            StaggerIn(index: 2) {
                Button {
                    guard !resetEmail.isEmpty else { return }
                    GSHaptics.tap()
                    resetFocus = false
                    go(.resetSent)
                } label: {
                    Text("Send reset link")
                        .font(Aero.title())
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                        .foregroundStyle(Aero.onAccent)
                }
                .buttonStyle(KineticPressStyle())
                .disabled(resetEmail.isEmpty)
                .opacity(resetEmail.isEmpty ? 0.4 : 1)
            }
        }
    }

    private var resetSentStep: some View {
        VStack(spacing: 0) {
            HStack {
                backCircle(.signIn)
                Spacer()
            }
            .padding(.horizontal, Aero.Spacing.m)
            .padding(.top, Aero.Spacing.s)

            Spacer()

            VStack(spacing: Aero.Spacing.l) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Aero.accent)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Aero.accent.opacity(0.14)))

                VStack(spacing: Aero.Spacing.xs) {
                    Text("Reset link sent")
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                    Text("We emailed a secure link to \(resetEmail.isEmpty ? "your inbox" : resetEmail). It expires in 30 minutes.")
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .multilineTextAlignment(.center)
                }

                Button {
                    GSHaptics.tap()
                    go(.signIn)
                } label: {
                    Text("Back to sign in")
                        .font(Aero.title())
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.container))
                        .foregroundStyle(Aero.text)
                }
                .buttonStyle(KineticPressStyle())
            }
            .padding(.horizontal, Aero.Spacing.m)

            Spacer()
        }
        .transition(stepTransition)
    }

    // MARK: Step scaffolds

    // Short landscape, split windows and the number keyboard must not hide
    // the verification action. Use the live safe-area viewport, not UIScreen.
    private func scrollingStep<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let page = content()
        return GeometryReader { viewport in
            ScrollView {
                page
                    .frame(minHeight: max(0, viewport.size.height))
                    .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func formStep<Content: View>(
        back: AuthStep?,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                if let back {
                    backCircle(back)
                }
                Spacer()
            }
            .padding(.horizontal, Aero.Spacing.m)
            .padding(.top, Aero.Spacing.s)

            ScrollView {
                VStack(alignment: .leading, spacing: Aero.Spacing.m) {
                    VStack(alignment: .leading, spacing: Aero.Spacing.xs) {
                        Text(title)
                            .font(Aero.headline())
                            .foregroundStyle(Aero.text)
                        if let subtitle {
                            Text(subtitle)
                                .font(Aero.caption())
                                .foregroundStyle(Aero.textMuted)
                        }
                    }
                    content()
                }
                .padding(.horizontal, Aero.Spacing.m)
                .padding(.top, Aero.Spacing.m)
                .padding(.bottom, Aero.Spacing.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .transition(stepTransition)
    }

    private func codeStep<Footer: View>(
        back: AuthStep,
        icon: String,
        title: String,
        subtitle: String,
        code: Binding<String>,
        focus: FocusState<Bool>.Binding,
        buttonTitle: String,
        @ViewBuilder footer: () -> Footer,
        onVerify: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                backCircle(back)
                Spacer()
            }
            .padding(.horizontal, Aero.Spacing.m)
            .padding(.top, Aero.Spacing.s)

            Spacer()

            VStack(spacing: Aero.Spacing.l) {
                Image(systemName: icon)
                    .font(.system(size: 26))
                    .foregroundStyle(Aero.accent)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Aero.accent.opacity(0.14)))

                VStack(spacing: Aero.Spacing.xs) {
                    Text(title)
                        .font(Aero.headline())
                        .foregroundStyle(Aero.text)
                        .multilineTextAlignment(.center)
                    Text(subtitle)
                        .font(Aero.caption())
                        .foregroundStyle(Aero.textMuted)
                        .multilineTextAlignment(.center)
                }

                codeEntry(code: code, focus: focus)

                Button(action: onVerify) {
                    Text(buttonTitle)
                        .font(Aero.title())
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: Aero.Radius.card).fill(Aero.accent))
                        .foregroundStyle(Aero.onAccent)
                }
                .buttonStyle(KineticPressStyle())
                .disabled(code.wrappedValue.count != codeLength)
                .opacity(code.wrappedValue.count == codeLength ? 1 : 0.4)

                footer()
            }
            .padding(.horizontal, Aero.Spacing.m)

            Spacer()
        }
        .transition(stepTransition)
    }

    // MARK: Code entry (one invisible field over six visual cells)

    private func codeEntry(code: Binding<String>, focus: FocusState<Bool>.Binding) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<codeLength, id: \.self) { index in
                codeCell(index: index, code: code.wrappedValue)
            }
        }
        .frame(maxWidth: 330)
        .overlay {
            TextField("", text: code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused(focus)
                // The number pad has no return key — the shared Done bar is
                // the only way to put the keyboard away (Task 85-e I6).
                .gsKeyboardDoneBar()
                .font(.system(size: 1))
                .opacity(0.02)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .accessibilityLabel("6-digit verification code")
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = true }
        .onChange(of: code.wrappedValue) { newValue in
            let digits = newValue.filter { $0.isNumber }
            if digits != newValue || digits.count > codeLength {
                code.wrappedValue = String(digits.prefix(codeLength))
            }
        }
    }

    private func codeCell(index: Int, code: String) -> some View {
        let chars = Array(code)
        let digit = index < chars.count ? String(chars[index]) : ""
        let isActive = index == chars.count && chars.count < codeLength
        return Text(digit)
            .font(Aero.responsive(22, .semibold, relativeTo: .title2, design: .monospaced))
            .foregroundStyle(Aero.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 52)
            .accessibilityHidden(true)
            .background(RoundedRectangle(cornerRadius: 12).fill(Aero.container))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isActive ? Aero.accent : Aero.outline, lineWidth: 1)
            )
    }

    // MARK: - Optional focus binding (the Return-key focus chain)

/// Applies a FocusState binding when one is provided; a no-op otherwise, so
/// field helpers stay call-site flexible without overload explosion.
private struct OptionalFocus: ViewModifier {
    var binding: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding)
        } else {
            content
        }
    }
}

// MARK: Field helpers (capsule style, the app's one input grammar)

    private func capsuleField(
        _ placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        contentType: UITextContentType? = nil,
        submit: SubmitLabel = .next,
        focus: FocusState<Bool>.Binding? = nil,
        onSubmit: @escaping () -> Void = {}
    ) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : nil)
            .autocorrectionDisabled()
            .textContentType(contentType)
            .submitLabel(submit)
            .onSubmit(onSubmit)
            // The Return-key chain only works when the state the onSubmit
            // handlers drive is actually bound to the field.
            .modifier(OptionalFocus(binding: focus))
            .font(Aero.body())
            .foregroundStyle(Aero.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Capsule().fill(Aero.container))
            .overlay(Capsule().stroke(Aero.outline, lineWidth: 1))
    }

    private func passwordField(
        new: Bool = false,
        focus: FocusState<Bool>.Binding? = nil,
        onSubmit: @escaping () -> Void = {}
    ) -> some View {
        HStack(spacing: Aero.Spacing.s) {
            Group {
                if showPassword {
                    TextField("Password", text: $password)
                } else {
                    SecureField("Password", text: $password)
                }
            }
            .font(Aero.body())
            .foregroundStyle(Aero.text)
            .textContentType(new ? .newPassword : .password)
            .submitLabel(.done)
            .onSubmit(onSubmit)
            .modifier(OptionalFocus(binding: focus))

            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.system(size: 14))
                    .foregroundStyle(Aero.textMuted)
            }
            .buttonStyle(KineticPressStyle())
            .accessibilityLabel(showPassword ? "Hide password" : "Show password")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Capsule().fill(Aero.container))
        .overlay(Capsule().stroke(Aero.outline, lineWidth: 1))
    }

    private func dividerCaption(_ text: String) -> some View {
        HStack(spacing: Aero.Spacing.s) {
            Rectangle().fill(Aero.outline).frame(height: 1)
            Text(text)
                .font(Aero.caption())
                .foregroundStyle(Aero.textMuted)
            Rectangle().fill(Aero.outline).frame(height: 1)
        }
    }

    private func backCircle(_ target: AuthStep) -> some View {
        Button {
            go(target)
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Aero.text)
                .frame(width: 44, height: 44)
                .gsCapsuleGlass(.compactControl)
                .contentShape(Circle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel("Back")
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
