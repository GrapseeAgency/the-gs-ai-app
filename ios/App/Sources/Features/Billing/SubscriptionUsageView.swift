import DistortionWavesKit
import SwiftUI

/// Subscription & Usage — docs/reference/pending/subscription-usage.png.
///
/// The sheet's groups, wells, gradient hero, artwork, progress bars and closing
/// card are reproduced in its order and at its own scale. The numbers are not:
/// every counter comes from `GSUsageMeter`, which counts real rows in this
/// device's store, and the plan facts come from `PlanStore` — including the
/// $12.99/month the owner confirmed. The mock's $19.99 is placeholder art and
/// is not drawn.
///
/// WHAT IS TRUTHFUL-ABSENT
/// There is no payment processor in this build: no card, no invoice, no
/// purchase path. The "Visa •••• 4242" the sheet draws exists nowhere in this
/// codebase, so Payment Method and Billing History keep their slots and state
/// the reality: no method is stored, no invoice can exist, and no chevron
/// promises a page that would be empty.
///
/// The "Go Pro" card keeps its gradient and its button, but there is only one
/// plan: the copy says so rather than advertising tiers that do not exist.
struct SubscriptionUsageView: View {

    @ObservedObject private var plan = PlanStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var planLabelWidth: CGFloat = 148

    @State private var usage = GSUsageMeter.unknown
    @State private var usageDetail: UsageRowKind?
    @State private var isShowingBilling = false
    @State private var managePlanFrame = CGRect.zero
    @State private var viewPlanFrame = CGRect.zero
    @State private var billingWaveSource = CGRect.zero
    @State private var billingWaveFocus: CGPoint?

    private static let billingWaveCoordinateSpace = "subscription-usage-billing-wave"

    private enum UsageRowKind: String, Identifiable {
        case messages, images, uploads, reasoning
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if settings.animationReduced {
                // SwiftUI's system Reduce Motion environment is read-only.
                // Honor the app preference by bypassing the wave, not writing
                // to an inaccessible environment key.
                if isShowingBilling {
                    BillingView(onBack: { closeBillingWave() }, onOpenSubscription: { closeBillingWave() })
                        .background(Aero.background.ignoresSafeArea())
                } else {
                    subscriptionPage.background(Aero.background.ignoresSafeArea())
                }
            } else {
                DistortionWave(
                    isRevealed: isShowingBilling,
                    source: billingWaveSource,
                    focus: billingWaveFocus,
                    style: billingWaveStyle
                ) {
                    subscriptionPage.background(Aero.background.ignoresSafeArea())
                } revealed: {
                    BillingView(onBack: { closeBillingWave() }, onOpenSubscription: { closeBillingWave() })
                        .background(Aero.background.ignoresSafeArea())
                }
            }
        }
        .coordinateSpace(name: Self.billingWaveCoordinateSpace)
    }

    private var subscriptionPage: some View {
        GsSheetPage(
            title: "Subscription & Usage",
            subtitle: "Your plan, usage, and billing details",
            onBack: { dismiss() }
        ) {
            hero

            GsSheetGroupHeader("Plan Details", caption: "Current plan information")
            GsGroupCard {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        GsFactRow(label: "Plan Name", value: plan.planName)
                        GsFactRow(label: "Billing Cycle", value: plan.cycleLabel)
                        GsFactRow(label: "Next Billing Date", value: nextBillingLabel)
                        GsFactRow(label: "Price", value: plan.priceLabel)
                    }
                    GsArtwork(art: .clarity, size: 76, label: "Plan artwork")
                        .opacity(0.55)
                        .offset(x: 12, y: 2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            }

            GsSheetGroupHeader("Usage Overview", caption: "Your current month's usage")
            GsGroupCard {
                usageRow(
                    .messages, "Messages", "AI conversations",
                    "message-circle", .lilac, usage.messages, PlanStore.limitMessages)
                divider
                usageRow(
                    .images, "Images", "Not metered in this build",
                    "photo", .rose, -1, PlanStore.limitImages)
                divider
                usageRow(
                    .uploads, "File Uploads", "Documents, files, and more",
                    "upload", .mint, usage.uploads, PlanStore.limitUploads)
                divider
                usageRow(
                    .reasoning, "Advanced Reasoning", "Not metered per message in this build",
                    "brain", .blue, -1, PlanStore.limitReasoning)
            }

            GsSheetGroupHeader("Billing & Payment", caption: "Manage your payment method")
            GsGroupCard {
                GsSheetRow(
                    title: "Payment Method",
                    detail: "No card is stored — this build has no payment processor",
                    action: nil
                ) {
                    GsWellTile(glyph: "credit-card", tone: .blue, size: 34)
                } trailing: {
                    GsTagPill(text: "Not set", tone: Aero.textSecondary)
                }
                divider
                GsSheetRow(
                    title: "Billing History",
                    detail: "No invoices — none can be issued in this build",
                    action: nil
                ) {
                    GsWellTile(glyph: "receipt", tone: .peach, size: 34)
                } trailing: {
                    EmptyView()
                }
            }

            GsSheetGroupHeader("Upgrade Options", caption: "Your plan")
            GsHeroCard(quiet: true) {
                GsMeasuredTrailingRow(minimumLabelWidth: planLabelWidth) {
                    HStack(spacing: 11) {
                    GsWellTile(glyph: "sparkles", tone: .lilac, size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Nexly Pro — everything included")
                            .font(Aero.specFont(11, .semibold, relativeTo: .caption))
                            .foregroundStyle(Aero.text)
                        Text("One plan, $12.99/month: more usage, advanced models, exclusive features and priority support.")
                            .font(Aero.specFont(8.5, .regular, relativeTo: .caption2))
                            .foregroundStyle(Aero.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    }
                    planButton(label: "View Plan", sourceFrame: $viewPlanFrame)
                }
            }

            Spacer().frame(height: 14)
            Button {
                router.path.append(.helpSupport)
            } label: {
                HStack(spacing: 10) {
                    GsWellTile(glyph: "crown", tone: .peach, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Need help?")
                            .font(GsSheetType.rowTitle())
                            .foregroundStyle(Aero.text)
                        Text("Our support team is here to assist you with any billing or plan questions.")
                            .font(GsSheetType.rowDetail())
                            .foregroundStyle(Aero.textTertiary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    GsSheetChevron()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Aero.glassSurface.opacity(0.55))
                )
                .gsArgentComponentBorder(RoundedRectangle(cornerRadius: 20), fallback: Color.white.opacity(0.55))
            }
            .buttonStyle(KineticPressStyle())
        }
        .task {
            // The meter reads ConversationStore (main-actor); hop explicitly
            // so this compiles under actor isolation rather than relying on
            // the task's inherited context.
            let measured = await MainActor.run { GSUsageMeter.read() }
            await MainActor.run { usage = measured }
        }
        .gsDialog(isPresented: usageDetail != nil) {
            usageSheet(usageDetail ?? .messages)
        }
    }

    // MARK: Hero

    private var hero: some View {
        GsHeroCard {
            GsMeasuredTrailingRow(minimumLabelWidth: planLabelWidth) {
                HStack(spacing: 12) {
                GsWellTile(glyph: "crown", tone: .peach, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(plan.planName)
                            .font(Aero.specFont(12, .semibold, relativeTo: .caption))
                            .foregroundStyle(Aero.text)
                        if plan.isActive {
                            GsTagPill(text: "Active", tone: GsWellTone.mint.ink)
                        } else {
                            GsTagPill(text: "Not activated", tone: Aero.textSecondary)
                        }
                    }
                    Text("Unlock more limits, advanced models, and premium features.")
                        .font(Aero.specFont(8.5, .regular, relativeTo: .caption2))
                        .foregroundStyle(Aero.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                }
                planButton(label: "Manage Plan", sourceFrame: $managePlanFrame)
            }
        }
    }

    // MARK: Usage rows

    private func usageRow(
        _ kind: UsageRowKind,
        _ title: String,
        _ detail: String,
        _ glyph: String,
        _ tone: GsWellTone,
        _ used: Int,
        _ limit: Int
    ) -> some View {
        VStack(spacing: 7) {
            HStack(spacing: 11) {
                GsWellTile(glyph: glyph, tone: tone, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(GsSheetType.rowTitle())
                        .foregroundStyle(Aero.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(GsSheetType.rowDetail())
                        .foregroundStyle(Aero.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(used < 0 ? "—" : "\(used) / \(grouped(limit))")
                        .font(GsSheetType.rowValue())
                        .foregroundStyle(Aero.textSecondary)
                        .padding(.top, 3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button {
                    usageDetail = kind
                } label: {
                    GsSheetChevron().frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) details")
            }
            GsProgressBar(
                fraction: used < 0 || limit <= 0 ? nil : Double(used) / Double(limit),
                tone: tone.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func usageSheet(_ kind: UsageRowKind) -> some View {
        let facts: [(String, String)]
        switch kind {
        case .messages:
            facts = [
                ("This month", "\(max(0, usage.messages)) messages"),
                ("Allowance", grouped(PlanStore.limitMessages)),
                ("Source", "User turns in this device's conversation store"),
                ("Enforced", "No — the allowance is displayed, not enforced"),
            ]
        case .uploads:
            facts = [
                ("This month", "\(max(0, usage.uploads)) messages with attachments"),
                ("Allowance", grouped(PlanStore.limitUploads)),
                ("Source", "User turns carrying at least one attachment"),
                ("Enforced", "No — the allowance is displayed, not enforced"),
            ]
        case .images:
            facts = [
                ("This month", "—"),
                ("Allowance", grouped(PlanStore.limitImages)),
                ("Why", "Image generation is not part of this build"),
            ]
        case .reasoning:
            facts = [
                ("This month", "—"),
                ("Allowance", grouped(PlanStore.limitReasoning)),
                ("Why", "Effort is stored per conversation, not counted per message"),
            ]
        }
        return GsFactDialog(
            title: kind.rawValue.capitalized,
            facts: facts,
            glyph: "chart-bar",
            tone: .peach,
            footnote: "Counted from this device's own store, not from a server report.",
            onDismiss: { usageDetail = nil })
    }

    // MARK: Plan transition

    /// A full-screen page opens from the plan button that was touched. The
    /// colorful vertical preset is tuned for a button source; this route fills
    /// the screen, so its edge radius is zero. No payment is simulated here:
    /// this build's existing plan action opens billing details only.
    private var billingWaveStyle: DistortionWaveStyle {
        var style = DistortionWaveStyle.vertical
        style.cornerRadius = 0
        style.palette = .colorful
        return style
    }

    private func planButton(label: String, sourceFrame: Binding<CGRect>) -> some View {
        GsSheetPillButton(label: label) {
            openBilling(from: sourceFrame.wrappedValue)
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(Self.billingWaveCoordinateSpace))
        } action: { frame in
            sourceFrame.wrappedValue = frame
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.billingWaveCoordinateSpace))
                .onChanged { billingWaveFocus = $0.startLocation }
        )
    }

    private func openBilling(from source: CGRect) {
        billingWaveSource = source
        if source.isEmpty {
            billingWaveFocus = nil
        } else if billingWaveFocus.map(source.contains) != true {
            // If VoiceOver or another non-spatial activation opened the
            // button, its centre is the honest focus point.
            billingWaveFocus = CGPoint(x: source.midX, y: source.midY)
        }
        isShowingBilling = true
    }

    private func closeBillingWave() {
        isShowingBilling = false
    }

    // MARK: Helpers

    private var divider: some View {
        Rectangle()
            .fill(Aero.divider.opacity(0.85))
            .frame(height: 1.0 / 3.0)
            .padding(.leading, 50)
            .padding(.trailing, 12)
    }

    private var nextBillingLabel: String {
        guard let date = plan.nextBillingDate() else { return "—" }
        return GSFormatters.dayTitle.string(from: date)
    }

    private func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
