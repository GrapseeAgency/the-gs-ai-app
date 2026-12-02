import SwiftUI

/// ONE NOTICE, ON ITS OWN PAGE — iOS twin of `NotificationDetailScreen.kt`.
///
/// The inbox opened a half-height `.sheet` holding a title and a paragraph.
/// A notice has a kind, a time, a full body and usually somewhere it wants to
/// take you; a detent cannot hold any of that, and it made the inbox the one
/// place where tapping a row did not push a page.
///
/// Opening this page is still what marks the notice read, because it is true:
/// you have now seen it. "Mark as unread" puts the dot back and leaves.
struct NotificationDetailView: View {

    let noticeID: Double
    var now: Date = Date()

    @ObservedObject private var inbox = GsNoticeInbox.shared
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss

    @State private var confirmDelete = false

    init(noticeID: Double, now: Date = Date()) {
        self.noticeID = noticeID
        self.now = now
    }

    private var notice: GsNoticeEntry? {
        inbox.entries.first { $0.id == noticeID }
    }

    var body: some View {
        Group {
            if let notice {
                page(notice)
            } else {
                missing
            }
        }
        .onAppear {
            if let notice, !notice.read { inbox.markRead(id: notice.id) }
        }
        .gsDialog(isPresented: confirmDelete) {
            GsDialog(
                title: "Delete this notification?",
                message: "It disappears from the inbox on this device. Nexly cannot send it again — the notice was a one-time message.",
                confirmLabel: "Delete",
                onConfirm: {
                    if let notice { inbox.delete(id: notice.id) }
                    dismiss()
                },
                onDismiss: { confirmDelete = false },
                destructive: true,
                glyph: "trash",
                tone: .rose)
        }
    }

    // MARK: Page

    private func page(_ notice: GsNoticeEntry) -> some View {
        let style = GsNoticeStyle.forKind(notice.kindId)
        let destination = NoticeDestination.forKind(notice.kindId)
        return GsSheetPage(
            title: "Notification",
            subtitle: "\(GsNoticeStyle.relative(notice.createdAt, now: now)) • \(style.label)",
            onBack: { dismiss() }
        ) {
            // ---- The notice itself -------------------------------------
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 11) {
                    GsWellTile(glyph: style.glyph, tone: style.tone, size: 38)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(notice.title)
                            .font(Aero.specFont(15, .semibold, relativeTo: .headline))
                            .foregroundStyle(Aero.text)
                            .fixedSize(horizontal: false, vertical: true)
                        let category = GsTagPill(text: style.label, tone: style.tone.ink)
                        let moment = Text(GsNoticeStyle.relative(notice.createdAt, now: now))
                            .font(Aero.specFont(10.5, .regular, relativeTo: .caption2))
                            .foregroundStyle(Aero.textTertiary)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) { category; moment }
                                .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 4) { category; moment }
                        }
                    }
                    Spacer(minLength: 0)
                }
                Spacer().frame(height: 12)
                Divider().overlay(Aero.outline.opacity(0.5))
                Spacer().frame(height: 12)
                Text(notice.body)
                    .font(Aero.specFont(13, .regular, relativeTo: .body))
                    .lineSpacing(5)
                    .foregroundStyle(Aero.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer().frame(height: 10)
                Text("Sent \(Self.absolute(notice.createdAt))")
                    .font(Aero.specFont(10.5, .regular, relativeTo: .caption2))
                    .foregroundStyle(Aero.textTertiary)
            }
            .padding(16)
            .gsSheetCard(corner: 20)

            // ---- Where it points ---------------------------------------
            GsSheetGroupHeader("Related", caption: "The screen this notice is about")
            GsSheetRow(
                title: destination.label,
                detail: destination.detail,
                action: { open(destination) }
            ) {
                GsWellTile(glyph: destination.glyph, tone: style.tone, size: 28)
            } trailing: {
                NexlyGlyph(name: "chevron-right", size: 12, color: Aero.textTertiary)
            }
            .gsSheetCard(corner: 20)

            // ---- What you can do ---------------------------------------
            GsSheetGroupHeader("This notice", caption: "Kept on this device only")
            VStack(spacing: 0) {
                GsSheetRow(
                    title: "Mark as unread",
                    detail: "Puts the dot back in the inbox",
                    action: {
                        inbox.markUnread(id: notice.id)
                        dismiss()
                    }
                ) {
                    GsWellTile(glyph: "bell", tone: .peach, size: 28)
                } trailing: {
                    NexlyGlyph(name: "chevron-right", size: 12, color: Aero.textTertiary)
                }
                Divider().overlay(Aero.outline.opacity(0.4)).padding(.leading, 12)
                GsSheetRow(
                    title: "Delete this notification",
                    detail: "Removes it from the inbox on this device",
                    action: { confirmDelete = true }
                ) {
                    GsWellTile(glyph: "trash", tone: .rose, size: 28)
                } trailing: {
                    NexlyGlyph(name: "chevron-right", size: 12, color: Aero.textTertiary)
                }
            }
            .gsSheetCard(corner: 20)

            Spacer().frame(height: 12)
            Text("Nexly writes a notice here only after it has actually told you something — a banner the device posted, or an event it recorded. It cannot contain a message you were never sent.")
                .font(Aero.specFont(10.5, .regular, relativeTo: .caption2))
                .lineSpacing(2)
                .foregroundStyle(Aero.textTertiary)
                .padding(.horizontal, 6)
        }
    }

    /// Follows a notice to the screen it is about. A section root replaces the
    /// stack (chats is a drawer section, not a page stacked on this one); every
    /// other destination is pushed, so Back returns to the notice.
    ///
    /// Before this existed the row was a chevron over `route: nil` for four of
    /// the five kinds — a control that promised a page and did nothing — and
    /// the one route that did exist ("Open your chats") called `dismiss()`,
    /// which closed the notice and left you in Notifications.
    private func open(_ destination: NoticeDestination) {
        guard let route = destination.route else { return }
        if destination.isSectionRoot {
            router.path = [route]
        } else {
            router.path.append(route)
        }
    }

    private var missing: some View {
        GsSheetPage(
            title: "Notification",
            subtitle: "This notice is no longer on this device",
            onBack: { dismiss() }
        ) {
            VStack(spacing: 10) {
                GsWellTile(glyph: "bell", tone: .blue, size: 40)
                Text("It was deleted, or the inbox rotated it out.")
                    .font(Aero.specFont(12, .regular, relativeTo: .footnote))
                    .foregroundStyle(Aero.textSecondary)
                Button("Back to notifications") { dismiss() }
                    .font(Aero.specFont(12, .medium, relativeTo: .footnote))
            }
            .frame(maxWidth: .infinity)
            .padding(18)
            .gsSheetCard(corner: 20)
        }
    }

    private static func absolute(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy, HH:mm"
        return f.string(from: date)
    }
}

/// Where a notice of this kind wants to take the reader.
private struct NoticeDestination {
    let label: String
    let detail: String
    let glyph: String
    /// Every kind this build can send has a real destination. The old struct
    /// allowed `nil` and still painted a chevron over it, which is the dead
    /// control this repo keeps deleting — and the one live route it did have
    /// just dismissed the page.
    let route: AeroRoute?
    /// True when the destination is a section root the drawer owns; the stack
    /// is replaced instead of pushed onto.
    let isSectionRoot: Bool

    static func forKind(_ kindId: String) -> NoticeDestination {
        switch kindId {
        case "messages":
            return .init(label: "Open your chats", detail: "The conversation this message was about",
                         glyph: "message-circle", route: .chats, isSectionRoot: true)
        case "account-activity":
            return .init(label: "Account & Security", detail: "Sessions, biometrics and the address on this install",
                         glyph: "user", route: .accountSecurity, isSectionRoot: false)
        case "product-updates", "ai-updates":
            return .init(label: "About Nexly", detail: "Version, build and what changed",
                         glyph: "sparkles", route: .settingsSection(.about), isSectionRoot: false)
        case "tips":
            return .init(label: "Help & Support", detail: "Guides for what this build can do",
                         glyph: "bulb", route: .helpSupport, isSectionRoot: false)
        default:
            return .init(label: "Notification settings", detail: "Choose what Nexly is allowed to tell you",
                         glyph: "bell", route: .notificationsAlerts, isSectionRoot: false)
        }
    }
}
