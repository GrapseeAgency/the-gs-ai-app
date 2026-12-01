import BotAvatarsKit
import Foundation
import SwiftUI

/// The four assistant identities exposed to users in Chat settings.
/// Raw values deliberately match BotAvatarsKit's stable type names and Android's stored IDs.
enum AssistantAvatarStyle: String, CaseIterable, Identifiable, Equatable {
    case clover
    case flower
    case triangle
    case square

    static let defaultValue: AssistantAvatarStyle = .clover

    static func fromStoredValue(_ value: String?) -> AssistantAvatarStyle {
        guard let value, let style = AssistantAvatarStyle(rawValue: value) else {
            return defaultValue
        }
        return style
    }

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var botAvatarType: BotAvatarType { BotAvatarType(rawValue: rawValue) ?? .clover }
}

/// The actual upstream native renderer, with app-owned motion policy. Static
/// previews and settled messages do not subscribe to the animation clock.
struct GsNativeBotAvatar: View {
    let style: AssistantAvatarStyle
    var state: BotAvatarState = .default
    var size: Double = 32
    var animate: Bool = true

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BotAvatar(
            type: style.botAvatarType,
            state: state,
            size: size,
            paused: !animate || settings.animationReduced || reduceMotion || scenePhase != .active,
            interactive: false
        )
        .allowsHitTesting(false)
    }
}
