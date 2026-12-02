import BotAvatarsKit
import SwiftUI

/// Persistent four-way avatar choice used by every assistant turn.
struct AssistantAvatarSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsStore.shared

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 250 : 120), spacing: 12)]
    }

    private var selectedStyle: AssistantAvatarStyle {
        AssistantAvatarStyle.fromStoredValue(settings.assistantAvatar)
    }

    var body: some View {
        GsSettingsPage(
            title: "Bot avatar",
            subtitle: "Choose how Nexly appears beside replies.",
            onBack: { dismiss() }
        ) {
            GsGroupHeader(title: "Assistant identity", caption: "Choose one of four styles")
            GsGroupCard {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AssistantAvatarStyle.allCases) { style in
                        avatarChoice(style)
                    }
                }
                .padding(14)
            }

            Text("Your choice is saved on this device and used across every chat.")
                .font(Aero.caption())
                .foregroundStyle(Aero.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .padding(.top, Aero.Spacing.s)
        }
    }

    private func avatarChoice(_ style: AssistantAvatarStyle) -> some View {
        let isSelected = selectedStyle == style
        return Button {
            settings.assistantAvatar = style.rawValue
            GSHaptics.select()
        } label: {
            VStack(spacing: 8) {
                GsNativeBotAvatar(style: style, size: 72, animate: isSelected)
                    .accessibilityHidden(true)
                Text(style.title)
                    .font(Aero.label())
                    .foregroundStyle(Aero.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Label(
                    isSelected ? "Selected" : "Tap to select",
                    systemImage: isSelected ? "checkmark.circle.fill" : "circle"
                )
                .font(Aero.caption())
                .foregroundStyle(isSelected ? Aero.accent : Aero.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 138)
            .padding(10)
            .gsGlass(.compactControl, corner: 18)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isSelected ? Aero.accentStrong : .clear, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(KineticPressStyle())
        .accessibilityLabel("\(style.title) bot avatar")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
