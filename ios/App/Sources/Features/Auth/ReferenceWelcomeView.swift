import SwiftUI

struct ReferenceWelcomeView: View {
    let onExplore: () -> Void
    let onSkip: () -> Void

    var body: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 480
            let artSize = min(168, max(0, viewport.size.width - 48), compact ? 100 : 168)
            ScrollView {
                VStack(spacing: compact ? 12 : Aero.Spacing.l) {
                    HStack {
                        Spacer()
                        Button(action: onSkip) {
                            Text("Skip")
                                .font(Aero.label())
                                .foregroundStyle(Aero.text)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 44)
                                .gsCapsuleGlass(.compactControl)
                        }
                        .buttonStyle(KineticPressStyle())
                    }
                    Label("Smarter digital assistant", systemImage: "wand.and.stars")
                        .font(Aero.label())
                        .foregroundStyle(Aero.text)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .gsCapsuleGlass(.inlineLabel)
                    AnimatedGsIllustration(imageName: "GSCompanionOrb", size: artSize,
                        breathDuration: 2.9, rotationDegrees: 1.1, lift: -2, startDelay: 0.12)
                        .accessibilityLabel("Nexly companion")
                    VStack(spacing: Aero.Spacing.s) {
                        Text("Your ideas.\nOur support.")
                            .font(Aero.display())
                            .foregroundStyle(Aero.text)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Plan, create, learn, and explore — with an AI that truly understands you.")
                            .font(Aero.body())
                            .foregroundStyle(Aero.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("A smarter tomorrow starts with a conversation.")
                        .font(Aero.label())
                        .foregroundStyle(Aero.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onExplore) {
                        Text("Explore now")
                            .font(Aero.button())
                            .foregroundStyle(Aero.onAccent)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Capsule().fill(Aero.accent))
                    }
                    .buttonStyle(KineticPressStyle())
                }
                .padding(Aero.Spacing.m)
                .frame(maxWidth: 600)
                .frame(minHeight: max(0, viewport.size.height), alignment: .center)
                .frame(maxWidth: .infinity)
            }
        }
        .background(LinearGradient(colors: [Color(red: 1, green: 0.70, blue: 0.43).opacity(0.30), Aero.background], startPoint: .topLeading, endPoint: .center).ignoresSafeArea())
    }
}
