import SwiftUI

/// Archive shelf — live from `ConversationStore` (everything the user archived,
/// not a demo subset) with restore + delete affordances as native swipe
/// actions (Task 86-e) + context menu; the server PATCH is a best-effort echo
/// once the backend is reachable.
struct ArchivedChatsView: View {

    @ObservedObject private var store = ConversationStore.shared
    @State private var reloadToken = 0
    @State private var renameTarget: StoredConversation?
    @State private var renameDraft = ""
    @State private var deleteTarget: StoredConversation?

    /// Card-row insets (Task 86-e) — same shape as ChatsListView's.
    private var rowInsets: EdgeInsets {
        EdgeInsets(top: 4, leading: Aero.Spacing.m, bottom: 4, trailing: Aero.Spacing.m)
    }

    var body: some View {
        List {
            Text("Archived")
                .font(Aero.displayTitle())
                .foregroundStyle(Aero.text)
                .accessibilityAddTraits(.isHeader)
                .gsListRowChrome(EdgeInsets(
                    top: Aero.Spacing.s, leading: Aero.Spacing.m, bottom: 0, trailing: Aero.Spacing.m))
            Text("Archived chats stay searchable but leave your main list.")
                .font(Aero.caption())
                .foregroundStyle(Aero.textMuted)
                .gsListRowChrome(EdgeInsets(
                    top: Aero.Spacing.l, leading: Aero.Spacing.m, bottom: Aero.Spacing.l - 4, trailing: Aero.Spacing.m))

            if store.archivedConversations.isEmpty {
                EmptyStateView(
                    icon: "archivebox",
                    title: "Nothing archived",
                    message: "Conversations you archive will rest here until you bring them back."
                )
                .gsListRowChrome(rowInsets)
            } else {
                ForEach(store.archivedConversations) { conversation in
                    archiveRow(conversation)
                }
            }

            // Tail spacer reproduces the old LazyVStack bottom padding.
            Color.clear
                .frame(height: Aero.Spacing.xl - 4)
                .gsListRowChrome(EdgeInsets())
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .background(
            LinearGradient(colors: [Aero.secondaryBackground.opacity(0.72), Aero.background], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        )
        .onAppear { reloadToken += 1 }
        .gsDialog(isPresented: renameTarget != nil) {
            GsPromptDialog(
                title: "Rename chat",
                fieldLabel: "Chat name",
                initial: renameDraft,
                message: "Give this conversation a name you'll recognise.",
                placeholder: "Chat name",
                confirmLabel: "Rename",
                onConfirm: { name in
                    if let target = renameTarget {
                        store.rename(id: target.id, to: name)
                        syncSet(target.id, title: name)
                    }
                },
                onDismiss: { renameTarget = nil }
            )
        }
        .gsReflectiveMenuHost()
        .alert("Delete archived chat?", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        ), presenting: deleteTarget) { target in
            Button("Cancel", role: .cancel) { deleteTarget = nil }
            Button("Delete", role: .destructive) {
                store.delete(id: target.id)
                syncDelete(target.id)
                deleteTarget = nil
            }
        } message: { target in
            Text("Delete “\(gsConversationTitle(target.title))” and its messages?")
        }
    }

    /// One archived card as a native List row (Task 86-e): leading swipe
    /// restores, trailing swipe deletes — the same mutation paths as the
    /// inline buttons and the context menu (`restore` / `deleteRow`).
    private func archiveRow(_ conversation: StoredConversation) -> some View {
        AeroListRow(
            title: gsConversationTitle(conversation.title),
            subtitle: "Archived · \(Self.relativeTime(from: conversation.updatedAt))",
            leading: {
                Image(systemName: "archivebox")
                    .font(.system(size: 19))
                    .foregroundStyle(Aero.text)
                    .frame(width: 40, height: 40)
                    .gsCapsuleGlass(.cardLight)
            },
            trailing: {
                HStack(spacing: 10) {
                    Button {
                        restore(conversation)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Aero.accentStrong)
                            .frame(width: 44, height: 44)
                            .gsCapsuleGlass(.compactControl)
                            .contentShape(Circle())
                    }
                    .buttonStyle(KineticPressStyle())
                    .accessibilityLabel("Unarchive chat")
                    Button {
                        deleteRow(conversation)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Aero.danger)
                            .frame(width: 44, height: 44)
                            .gsCapsuleGlass(.compactControl)
                            .contentShape(Circle())
                    }
                    .buttonStyle(KineticPressStyle())
                    .accessibilityLabel("Delete chat")
                }
            }
        )
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                restore(conversation)
            } label: {
                Label("Unarchive", systemImage: "arrow.up.circle")
            }
            .tint(Aero.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deleteRow(conversation)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .gsReflectiveContextMenu {
            Button {
                restore(conversation)
            } label: {
                Label("Unarchive", systemImage: "arrow.up.circle")
            }
            Button {
                renameTarget = conversation
                renameDraft = conversation.title
            } label: {
                Label("Rename…", systemImage: "pencil")
            }
            Button(role: .destructive) {
                deleteRow(conversation)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .gsListRowChrome(rowInsets)
    }

    /// Shared by the inline trash button, the context menu and the swipe —
    /// one mutation path (the row's own buttons carry no haptic, unchanged).
    private func deleteRow(_ conversation: StoredConversation) {
        deleteTarget = conversation
    }

    private func restore(_ conversation: StoredConversation) {
        withAnimation(Aero.snappy) {
            store.setArchived(id: conversation.id, false)
        }
        syncSet(conversation.id, archived: false)
    }

    private func syncSet(_ id: String, archived: Bool? = nil, title: String? = nil) {
        guard !id.hasPrefix("demo-"), !id.hasPrefix("local-") else { return }
        Task { try? await APIClient.shared.updateConversation(id: id, archived: archived, title: title) }
    }

    private func syncDelete(_ id: String) {
        guard !id.hasPrefix("demo-"), !id.hasPrefix("local-") else { return }
        Task { try? await APIClient.shared.deleteConversation(id: id) }
    }

    /// ISO-8601 → "2h ago"-style relative label (graceful fallback to raw string).
    /// Shared cached formatters — was a fresh ISO8601DateFormatter +
    /// RelativeDateTimeFormatter PER ROW PER RENDER.
    private static func relativeTime(from iso: String) -> String {
        GSFormatters.relativeTime(from: iso)
    }
}
