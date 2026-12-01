import SwiftUI

/// Chats hub — `ConversationStore` is the source of truth (JSON-persisted,
/// offline-first); a native pull-to-refresh best-effort syncs server rows on
/// top. Real rows only (Phase 2): an empty store renders the honest empty
/// state, never samples. Rows are a real `List` (Task 86-e) carrying the
/// benchmark action set (pin / archive / delete) as native swipe actions +
/// context menu, mirroring the Android drawer.
struct ChatsListView: View {

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case pinned = "Pinned"
        var id: String { rawValue }
    }

    private struct ConversationRow: Identifiable {
        let id: String
        let title: String
        let preview: String
        let time: String
        var pinned: Bool = false
    }

    @ObservedObject private var store = ConversationStore.shared
    /// Programmatic navigation — inside the List, rows are plain Buttons
    /// appending to the shared `Router` path (a NavigationLink in a List row
    /// would render the system chevron and change the row look).
    @EnvironmentObject private var router: Router

    @State private var filter: Filter = .all
    @State private var isLoading = false
    @State private var isOffline = false
    @State private var reloadToken = 0
    @State private var renameTarget: StoredConversation?
    @State private var renameDraft = ""
    /// Reference multi-select: a set of ids, entered from the row's menu.
    @State private var selection: Set<String> = []
    @State private var confirmBulkDelete = false
    private var selecting: Bool { !selection.isEmpty }

    /// Card-row insets (Task 86-e): horizontal margins reproduce the
    /// LazyVStack's `.padding(.horizontal, Aero.Spacing.m)`; the 4pt top/bottom
    /// pairs give consecutive cards their original `Aero.Spacing.s` (8pt) gap.
    private var rowInsets: EdgeInsets {
        EdgeInsets(top: 4, leading: Aero.Spacing.m, bottom: 4, trailing: Aero.Spacing.m)
    }

    var body: some View {
        List {
            // Lead block — header + offline banner share one row so a hidden
            // banner leaves no phantom gap (matches the LazyVStack layout).
            VStack(alignment: .leading, spacing: Aero.Spacing.l) {
                header
                OfflineBanner(isVisible: isOffline)
            }
            .gsListRowChrome(EdgeInsets(
                top: Aero.Spacing.s, leading: Aero.Spacing.m, bottom: 0, trailing: Aero.Spacing.m))

            if selecting {
                selectionBar
                    .gsListRowChrome(EdgeInsets(
                        top: Aero.Spacing.s, leading: Aero.Spacing.m, bottom: 0, trailing: Aero.Spacing.m))
            }

            quickAccess
                .gsListRowChrome(EdgeInsets(
                    top: Aero.Spacing.l, leading: Aero.Spacing.m, bottom: 0, trailing: Aero.Spacing.m))

            filterChips
                .gsListRowChrome(EdgeInsets(
                    top: Aero.Spacing.l, leading: Aero.Spacing.m, bottom: 0, trailing: Aero.Spacing.m))

            SectionHeader(title: "Recent", actionTitle: isLoading ? "Syncing…" : nil)
                .gsListRowChrome(EdgeInsets(
                    top: Aero.Spacing.l, leading: Aero.Spacing.m, bottom: 4, trailing: Aero.Spacing.m))

            if isLoading && rows.isEmpty {
                VStack(spacing: Aero.Spacing.s) {
                    SkeletonBlock(height: 64)
                    SkeletonBlock(height: 64)
                    SkeletonBlock(height: 64)
                }
                .gsListRowChrome(rowInsets)
            } else if filtered.isEmpty {
                EmptyStateView(
                    icon: "tray",
                    title: emptyTitle,
                    message: emptyMessage
                )
                .gsListRowChrome(rowInsets)
            } else {
                ForEach(filtered) { row in
                    conversationRow(row)
                }
            }

            // Tail spacer reproduces the old LazyVStack bottom padding (the
            // last row already carries a 4pt bottom inset).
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
        .task(id: reloadToken) { await load() }
        .refreshable { await load() }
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
                        sync(target.id, title: name)
                    }
                },
                onDismiss: { renameTarget = nil }
            )
        }
        .gsReflectiveMenuHost()
    }

    // MARK: Live data

    /// ISO-8601 → "2h ago"-style relative label (graceful fallback to raw string).
    /// Shared cached formatters — a fresh ISO8601DateFormatter +
    /// RelativeDateTimeFormatter PER ROW PER RENDER was O(rows) locale-heavy
    /// allocations on every body pass.
    private static func relativeTime(from iso: String) -> String {
        GSFormatters.relativeTime(from: iso)
    }

    /// Best-effort server merge: remote rows upserted on top of the local
    /// store (server flags win for server-owned rows; local-only rows stay).
    /// Deep-perf pass 80-b: the page lands in ONE published write — per-row
    /// upserts invalidated the whole list once per row (O(rows²) row rebuilds
    /// with preview + relative-label work in every pass).
    private func load() async {
        isLoading = true
        defer { isLoading = false }
        // The merge now lives in the store, because the drawer needs it too: a
        // server-side auto-title could not reach the sidebar while the only
        // caller of this path was the inbox.
        isOffline = !(await store.syncFromServer(limit: 30))
    }

    private func sync(_ id: String, pinned: Bool? = nil, archived: Bool? = nil, title: String? = nil) {
        guard !id.hasPrefix("demo-"), !id.hasPrefix("local-") else { return }
        Task {
            try? await APIClient.shared.updateConversation(id: id, pinned: pinned, archived: archived, title: title)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            Text("Chats")
                .font(Aero.displayTitle())
                .foregroundStyle(Aero.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            // Buttons appending to the shared Router path — identical
            // navigation to NavigationLink(value:) without the chevron a
            // List row adds to links (Task 86-e).
            Button {
                router.path.append(.chatSearch)
            } label: {
                GsIconView(GsIcons.search, size: 20, color: Aero.text)
                    .frame(width: 44, height: 44)
                    .gsCapsuleGlass(.compactControl)
                    .contentShape(Circle())
            }
            .buttonStyle(KineticPressStyle())
            .accessibilityLabel("Search chats")
            Button {
                router.path.append(.chat(nil))
            } label: {
                GsIconView(GsIcons.plus, size: 22, color: Aero.accentStrong)
                    .frame(width: 44, height: 44)
                    .gsCapsuleGlass(.compactControl)
                    .contentShape(Circle())
            }
            .buttonStyle(KineticPressStyle())
            .accessibilityLabel("New chat")
        }
    }

    // MARK: Quick access

    /// Archive only (Phase 2 honesty purge): the Folders and Shared cards
    /// led to fabricated screens and are gone — their views and routes are
    /// deleted. Archive is real and stays.
    private var quickAccess: some View {
        VStack(alignment: .leading, spacing: Aero.Spacing.s) {
            SectionHeader(title: "Quick access")
            HStack(spacing: Aero.Spacing.s) {
                quickCard("Archived", icon: GsIcons.archive, route: .chatArchive)
            }
        }
    }

    /// The icon is a catalogue geometry, not an SF Symbol name: a caller that
    /// asked for a name the family does not carry used to render a system glyph
    /// silently. `GsIconPaths` cannot be wrong — the compiler checks it.
    private func quickCard(_ title: String, icon: GsIconPaths, route: AeroRoute) -> some View {
        AeroCard {
            // Router-path append, not NavigationLink — a List row renders the
            // system chevron on links (Task 86-e).
            Button {
                router.path.append(route)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    GsIconView(icon, size: 16, color: Aero.accent)
                    Text(title)
                        .font(Aero.label())
                        .foregroundStyle(Aero.text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(KineticPressStyle())
        }
    }

    // MARK: Filter chips

    private var filterChips: some View {
        HStack(spacing: Aero.Spacing.s) {
            ForEach(Filter.allCases) { candidate in
                AeroChip(text: candidate.rawValue, selected: filter == candidate) {
                    // Inline state flip inside a persistent chip set — the
                    // selection tick, not a full impact (Task 85-e I10).
                    GSHaptics.select()
                    withAnimation(Aero.snappy) { filter = candidate }
                }
            }
            Spacer()
        }
    }

    // MARK: Conversation list

    /// The real store rows — no sample fallback: an empty inbox is rendered
    /// as the honest empty state below (Phase 2).
    private var rows: [ConversationRow] {
        store.activeConversations.map { conversation in
            // O(1) preview from the store's maintained last-message index —
            // messages(for:) here meant a full filter+sort PER ROW every render.
            let last = store.lastMessage(for: conversation.id)
            let speaker = last?.role == "user" ? "You" : "GS"
            let body = last?.content.replacingOccurrences(of: "\n", with: " ") ?? "Synced with GS"
            let preview = body.count > 42 ? String(body.prefix(42)) + "…" : body
            return ConversationRow(
                id: conversation.id,
                title: gsConversationTitle(conversation.title),
                preview: "\(speaker): \(preview)",
                time: Self.relativeTime(from: conversation.updatedAt),
                pinned: conversation.pinned)
        }
    }

    private var filtered: [ConversationRow] {
        rows.filter { row in
            switch filter {
            case .all: return true
            case .pinned: return row.pinned
            }
        }
    }

    /// Per-filter empty copy mirrors the Android hub exactly.
    private var emptyTitle: String {
        switch filter {
        case .all: return "No conversations yet"
        case .pinned: return "Nothing pinned yet"
        }
    }

    private var emptyMessage: String {
        switch filter {
        case .all: return "Start a chat with the + button and it will show up here."
        case .pinned: return "Pin a chat from its context menu and it will live here."
        }
    }

    /// One conversation card as a native List row (Task 86-e): the default row
    /// button style gives iOS's own tap highlight (the KineticPressStyle scale
    /// is gone on this surface only), and the benchmark action set (pin /
    /// archive / delete) rides the leading/trailing swipes — the same store
    /// mutations + haptics as the context menu, through the shared action
    /// funcs below.
    private func conversationRow(_ row: ConversationRow) -> some View {
        Button {
            if selecting {
                toggleSelection(row.id)
            } else {
                router.path.append(.chat(row.id))
            }
        } label: {
            AeroListRow(
                title: row.title,
                subtitle: "\(row.preview) · \(row.time)",
                leading: {
                    GsIconView(GsIcons.messageCircle, size: 19, color: Aero.accentStrong)
                        .frame(width: 40, height: 40)
                        .gsCapsuleGlass(.cardLight)
                },
                trailing: {
                    if selecting {
                        // Android draws this mark as a FILLED disc with the
                        // family's own Check inside (ChatsScreen's selection Box),
                        // and SF's `checkmark.circle.fill` drew the same picture.
                        // `circleCheck` would not: it is a stroked ring, so the
                        // selected row would read as an outline on both phones.
                        // Same construction as Android — disc from the shape, tick
                        // from the family.
                        if selection.contains(row.id) {
                            GsIconView(GsIcons.check, size: 18, color: Aero.onAccent)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Aero.accent))
                        } else {
                            Color.clear.frame(width: 28, height: 28)
                                .gsCapsuleGlass(.compactControl)
                        }
                    } else if row.pinned {
                        GsIconView(GsIcons.star, size: 13, color: Aero.accent)
                    }
                }
            )
        }
        .accessibilityAddTraits(selection.contains(row.id) ? .isSelected : [])
        .gsReflectiveContextMenu(button: true) {
            Button {
                selection.insert(row.id)
                GSHaptics.select()
            } label: {
                GsMenuLabel("Select", icon: GsIcons.circleCheck)
            }
            Button {
                togglePin(row)
            } label: {
                GsMenuLabel(row.pinned ? "Unpin" : "Pin to top", icon: GsIcons.pin)
            }
            Button {
                startRename(row)
            } label: {
                GsMenuLabel("Rename…", icon: GsIcons.squarePen)
            }
            Button {
                archiveRow(row)
            } label: {
                GsMenuLabel("Archive", icon: GsIcons.archive)
            }
            Button(role: .destructive) {
                deleteRow(row)
            } label: {
                GsMenuLabel("Delete", icon: GsIcons.trash2)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                togglePin(row)
            } label: {
                GsMenuLabel(row.pinned ? "Unpin" : "Pin", icon: GsIcons.pin)
            }
            .tint(Aero.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteRow(row)
            } label: {
                GsMenuLabel("Delete", icon: GsIcons.trash2)
            }
            Button {
                archiveRow(row)
            } label: {
                GsMenuLabel("Archive", icon: GsIcons.archive)
            }
            .tint(Aero.accent)
        }
        .gsListRowChrome(rowInsets)
    }

    // MARK: Row actions (context menu + swipe share these exact paths)

    // MARK: - Multi-select

    private var selectionBar: some View {
        AeroCard {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    selectionStatus.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 6)
                    selectionActions
                }
                VStack(alignment: .leading, spacing: 6) {
                    selectionStatus
                    selectionActions.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }

    private var selectionStatus: some View {
        HStack(spacing: 6) {
            selectionAction(GsIcons.x, "Exit selection") { selection.removeAll() }
            Text("\(selection.count) selected")
                .font(Aero.label())
                .foregroundStyle(Aero.text)
        }
    }

    private var selectionActions: some View {
        HStack(spacing: 4) {
            selectionAction(GsIcons.star, "Pin selected") { applyToSelection { id in
                store.setPinned(id: id, true)
                sync(id, pinned: true)
            } }
            selectionAction(GsIcons.archive, "Archive selected") { applyToSelection { id in
                store.setArchived(id: id, true)
                sync(id, archived: true)
            } }
            selectionAction(GsIcons.trash2, "Delete selected", destructive: true) {
                confirmBulkDelete = true
            }
        }
        .alert("Delete selected chats?", isPresented: $confirmBulkDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                applyToSelection { id in
                    store.delete(id: id)
                    syncDelete(id)
                }
            }
        } message: {
            Text("The selected conversations and their messages will be removed.")
        }
    }

    private func selectionAction(
        _ icon: GsIconPaths,
        _ label: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            GsIconView(icon, size: 20, color: destructive ? Aero.danger : Aero.text)
                .frame(width: 44, height: 44)
                .gsCapsuleGlass(.compactControl)
                .contentShape(Circle())
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel(label)
    }

    private func toggleSelection(_ id: String) {
        if selection.contains(id) {
            selection.remove(id)
        } else {
            selection.insert(id)
        }
    }

    /// Runs a bulk mutation off the selection, then clears it. The list is
    /// driven by the store's @Published arrays, so no manual reload is needed.
    private func applyToSelection(_ mutation: (String) -> Void) {
        let ids = selection
        selection.removeAll()
        ids.forEach(mutation)
        GSHaptics.success()
    }

    private func togglePin(_ row: ConversationRow) {
        let target = !row.pinned
        store.setPinned(id: row.id, target)
        GSHaptics.success()
        sync(row.id, pinned: target)
    }

    private func startRename(_ row: ConversationRow) {
        renameTarget = store.conversation(withID: row.id)
        renameDraft = store.conversation(withID: row.id)?.title ?? row.title
    }

    private func archiveRow(_ row: ConversationRow) {
        store.setArchived(id: row.id, true)
        GSHaptics.success()
        sync(row.id, archived: true)
    }

    private func deleteRow(_ row: ConversationRow) {
        store.delete(id: row.id)
        GSHaptics.warning()
        syncDelete(row.id)
    }

    private func syncDelete(_ id: String) {
        guard !id.hasPrefix("demo-"), !id.hasPrefix("local-") else { return }
        Task { try? await APIClient.shared.deleteConversation(id: id) }
    }
}
