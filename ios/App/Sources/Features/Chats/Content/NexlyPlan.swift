import Foundation
import SwiftUI
import UIKit

// ---------------------------------------------------------------------------
// The wire shape
// ---------------------------------------------------------------------------

/// One timed row of the Nexly timetable. The icon is a Tabler kebab-case id
/// resolved against the shared 5,247-glyph registry; it is never an emoji.
struct NexlyPlanRow: Equatable, Identifiable {
    let time: String
    let text: String
    let icon: String
    let tone: NexlyGlassTone

    var id: String { "\(time)|\(text)|\(icon)" }
}

struct NexlyPlanData: Equatable {
    let title: String
    let rows: [NexlyPlanRow]
    let closing: String?
    let closingIcon: String?
    let timestamp: String?

    static let placeholder = NexlyPlanData(
        title: "Building your plan…",
        rows: [],
        closing: nil,
        closingIcon: nil,
        timestamp: nil
    )
}

/// Parse a ```plan payload exactly the way src/lib/nexly/plan.ts does.
/// Rows without a time or text are dropped; icons are canonicalised; the
/// table is capped at fourteen rows. A malformed fence therefore degrades to
/// a code block instead of an empty glass card.
func parseNexlyPlan(_ raw: String) -> NexlyPlanData? {
    guard let data = raw.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data),
          let root = object as? [String: Any] else { return nil }
    return parseNexlyPlan(root)
}

func parseNexlyPlan(_ root: [String: Any]) -> NexlyPlanData? {
    let source = nexlyPlanRoot(root)
    guard let rawRows = (source["rows"] as? [Any]) ?? (source["items"] as? [Any]) else { return nil }
    var rows: [NexlyPlanRow] = []
    rows.reserveCapacity(min(rawRows.count, 14))
    for rawRow in rawRows.prefix(14) {
        guard let row = rawRow as? [String: Any] else { continue }
        let time = cleanNexlyText(
            nexlyFirstString(row, "time", "start", "from", "date", "slot"),
            max: 40
        )
        let text = cleanNexlyText(
            nexlyFirstString(row, "text", "label", "title", "activity", "detail", "task"),
            max: 180
        )
        guard !time.isEmpty, !text.isEmpty else { continue }
        let icon = NexlyIcons.resolve(row["icon"] as? String)
        let tone = NexlyGlassTone(rawValue: (row["tone"] as? String ?? "").lowercased())
            ?? NexlyIcons.tone(for: icon)
        rows.append(NexlyPlanRow(time: time, text: text, icon: icon, tone: tone))
    }
    guard !rows.isEmpty else { return nil }

    let closing = cleanNexlyText(nexlyFirstString(source, "closing", "footer"), max: 220)
    let timestamp = cleanNexlyText(source["timestamp"] as? String, max: 24)
    var closingIcon: String?
    if let rawClosingIcon = source["closingIcon"] as? String, !rawClosingIcon.isEmpty {
        closingIcon = NexlyIcons.resolve(rawClosingIcon)
    }
    return NexlyPlanData(
        title: cleanNexlyText(
            nexlyFirstString(source, "title", "heading"),
            max: 160,
            fallback: "Here's your plan:"
        ),
        rows: rows,
        closing: closing.isEmpty ? nil : closing,
        closingIcon: closingIcon,
        timestamp: timestamp.isEmpty ? nil : timestamp
    )
}

/// Accept the wrappers models reach for, not only a bare root object.
private func nexlyPlanRoot(_ root: [String: Any]) -> [String: Any] {
    for key in ["plan", "schedule", "timetable"] {
        if let inner = root[key] as? [String: Any] { return inner }
    }
    return root
}

private func nexlyFirstString(_ object: [String: Any], _ keys: String...) -> String? {
    for key in keys {
        if let value = object[key] as? String { return value }
    }
    return nil
}

/// Remove pictographs the prompt bans and collapse whitespace. Known emoji are
/// converted to `:icon:` tokens first so a model slip still renders as glass.
func cleanNexlyText(_ value: String?, max: Int, fallback: String = "") -> String {
    guard let value, !value.isEmpty else { return fallback }
    let normalised = NexlyIcons.emojiToIconTokens(value)
        .replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "$1", options: .regularExpression)
        .replacingOccurrences(of: "__(.+?)__", with: "$1", options: .regularExpression)
        .replacingOccurrences(of: "~~(.+?)~~", with: "$1", options: .regularExpression)
        .replacingOccurrences(of: "`([^`]+)`", with: "$1", options: .regularExpression)
    let collapsed = normalised
        .components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
    return String(collapsed.prefix(max))
}

// ---------------------------------------------------------------------------
// Icon registry
// ---------------------------------------------------------------------------

/// The Nexly assistant card runs one step smaller than the app's default body
/// copy, matching the sheet's airy preamble. False keeps every other chat
/// surface on its normal typography.
private struct NexlyProseCompactKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var nexlyProseCompact: Bool {
        get { self[NexlyProseCompactKey.self] }
        set { self[NexlyProseCompactKey.self] = newValue }
    }
}

/// Nexly cards wrap code at the card width; the rest of the app keeps the
/// horizontal code scroll.
private struct NexlyCodeWrapKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var nexlyCodeWrap: Bool {
        get { self[NexlyCodeWrapKey.self] }
        set { self[NexlyCodeWrapKey.self] = newValue }
    }
}

/// The sheet's cards are thinner than the app's standard card glass: a clear
/// white veil over the pearl field, a hairline rim and barely any shadow.
private struct NexlyCardGlass: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let corner: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        content
            .background(
                shape
                    .fill(.regularMaterial)
                    .overlay(
                        shape.fill(
                            (scheme == .dark
                                ? Color.white
                                : Color(red: 0.965, green: 0.925, blue: 1.0))
                                .opacity(scheme == .dark ? 0.10 : 0.18)
                        )
                    )
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.30 : 0.88),
                            Color.white.opacity(scheme == .dark ? 0.10 : 0.32),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
            )
            .shadow(
                color: Color(red: 0.45, green: 0.28, blue: 0.20)
                    .opacity(scheme == .dark ? 0.10 : 0.07),
                radius: 5,
                y: 2
            )
    }
}

extension View {
    func nexlyGlassCard(corner: CGFloat = 20) -> some View {
        modifier(NexlyCardGlass(corner: corner))
    }
}

/// The supplied response references use indigo ink on pearl glass. Adapt the
/// same roles for dark mode rather than carrying low-contrast light ink over.
enum NexlyInk {
    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static let prose = adaptive(0x080080, 0xEDEAF6)
    static let title = adaptive(0x080080, 0xF4F1FA)
    static let row = adaptive(0x21128F, 0xDDD8EA)
    static let label = adaptive(0x171087, 0xE6E1F2)
    static let meta = adaptive(0x7867B8, 0xA9A3BD)
    static let header = adaptive(0x080080, 0xF6F3FC)
    static let headerMeta = adaptive(0x7867B8, 0xA9A3BD)
}

enum NexlyGlassTone: String, CaseIterable {
    case amber, lavender, blue, green, pink, peach, mint, lilac

    static let rose: NexlyGlassTone = .pink
    static let indigo: NexlyGlassTone = .lavender
    static let cyan: NexlyGlassTone = .blue
    static let slate: NexlyGlassTone = .lilac
    static let teal: NexlyGlassTone = .mint
    static let purple: NexlyGlassTone = .lavender
    static let emerald: NexlyGlassTone = .green
    static let orange: NexlyGlassTone = .peach

    var top: Color {
        switch self {
        case .amber: return Color(red: 1.000, green: 0.969, blue: 0.906)
        case .lavender: return Color(red: 0.969, green: 0.945, blue: 1.000)
        case .blue: return Color(red: 0.941, green: 0.976, blue: 1.000)
        case .green: return Color(red: 0.941, green: 0.984, blue: 0.953)
        case .pink: return Color(red: 1.000, green: 0.953, blue: 0.969)
        case .peach: return Color(red: 1.000, green: 0.965, blue: 0.929)
        case .mint: return Color(red: 0.941, green: 0.984, blue: 0.969)
        case .lilac: return Color(red: 0.969, green: 0.945, blue: 1.000)
        }
    }

    var bottom: Color {
        switch self {
        case .amber: return Color(red: 0.984, green: 0.898, blue: 0.761)
        case .lavender: return Color(red: 0.910, green: 0.863, blue: 0.984)
        case .blue: return Color(red: 0.863, green: 0.922, blue: 0.984)
        case .green: return Color(red: 0.863, green: 0.953, blue: 0.894)
        case .pink: return Color(red: 0.984, green: 0.882, blue: 0.914)
        case .peach: return Color(red: 0.984, green: 0.894, blue: 0.824)
        case .mint: return Color(red: 0.863, green: 0.953, blue: 0.925)
        case .lilac: return Color(red: 0.914, green: 0.875, blue: 0.980)
        }
    }

    /// The sheet's chips are a whisper of tone with the saturated colour in
    /// the glyph. White ink on saturated chips reads as a heavy badge.
    var ink: Color {
        switch self {
        case .amber: return Color(red: 0.878, green: 0.604, blue: 0.208)
        case .lavender: return Color(red: 0.471, green: 0.388, blue: 0.831)
        case .blue: return Color(red: 0.302, green: 0.553, blue: 0.812)
        case .green: return Color(red: 0.302, green: 0.647, blue: 0.408)
        case .pink: return Color(red: 0.839, green: 0.404, blue: 0.541)
        case .peach: return Color(red: 0.835, green: 0.498, blue: 0.298)
        case .mint: return Color(red: 0.275, green: 0.647, blue: 0.541)
        case .lilac: return Color(red: 0.502, green: 0.396, blue: 0.847)
        }
    }

    var halo: Color {
        switch self {
        case .amber: return Color(red: 0.914, green: 0.604, blue: 0.306)
        case .lavender: return Color(red: 0.608, green: 0.490, blue: 0.902)
        case .blue: return Color(red: 0.459, green: 0.663, blue: 0.902)
        case .green: return Color(red: 0.427, green: 0.788, blue: 0.541)
        case .pink: return Color(red: 0.910, green: 0.518, blue: 0.635)
        case .peach: return Color(red: 0.910, green: 0.580, blue: 0.392)
        case .mint: return Color(red: 0.424, green: 0.784, blue: 0.678)
        case .lilac: return Color(red: 0.655, green: 0.525, blue: 0.918)
        }
    }
}

enum NexlyIcons {
    static let family = "tabler-icons"

    /// Model-facing aliases for the semantic names a planner naturally uses.
    /// Every value exists in the Tabler outline set.
    static let aliases: [String: String] = [
        "study": "book-2", "studying": "book-2", "class": "book-2", "classes": "book-2",
        "lecture": "book-2", "reading": "book-2", "book": "book-2",
        "homework": "file-text", "assignment": "file-text", "assignments": "file-text",
        "work": "device-laptop", "laptop": "device-laptop", "computer": "device-laptop",
        "coding": "code", "email": "mail", "meeting": "users",
        "food": "tools-kitchen-2", "lunch": "tools-kitchen-2", "dinner": "tools-kitchen-2",
        "breakfast": "sunrise", "utensils": "tools-kitchen-2", "fork-knife": "tools-kitchen-2",
        "cafe": "coffee", "coffee": "coffee",
        "workout": "run", "exercise": "run", "gym": "barbell", "run": "run",
        "running": "run", "walk": "walk", "yoga": "stretching", "health": "heart",
        "sleep": "moon", "rest": "moon", "winddown": "moon", "wind-down": "moon",
        "night": "moon", "game": "device-gamepad-2", "games": "device-gamepad-2",
        "gaming": "device-gamepad-2", "gamepad": "device-gamepad-2",
        "hobby": "palette", "hobbies": "palette", "music": "music",
        "think": "sparkles", "thinking": "sparkles", "reasoning": "brain",
        "effort": "settings", "gear": "settings", "cog": "settings",
        "muscle": "flame", "flex": "flame", "biceps": "flame", "strong": "flame",
        "motivate": "flame", "motivation": "flame", "sparkle": "sparkles",
        "sun": "sunrise", "morning": "sunrise", "star": "star",
        "check": "checks", "done": "checks", "warning": "alert-triangle",
        "calendar": "calendar", "clock": "clock", "time": "clock",
        "target": "target", "idea": "bulb", "lightbulb": "bulb",
        "person": "user", "user": "user", "home": "home", "school": "school",
        "travel": "plane", "plane": "plane", "phone": "device-mobile",
        "mobile": "device-mobile", "eyeglasses": "eyeglass", "glasses": "eyeglass",
        "circle-filled": "circle-dot", "dot": "circle-dot", "bullet": "circle-dot",
        "lightning": "bolt", "zap": "bolt", "flash": "bolt", "energy": "bolt",
        "money": "coin", "dollar": "currency-dollar", "currency": "coin", "price": "coin",
        "graph": "chart-bar", "chart": "chart-bar", "analytics": "chart-line", "stats": "chart-bar",
        "todo": "checkbox", "task": "checkbox", "tasks": "list-check", "checklist": "list-check",
        "tip": "bulb", "insight": "bulb", "magic": "sparkles", "ai": "sparkles",
        "edu": "school", "academic": "school", "university": "building-bank",
        "security": "shield-check", "safe": "shield-check", "verified": "shield-check",
        "error": "alert-circle", "danger": "alert-triangle", "info": "info-circle",
        "help": "help-circle", "question": "help-circle", "checkmark": "checks",
    ]

    /// Known emoji → the closest semantic glass glyph. The prompt bans emoji;
    /// this is the renderer's safety net, not a suggestion to the model.
    static let emoji: [String: String] = [
        "🌅": "sunrise", "🌄": "sunrise", "☀️": "sunrise", "☀": "sunrise",
        "📚": "book-2", "📖": "book-2", "💻": "device-laptop", "🖥️": "device-laptop",
        "🍽️": "tools-kitchen-2", "🍴": "tools-kitchen-2", "🍔": "tools-kitchen-2",
        "📝": "file-text", "📄": "file-text", "🏃": "run", "🏃‍♂️": "run", "🏃‍♀️": "run",
        "🏋️": "barbell", "🎮": "device-gamepad-2", "🕹️": "device-gamepad-2",
        "🌙": "moon", "😴": "moon", "✨": "sparkles", "✦": "sparkles", "🧠": "brain",
        "⚙️": "settings", "⚙": "settings", "💪": "flame", "🔥": "flame",
        "❤️": "heart", "❤": "heart", "✅": "circle-check", "✔️": "circle-check",
        "☑️": "checkbox", "☑": "checkbox",
        "⭐": "star", "🎯": "target", "☕": "coffee", "🎨": "palette",
        "🎵": "music", "🚶": "walk", "📅": "calendar", "⏰": "clock",
        "⏱️": "clock", "⏳": "hourglass",
        "⚡": "bolt", "⚠️": "alert-triangle", "⚠": "alert-triangle", "💡": "bulb",
        "📊": "chart-bar", "📈": "trending-up", "📉": "trending-down",
        "👥": "users", "👤": "user", "🧮": "calculator",
        "🔗": "link", "🌐": "world", "🌍": "world", "🌎": "world", "🌏": "world",
        "🏛️": "building-bank", "🏛": "building-bank",
        "🚀": "rocket", "🔒": "lock", "🔓": "lock-open",
        "🛡️": "shield", "🛡": "shield", "🐍": "brand-python",
        "🔍": "search", "🔎": "search", "📌": "pin", "📎": "paperclip",
        "📋": "clipboard", "📁": "folder", "📂": "folder-open",
        "💬": "message-circle", "💭": "message-circle", "🔔": "bell",
        "💰": "coin", "💵": "cash", "💳": "credit-card",
        "🏆": "trophy", "🥇": "trophy", "🎉": "sparkles",
        "🧪": "flask", "🧬": "dna", "🔬": "microscope", "🎓": "school",
        "✈️": "plane", "🚗": "car", "🏠": "home", "🌱": "plant", "🌿": "leaf",
        "🔋": "battery", "🔌": "plug", "🧭": "compass", "🗺️": "map",
        "🔑": "key", "🛠️": "tools", "🛠": "tools", "🔧": "tool",
        "📱": "device-mobile", "🛒": "shopping-cart", "🧾": "receipt",
        "📧": "mail", "✉️": "mail", "📞": "phone",
        "🎥": "video", "📷": "camera", "🖼️": "photo", "🖼": "photo", "🎬": "movie",
        "👍": "thumb-up", "👎": "thumb-down", "😊": "mood-smile", "😀": "mood-smile",
        "😃": "mood-smile", "😄": "mood-smile", "😁": "mood-smile", "🙂": "mood-smile",
        "😉": "mood-wink", "😍": "heart", "🥰": "heart", "😎": "sunglasses",
        "🤓": "eyeglass", "🧐": "search", "🥳": "sparkles",
        "😞": "mood-sad", "😔": "mood-sad", "😟": "mood-sad", "😕": "mood-sad",
        "🙁": "mood-sad", "☹️": "mood-sad", "☹": "mood-sad", "😢": "mood-sad", "😭": "mood-sad",
        "😤": "flame", "😠": "alert-circle", "😡": "alert-circle", "🤯": "brain",
        "😱": "alert-triangle", "🤗": "heart", "🙌": "sparkles", "👏": "sparkles",
        "🙏": "heart", "🤝": "users", "👀": "eye", "👁️": "eye", "👁": "eye",
        "💯": "circle-check", "💎": "diamond", "👑": "crown", "🎁": "gift",
        "🎈": "sparkles", "🎊": "sparkles", "🥈": "medal", "🥉": "medal", "🏅": "medal",
        "⚽": "ball-football", "🏀": "ball-basketball", "🎾": "ball-tennis",
        "💧": "droplet", "🌊": "wave-sine", "❄️": "snowflake", "❄": "snowflake",
        "🌈": "sparkles", "🌳": "tree", "🌲": "tree", "🌴": "tree", "🌵": "plant",
        "🌸": "flower", "🌺": "flower", "🌻": "flower", "🌹": "flower", "🌷": "flower",
        "🍀": "leaf", "🍁": "leaf", "🍂": "leaf", "🍃": "leaf",
        "🍎": "apple", "🍏": "apple", "🍋": "lemon", "🥗": "salad", "🍕": "pizza",
        "🍵": "mug", "🍺": "beer", "🍷": "glass-full",
        "🚌": "bus", "🚆": "train", "🚇": "train", "🚲": "bike", "🚢": "ship",
        "⚓": "anchor", "⛽": "gas-station", "🚨": "urgent", "🛑": "octagon-off",
        "🚧": "barrier-block", "🏥": "building-hospital", "🏫": "school",
        "🏢": "building", "🏭": "building-factory-2", "⛰️": "mountain", "⛰": "mountain",
        "🏔️": "mountain", "🏖️": "beach", "🎧": "headphones", "🎤": "microphone",
        "🎹": "music", "🎸": "music", "🥁": "music", "📺": "device-tv",
        "🖨️": "printer", "⌨️": "keyboard", "🖱️": "mouse", "💾": "device-floppy",
        "💿": "disc", "🔭": "telescope", "📡": "satellite", "💊": "pill",
        "🩺": "stethoscope", "🛏️": "bed", "🚿": "bath", "🛁": "bath",
        "🧹": "brush", "🧯": "fire-extinguisher",
        "🔴": "circle-dot", "🟠": "circle-dot", "🟡": "circle-dot",
        "🟢": "circle-dot", "🔵": "circle-dot", "🟣": "circle-dot",
        "⚫": "circle-dot", "⚪": "circle-dot", "🟤": "circle-dot",
        "⬛": "square", "⬜": "square", "▪️": "square", "▫️": "square",
        "◾": "square", "◽": "square", "◼️": "square", "◻️": "square",
        "🔶": "diamond", "🔷": "diamond", "🔸": "diamond", "🔹": "diamond",
        "🔺": "triangle", "🔻": "triangle-inverted",
        "▶️": "player-play", "▶": "player-play", "◀️": "player-skip-back", "◀": "player-skip-back",
        "⏩": "player-track-next", "⏪": "player-track-prev", "⏸️": "player-pause", "⏹️": "player-stop",
        "🔄": "refresh", "🔁": "repeat", "🔀": "arrows-shuffle",
        "➡️": "arrow-right", "⬅️": "arrow-left", "⬆️": "arrow-up", "⬇️": "arrow-down",
        "↗️": "arrow-up-right", "↘️": "arrow-down-right", "↙️": "arrow-down-left", "↖️": "arrow-up-left",
        "↔️": "arrows-left-right", "↕️": "arrows-up-down", "↩️": "arrow-back-up", "↪️": "arrow-forward-up",
        "⤴️": "arrow-ramp-right", "⤵️": "arrow-ramp-left",
        "➕": "plus", "➖": "minus", "➗": "divide", "✖️": "x", "✖": "x",
        "♾️": "infinity", "♾": "infinity", "💲": "currency-dollar", "💱": "arrows-exchange",
        "™️": "trademark", "™": "trademark", "©️": "copyright", "©": "copyright",
        "®️": "registered", "®": "registered", "♻️": "recycle", "♻": "recycle",
        "‼️": "alert-circle", "⁉️": "help-circle", "〰️": "wave-sine", "〽️": "chart-line",
        "❇️": "sparkles", "✳️": "asterisk", "✴️": "star",
        "⚖️": "scale", "⚖": "scale", "⚗️": "flask", "⚛️": "atom", "⚛": "atom",
        "0️⃣": "number-0", "1️⃣": "number-1", "2️⃣": "number-2", "3️⃣": "number-3",
        "4️⃣": "number-4", "5️⃣": "number-5", "6️⃣": "number-6", "7️⃣": "number-7",
        "8️⃣": "number-8", "9️⃣": "number-9", "🔟": "numbers",
        "🤔": "brain", "❌": "circle-x", "❓": "help-circle", "❗": "alert-circle",
        "ℹ️": "info-circle", "ℹ": "info-circle"
    ]

    private static let codepoints: [String: Int] = {
        guard let url = Bundle.main.url(forResource: "nexly-icons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return [:]
        }
        var map: [String: Int] = [:]
        map.reserveCapacity(object.count)
        for (name, hex) in object {
            if let value = Int(hex, radix: 16) { map[name] = value }
        }
        return map
    }()

    static func resolve(_ raw: String?) -> String {
        var name = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "^[:\\[]+|[:\\]]+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "^(icon|ti|tabler|gs)[-_:]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[_\\s]+", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
        if name.isEmpty { return "sparkles" }
        if let alias = aliases[name] { name = alias }
        if codepoints.isEmpty { return name }
        if codepoints[name] != nil { return name }
        var stripped = name
        if stripped.hasSuffix("-filled") { stripped = String(stripped.dropLast(7)) }
        if stripped.hasSuffix("-outline") { stripped = String(stripped.dropLast(8)) }
        if let alias = aliases[stripped], codepoints[alias] != nil { return alias }
        if codepoints[stripped] != nil { return stripped }
        if stripped.hasSuffix("s") && stripped.count > 3 {
            let singular = String(stripped.dropLast())
            if let alias = aliases[singular], codepoints[alias] != nil { return alias }
            if codepoints[singular] != nil { return singular }
        }
        if stripped.hasSuffix("es") && stripped.count > 4 {
            let singularEs = String(stripped.dropLast(2))
            if let alias = aliases[singularEs], codepoints[alias] != nil { return alias }
            if codepoints[singularEs] != nil { return singularEs }
        }
        return "sparkles"
    }

    static func glyph(_ raw: String?) -> String {
        let name = resolve(raw)
        let value = codepoints[name] ?? codepoints["sparkles"] ?? 0xF6D7
        guard let scalar = Unicode.Scalar(value) else { return "" }
        return String(Character(scalar))
    }

    /// The reference response's semantic palette; used when the model omits tone.
    private static let referenceTones: [String: NexlyGlassTone] = [
        "sunrise": .amber,
        "book-2": .lavender,
        "device-laptop": .blue,
        "tools-kitchen-2": .green,
        "file-text": .lavender,
        "run": .pink,
        "device-gamepad-2": .blue,
        "moon": .lilac,
        "flame": .peach,
    ]

    static func tone(for name: String) -> NexlyGlassTone {
        if let semantic = referenceTones[name] { return semantic }
        var hash = 0
        for scalar in name.unicodeScalars {
            hash = hash &* 31 &+ Int(scalar.value)
        }
        let count = NexlyGlassTone.allCases.count
        let index = ((hash % count) + count) % count
        return NexlyGlassTone.allCases[index]
    }

    /// Replace known emoji with `:icon:` tokens; drop any unknown pictograph.
    static func normalize(_ text: String) -> String {
        emojiToIconTokens(text)
    }

    private static func fallbackIconForScalar(_ value: UInt32) -> String? {
        if (0x1F3FB...0x1F3FF).contains(value) { return nil }
        if (0x1F600...0x1F64F).contains(value) || (0x1F910...0x1F92F).contains(value) || (0x1F970...0x1F97A).contains(value) || (0x1FAE0...0x1FAEF).contains(value) {
            return "mood-smile"
        }
        if (0x1F440...0x1F487).contains(value) || (0x1F930...0x1F93F).contains(value) || (0x1FAF0...0x1FAFF).contains(value) {
            return "user"
        }
        if (0x1F330...0x1F343).contains(value) || (0x1F400...0x1F43F).contains(value) || (0x1F980...0x1F9AE).contains(value) || (0x1FAB0...0x1FABF).contains(value) {
            return "leaf"
        }
        if (0x1F32D...0x1F32F).contains(value) || (0x1F344...0x1F37F).contains(value) || (0x1F950...0x1F96F).contains(value) || (0x1FAD0...0x1FADF).contains(value) {
            return "cup"
        }
        if (0x1F380...0x1F3CF).contains(value) || (0x1F93C...0x1F94F).contains(value) {
            return "trophy"
        }
        if (0x1F680...0x1F6FF).contains(value) || (0x1F3D0...0x1F3FF).contains(value) {
            return "compass"
        }
        if (0x1F300...0x1F32C).contains(value) {
            return "sun"
        }
        if (0x1F488...0x1F5FF).contains(value) || (0x1FA70...0x1FA9F).contains(value) {
            return "sparkles"
        }
        return nil
    }

    static func emojiToIconTokens(_ text: String) -> String {
        // Direction before a numeric value carries a sign. Canonical text
        // arrows preserve that data without allowing an emoji glyph through.
        var out = text
        for (arrow, replacement) in [("↘", "↓"), ("↗", "↑")] {
            out = out.replacingOccurrences(of: arrow + "\\uFE0F?(?=\\s*[+-]?\\s*[$€£¥₹৳]?\\s*\\d)", with: replacement, options: .regularExpression)
        }
        for (emoji, icon) in emoji.sorted(by: { $0.key.count > $1.key.count }) {
            out = out.replacingOccurrences(of: emoji, with: ":\(icon):")
        }
        var filtered = String()
        filtered.reserveCapacity(out.count)
        var lastWasFallbackIcon = false
        for scalar in out.unicodeScalars {
            let value = scalar.value
            let fallbackIcon = fallbackIconForScalar(value)
            let pictograph = (value > 0x7F && scalar.properties.isEmoji)
                || (0xE0020...0xE007F).contains(value)
                || (0x1F000...0x1FAFF).contains(value)
                || (0x2600...0x27BF).contains(value)
                || (0x2300...0x23FF).contains(value)
                || (0x2194...0x21AA).contains(value)
                || (0x25AA...0x25FE).contains(value)
                || (0x2934...0x2935).contains(value)
                || (0x2B05...0x2B07).contains(value)
                || (0x2B1B...0x2B1C).contains(value)
                || value == 0x203C
                || value == 0x2049
                || value == 0x2122
                || value == 0x2139
                || value == 0x2B50
                || value == 0x2B55
                || value == 0x3030
                || value == 0x303D
                || value == 0x3297
                || value == 0x3299
                || (0xFE00...0xFE0F).contains(value)
                || value == 0x200D
                || value == 0x20E3
                || (0x1F1E6...0x1F1FF).contains(value)
            if !pictograph {
                filtered.unicodeScalars.append(scalar)
                if !CharacterSet.whitespacesAndNewlines.contains(scalar) {
                    lastWasFallbackIcon = false
                }
            } else if let fb = fallbackIcon, !lastWasFallbackIcon {
                filtered.append(":\(fb):")
                lastWasFallbackIcon = true
            }
        }
        return filtered
    }

    /// Extract a leading `:icon:` or emoji token (even inside leading `**bold**`) as (iconName, remainingCleanText).
    static func extractLeadingIcon(_ text: String) -> (String?, String) {
        let norm = emojiToIconTokens(text).trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = norm as NSString
        if let m = try? NSRegularExpression(
            pattern: "^(\\*{1,3}|_{1,3})?\\s*:([a-z0-9][a-z0-9-]{1,42}):\\s*([\\s\\S]*)$"
        ).firstMatch(in: norm, range: NSRange(location: 0, length: ns.length)) {
            let prefix = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
            let rawIcon = ns.substring(with: m.range(at: 2))
            let tail = ns.substring(with: m.range(at: 3))
                .replacingOccurrences(of: ":([a-z0-9][a-z0-9-]{1,42}):", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (resolve(rawIcon), "\(prefix)\(tail)")
        }
        let cleaned = norm
            .replacingOccurrences(of: ":([a-z0-9][a-z0-9-]{1,42}):", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (nil, cleaned)
    }

    /// Plain string with all emojis and `:icon:` tokens stripped cleanly.
    static func cleanPlainText(_ text: String) -> String {
        emojiToIconTokens(text)
            .replacingOccurrences(of: ":([a-z0-9][a-z0-9-]{1,42}):", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let semanticKeywords: [(pattern: String, icon: String, tone: NexlyGlassTone)] = [
        ("\\b(python|django|flask|pandas|numpy|pytorch)\\b", "brand-python", .blue),
        ("\\b(java|spring|jvm|maven|coffee|cafe|espresso)\\b", "coffee", .peach),
        ("\\b(javascript|node\\.?js|express|npm|v8)\\b", "brand-javascript", .amber),
        ("\\b(typescript|tsx|deno)\\b", "brand-typescript", .blue),
        ("\\b(react|next\\.?js|jsx|redux)\\b", "brand-react", .blue),
        ("\\b(swift|swiftui|ios|xcode|apple)\\b", "brand-apple", .lavender),
        ("\\b(android|kotlin|jetpack|gradle)\\b", "brand-android", .green),
        ("\\b(rust|cargo)\\b", "brand-rust", .peach),
        ("\\b(golang|go\\b)", "brand-golang", .mint),
        ("(?:^|\\b)(c\\+\\+|cpp|clang)(?:\\b|$)", "brand-cpp", .blue),
        ("^(c|c#|csharp)$", "code", .blue),
        ("\\b(docker|container|kubernetes|k8s)\\b", "brand-docker", .blue),
        ("\\b(git|github|commit|branch|pull request)\\b", "brand-github", .lavender),
        ("\\b(database|sql|postgres|mysql|sqlite|redis|mongodb|schema|query)\\b", "database", .blue),
        ("\\b(cloud|aws|azure|gcp|serverless|cdn|deploy)\\b", "cloud-computing", .blue),
        ("\\b(security|auth|jwt|oauth|encrypt|password|privacy|shield|safe)\\b", "shield-check", .green),
        ("\\b(performance|speed|fast|latency|throughput|optimize|cache|bolt)\\b", "bolt", .amber),
        ("\\b(api|webhook|endpoint|rest|graphql|http|network|socket)\\b", "plug-connected", .mint),
        ("\\b(bug|error|issue|warning|risk|pitfall|caution|alert|fail)\\b", "alert-triangle", .amber),
        ("\\b(test|qa|verify|validation|check|assert|pass)\\b", "circle-check", .green),
        ("\\b(loan|mortgage|apr|emi|amortiz|bank|debt|interest rate)\\b", "building-bank", .blue),
        ("\\b(invest|compound|portfolio|dividend|stock|etf|roi|wealth|return|growth|profit)\\b", "trending-up", .green),
        ("\\b(budget|salary|income|saving|expense|cost|price|revenue|money|payment|tax|fee)\\b", "coin", .amber),
        ("\\b(formula|equation|math|calculate|calculator|sum|ratio|average)\\b", "calculator", .amber),
        ("\\b(chart|metric|analytics|stat|benchmark|trend|data|distribution)\\b", "chart-bar", .lavender),
        ("\\b(calorie|protein|macro|nutrition|diet|meal|food|vitamin|carbs|fat)\\b", "salad", .green),
        ("\\b(workout|exercise|gym|fitness|strength|cardio|muscle|training|run)\\b", "barbell", .peach),
        ("\\b(health|medical|heart|sleep|recovery|wellness|symptom|doctor)\\b", "heartbeat", .pink),
        ("\\b(study|learn|course|book|read|exam|lesson|education|concept)\\b", "book-2", .lavender),
        ("\\b(time|schedule|timeline|deadline|duration|hour|minute|morning|daily)\\b", "clock", .amber),
        ("\\b(date|calendar|week|month|year|quarter|roadmap|milestone)\\b", "calendar", .blue),
        ("\\b(travel|flight|trip|hotel|airport|vacation|tour)\\b", "plane", .blue),
        ("\\b(location|map|city|country|region|route|address|global|world)\\b", "world", .mint),
        ("\\b(ai|llm|neural|model|machine learning|gpt|agent|brain|smart)\\b", "brain", .lavender),
        ("\\b(code|function|algorithm|class|module|compile|syntax|script)\\b", "code", .lavender),
        ("\\b(user|team|customer|client|people|community|audience|member)\\b", "users", .blue),
        ("\\b(goal|target|objective|focus|mission|priority|kpi)\\b", "target", .pink),
        ("\\b(winner|best|top|rank|award|champion|leader|advantage)\\b", "trophy", .amber),
        ("\\b(launch|start|ship|release|scale|boost|upgrade|future)\\b", "rocket", .peach),
        ("\\b(setting|config|setup|install|tool|environment|option)\\b", "settings", .mint),
        ("\\b(why|tip|insight|idea|note|summary|takeaway|key|pro tip)\\b", "bulb", .amber)
    ]

    /// Resolve any heading, bullet label, step title, or table entity to a semantic
    /// custom glassy icon + tone from the 5,247 Tabler registry.
    static func semanticIcon(for raw: String, fallback: String = "sparkles") -> (icon: String, tone: NexlyGlassTone) {
        let (explicit, clean) = extractLeadingIcon(raw)
        if let explicit {
            let resolved = resolve(explicit)
            return (resolved, tone(for: resolved))
        }
        let plain = cleanPlainText(clean)
        for rule in semanticKeywords {
            if plain.range(of: rule.pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                let resolved = resolve(rule.icon)
                return (resolved, rule.tone)
            }
        }
        let words = plain.lowercased()
            .replacingOccurrences(of: "[^a-z0-9\\s-]", with: " ", options: .regularExpression)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { $0.count >= 3 }
        for w in words {
            let brand = "brand-\(w)"
            if codepoints[brand] != nil { return (brand, tone(for: brand)) }
            if let a = aliases[w] {
                let resolved = resolve(a)
                return (resolved, tone(for: resolved))
            }
            if codepoints[w] != nil { return (w, tone(for: w)) }
            if w.hasSuffix("s") && w.count > 3 {
                let sing = String(w.dropLast())
                if let a = aliases[sing] {
                    let resolved = resolve(a)
                    return (resolved, tone(for: resolved))
                }
                if codepoints[sing] != nil { return (sing, tone(for: sing)) }
            }
        }
        if fallback.isEmpty { return ("", .lavender) }
        let fb = resolve(fallback)
        return (fb, tone(for: fb))
    }

    enum InlinePart {
        case text(String)
        case icon(String)
    }

    private static let tokenRegex = try! NSRegularExpression(
        pattern: ":([a-z0-9][a-z0-9-]{1,42}):"
    )

    /// Split a string on the inline `:icon:` grammar. Text outside a token is
    /// preserved byte-for-byte; unknown token text stays literal.
    static func inlineParts(_ text: String) -> [InlinePart] {
        let normalised = emojiToIconTokens(text)
        let ns = normalised as NSString
        guard !normalised.isEmpty else { return [] }
        var parts: [InlinePart] = []
        var cursor = 0
        let matches = tokenRegex.matches(
            in: normalised,
            range: NSRange(location: 0, length: ns.length)
        )
        for match in matches {
            if match.range.location > cursor {
                parts.append(.text(ns.substring(with: NSRange(
                    location: cursor,
                    length: match.range.location - cursor
                ))))
            }
            let name = ns.substring(with: match.range(at: 1))
            let firstChar = name.first ?? "0"
            if (firstChar >= "a" && firstChar <= "z") || codepoints.isEmpty || codepoints[name] != nil || aliases[name] != nil {
                parts.append(.icon(resolve(name)))
            } else {
                parts.append(.text(ns.substring(with: match.range)))
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            parts.append(.text(ns.substring(from: cursor)))
        }
        return parts
    }
}

// ---------------------------------------------------------------------------
// Glass primitives
// ---------------------------------------------------------------------------

/// The reference's circular pastel glass tile with one real outline glyph.
struct NexlyGlassGlyphTile: View {
    let name: String
    var tone: NexlyGlassTone? = nil
    var size: CGFloat = 28
    var glyphSize: CGFloat = 14
    var active: Bool = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let palette = tone ?? NexlyIcons.tone(for: name)
        let dark = scheme == .dark
        let opaque = settings.highContrast || contrast == .increased || reduceTransparency
        let top = opaque ? Aero.raisedSurface : (dark ? palette.ink.opacity(0.30) : palette.top.opacity(0.92))
        let bottom = opaque ? Aero.raisedSurface : palette.bottom.opacity(dark ? 0.14 : 0.88)
        let ink = opaque ? Aero.text : (dark ? palette.top : palette.ink)
        let rim = opaque ? Aero.text : Color.white
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [top, bottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white.opacity(opaque ? 0 : (dark ? 0.10 : 0.60)), Color.clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: size * 0.72
                    )
                )
            Circle()
                .strokeBorder(LinearGradient(colors: [
                    rim.opacity(opaque ? 0.85 : (dark ? 0.36 : 0.95)),
                    rim.opacity(opaque ? 0.85 : (dark ? 0.12 : 0.45))
                ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            Circle()
                .fill(Color.white.opacity(opaque ? 0 : (dark ? 0.10 : 0.38)))
                .frame(width: size * 0.22, height: size * 0.16)
                .offset(x: -size * 0.18, y: -size * 0.25)
            NexlyGlyph(name: name, size: glyphSize, color: ink)
        }
        .overlay(
            Circle()
                .strokeBorder(palette.halo.opacity(active ? 0.75 : 0), lineWidth: 1.5)
                .scaleEffect(1.16)
        )
        .frame(width: size, height: size)
        .shadow(color: palette.halo.opacity(0.16), radius: 2, x: 0, y: 1)
        .accessibilityHidden(true)
    }
}

struct NexlyGlyph: View {
    let name: String
    var size: CGFloat = 16
    var color: Color = Aero.text

    var body: some View {
        Text(NexlyIcons.glyph(name))
            // A fixed optical glyph is drawn inside a fixed-size control.
            // Scale the surrounding text/target, not the private-use font.
            .font(.custom(NexlyIcons.family, fixedSize: size))
            .foregroundColor(color)
            .lineLimit(1)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Pale circular glass avatar beside the user's turn.
struct NexlyUserAvatar: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.62), Aero.accentSoft],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle().strokeBorder(Color.white.opacity(0.78), lineWidth: 1)
            NexlyGlyph(name: "user", size: size * 0.52, color: Aero.accentStrong)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Inline `:icon:` runs rendered as glyphs inside a line of text.
struct NexlyInlineText: View {
    let text: String
    var fontSize: CGFloat = 14.5
    var glyphSize: CGFloat = 17
    var color: Color = Aero.text
    var glyphColor: Color? = nil
    var weight: Font.Weight = .medium
    var strikethrough: Bool = false

    var body: some View {
        let parts = NexlyIcons.inlineParts(text)
        var attributed = AttributedString()
        for part in parts {
            switch part {
            case .text(let run):
                attributed.append(AttributedString(run))
            case .icon(let name):
                var glyph = AttributedString(NexlyIcons.glyph(name))
                glyph.font = .custom(NexlyIcons.family, size: glyphSize)
                glyph.foregroundColor = glyphColor ?? color
                attributed.append(glyph)
            }
        }
        return Text(attributed)
            .font(.system(size: fontSize, weight: weight))
            .foregroundColor(color)
            .strikethrough(strikethrough)
    }
}

/// A quiet press response on a plan row: the glass catches a little more light
/// and the row settles, without a button chrome or a colour flash.
private struct NexlyPlanRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.26 : 0))
            )
            .scaleEffect(configuration.isPressed ? 0.995 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// ---------------------------------------------------------------------------
// The three-stage status card
// ---------------------------------------------------------------------------

enum NexlyThinkingPhase {
    case thinking, reasoning, search, generating, checking, answer, done
}

/// Thinking / Reasoning / Answer-or-Search. It is a sibling of the preamble
/// INSIDE the assistant card and stays mounted while the plan streams.
///
/// The third row is driven by real state: if the turn produced search sources
/// it says Search and the source count; otherwise it says Answer. The
/// Reasoning row shows a real sentence only when the provider streamed a
/// trace — otherwise it says so. There is no fabricated "High effort" line.
struct NexlyThinkingCard: View {
    var phase: NexlyThinkingPhase = .done
    var effort: String? = nil
    var isPlan: Bool = true
    var reasoningHint: String? = nil
    var searchSources: Int = 0
    var showStages: Bool = true

    private var thinkingSubtitle: String {
        if phase == .done { return "Request analyzed" }
        return isPlan ? "Analyzing your goals and priorities..." : "Understanding your request..."
    }

    private var reasoningSubtitle: String {
        if let reasoningHint, !reasoningHint.isEmpty { return reasoningHint }
        return "No reasoning trace exposed"
    }

    private var hasSearch: Bool { searchSources > 0 }
    private var finalTitle: String { hasSearch ? "Search" : "Answer" }
    private var finalSubtitle: String {
        if hasSearch {
            return "\(searchSources) source\(searchSources == 1 ? "" : "s") found"
        }
        if phase == .done { return isPlan ? "Plan ready" : "Answer ready" }
        return isPlan ? "Composing your plan..." : "Generating answer..."
    }
    private var finalActive: Bool {
        hasSearch ? phase == .search : phase != .done
    }

    private var liveTitle: String {
        switch phase {
        case .reasoning: return "Reasoning"
        case .search: return "Sources received"
        case .generating: return "Generating answer"
        case .checking: return "Rechecking answer"
        case .answer: return "Writing answer"
        default: return "Waiting for response"
        }
    }

    private var liveDetail: String {
        switch phase {
        case .reasoning: return reasoningHint.flatMap { $0.isEmpty ? nil : $0 } ?? "Reasoning received"
        case .search: return "\(searchSources) source\(searchSources == 1 ? "" : "s") available"
        case .generating: return "The response-generation call has started"
        case .checking: return "A consistency check requested a fresh draft"
        case .answer: return "Showing the response as it arrives"
        default: return "Request in progress · waiting for content"
        }
    }

    private var effortLabel: String? {
        switch effort?.lowercased() {
        case "low": return "Low effort"
        case "medium": return "Medium effort"
        case "high": return "High effort"
        case "xhigh": return "Extra-high effort"
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if phase != .done {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small).tint(NexlyInk.label)
                    VStack(alignment: .leading, spacing: 3) {
                        Text([liveTitle, effortLabel].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(NexlyInk.label)
                        Text(liveDetail).font(.system(size: 12)).foregroundStyle(NexlyInk.meta).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }.padding(10)
            } else {
            if showStages {
                row(icon: "sparkles", tone: .peach,
                    title: "Thinking", subtitle: thinkingSubtitle,
                    active: phase == .thinking)
                row(icon: "brain", tone: .lavender,
                    title: "Reasoning", subtitle: reasoningSubtitle,
                    active: phase == .reasoning)
            }
            row(icon: hasSearch ? "world-search" : "pencil",
                tone: hasSearch ? .blue : .peach,
                title: finalTitle, subtitle: finalSubtitle,
                active: finalActive)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Aero.elevatedSurface.opacity(phase == .done ? 0.24 : 0.32))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.58), lineWidth: 1)
        )
    }

    private func row(
        icon: String,
        tone: NexlyGlassTone,
        title: String,
        subtitle: String,
        active: Bool
    ) -> some View {
        HStack(spacing: 9) {
            NexlyGlassGlyphTile(name: icon, tone: tone, size: 24, glyphSize: 12, active: active)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(NexlyInk.label)
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(NexlyInk.meta)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 0)
    }
}

// ---------------------------------------------------------------------------
// The timetable
// ---------------------------------------------------------------------------

/// One glass card, icon-led rows, time stacked over activity, a closing line
/// and the timestamp at the trailing edge. This is the surface a plan fence
/// used to lose to a raw code block on iOS.
struct NexlyPlanCard: View {
    let plan: NexlyPlanData
    var open: Bool = false
    var fallbackTimestamp: String? = nil
    var conversationID: String? = nil
    @State private var doneRows: Set<String> = []
    @State private var preference: String? = nil

    private var stamp: String? {
        if let timestamp = plan.timestamp, !timestamp.isEmpty { return timestamp }
        guard let iso = fallbackTimestamp else { return nil }
        return NexlyClock.label(iso)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            NexlyInlineText(
                text: plan.title,
                fontSize: 12,
                glyphSize: 14,
                color: NexlyInk.title,
                // The sheet's title is only a hair larger than the rows; at the
                // narrower card width a bold title wrapped where the reference
                // stays on one line.
                weight: .medium
            )
            if plan.rows.isEmpty {
                skeleton
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(plan.rows) { row in
                        let key = "\(row.time)|\(row.text)"
                        let done = doneRows.contains(key)
                        Button {
                            var next = doneRows
                            if done { next.remove(key) } else { next.insert(key) }
                            withAnimation(.easeOut(duration: 0.16)) {
                                doneRows = next
                            }
                            NexlyPlanProgressStore.shared.save(
                                conversationID: conversationID,
                                plan: plan,
                                done: next,
                                preference: preference
                            )
                            syncRemoteProgress(done: next, preference: preference)
                            GSHaptics.select()
                        } label: {
                            HStack(alignment: .center, spacing: 10) {
                                NexlyGlassGlyphTile(
                                    name: row.icon,
                                    tone: row.tone,
                                    size: 24,
                                    glyphSize: 12
                                )
                                .opacity(done ? 0.55 : 1)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.time)
                                        .font(.system(size: 9.5, weight: .regular))
                                        .foregroundColor(NexlyInk.meta)
                                        .strikethrough(done)
                                        .lineLimit(1)
                                    NexlyInlineText(
                                        text: row.text,
                                        fontSize: 12.5,
                                        glyphSize: 13.5,
                                        color: done ? NexlyInk.meta : NexlyInk.row,
                                        weight: .regular,
                                        strikethrough: done
                                    )
                                }
                                Spacer(minLength: 8)
                                ZStack {
                                    if done {
                                        Circle().fill(NexlyGlassTone.peach.ink)
                                        NexlyGlyph(name: "check", size: 9, color: .white)
                                    } else {
                                        Circle().strokeBorder(
                                            NexlyInk.meta.opacity(0.38),
                                            lineWidth: 1
                                        )
                                    }
                                }
                                .frame(width: 16, height: 16)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(NexlyPlanRowPressStyle())
                        .accessibilityLabel("\(row.time), \(row.text)")
                        .accessibilityValue(done ? "Done" : "Not done")
                    }
                }
            }
            if plan.closing != nil || stamp != nil {
                HStack(alignment: .center, spacing: 4) {
                    if let closing = plan.closing {
                        NexlyInlineText(
                            text: closing,
                            fontSize: 12.5,
                            glyphSize: 12.5,
                            color: NexlyInk.row,
                            glyphColor: NexlyGlassTone.peach.ink,
                            weight: .regular
                        )
                        if let closingIcon = plan.closingIcon,
                           !closing.contains(where: { $0 == ":" }) {
                            NexlyGlyph(
                                name: closingIcon,
                                size: 12,
                                color: NexlyGlassTone.peach.ink
                            )
                        }
                    }
                    Spacer(minLength: 0)
                    if let stamp {
                        Text(stamp)
                            .font(.system(size: 9, weight: .regular))
                            .foregroundColor(NexlyInk.meta)
                    }
                }
            }
            HStack(spacing: 2) {
                Text("Was this plan helpful?")
                    .font(.system(size: 9.5))
                    .foregroundColor(NexlyInk.meta)
                Spacer(minLength: 0)
                feedbackButton("up", icon: "thumb-up")
                feedbackButton("down", icon: "thumb-down")
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .nexlyGlassCard(corner: 20)
        .accessibilityElement(children: .contain)
        .onAppear { restoreProgress() }
        .onChange(of: conversationID) { _ in restoreProgress() }
        .task(id: conversationID) { await restoreServerProgress() }
    }

    private func restoreProgress() {
        let store = NexlyPlanProgressStore.shared
        let fingerprint = store.fingerprint(for: plan)
        doneRows = store.load(conversationID: conversationID, fingerprint: fingerprint)
        preference = store.loadPreference(
            conversationID: conversationID,
            fingerprint: fingerprint
        )
    }

    /// The server is authoritative across devices; local state remains the
    /// offline fallback.
    private func restoreServerProgress() async {
        guard let conversationID, !conversationID.isEmpty else { return }
        guard let remote = try? await APIClient.shared.planProgress(conversationID: conversationID),
              remote.fingerprint == NexlyPlanProgressStore.shared.fingerprint(for: plan) else {
            return
        }
        doneRows = Set(remote.done)
        preference = remote.preference
        NexlyPlanProgressStore.shared.save(
            conversationID: conversationID,
            plan: plan,
            done: doneRows,
            preference: preference
        )
    }

    private func planProgressPayload(
        done: Set<String>,
        preference: String?
    ) -> PlanProgressPayload {
        PlanProgressPayload(
            fingerprint: NexlyPlanProgressStore.shared.fingerprint(for: plan),
            title: plan.title,
            items: plan.rows.map { row in
                PlanProgressItem(
                    key: "\(row.time)|\(row.text)",
                    label: row.time.isEmpty ? row.text : "\(row.time) — \(row.text)"
                )
            },
            done: Array(done),
            preference: preference,
            updatedAt: nil
        )
    }

    private func syncRemoteProgress(done: Set<String>, preference: String?) {
        guard let conversationID, !conversationID.isEmpty else { return }
        let payload = planProgressPayload(done: done, preference: preference)
        Task {
            _ = try? await APIClient.shared.savePlanProgress(
                conversationID: conversationID,
                payload: payload
            )
        }
    }

    private func feedbackButton(_ id: String, icon: String) -> some View {
        let selected = preference == id
        return Button {
            let next = selected ? nil : id
            preference = next
            NexlyPlanProgressStore.shared.save(
                conversationID: conversationID,
                plan: plan,
                done: doneRows,
                preference: next
            )
            syncRemoteProgress(done: doneRows, preference: next)
            GSHaptics.select()
        } label: {
            NexlyGlyph(
                name: icon,
                size: 14,
                color: selected
                    ? (id == "up" ? NexlyGlassTone.peach.ink : Color(red: 0.78, green: 0.43, blue: 0.49))
                    : NexlyInk.meta
            )
            .frame(width: 26, height: 26)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id == "up" ? "Mark plan helpful" : "Mark plan not helpful")
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: 11) {
                    Circle()
                        .fill(Aero.surface.opacity(0.55))
                        .frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 5) {
                        Capsule()
                            .fill(Aero.textMuted.opacity(0.16))
                            .frame(width: 76, height: 7)
                        Capsule()
                            .fill(Aero.textMuted.opacity(0.10))
                            .frame(width: index == 1 ? 188 : 148, height: 8)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

enum NexlyClock {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    static func label(_ iso: String) -> String? {
        guard let date = GSFormatters.date(from: iso) else { return nil }
        return formatter.string(from: date)
    }
}

// ---------------------------------------------------------------------------
// Pearlescent stage
// ---------------------------------------------------------------------------

/// The reference backdrop: warm pearl wash, four translucent bubbles and the
/// app's soft lotus in the lower-left. The wash and bubbles are drawn; the
/// lotus reuses the existing transparent asset so chat does not fork a second
/// illustration.
struct NexlyChatBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        Group {
            if settings.highContrast || contrast == .increased || reduceTransparency {
                Aero.background
            } else {
                decorativeBackdrop
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var decorativeBackdrop: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let artWidth = min(w, h * 0.85)
            ZStack {
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color(red: 0.090, green: 0.071, blue: 0.063),
                           Color(red: 0.106, green: 0.078, blue: 0.071)]
                        : [Color(red: 0.949, green: 0.875, blue: 0.953),
                           Color(red: 0.984, green: 0.878, blue: 0.941)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                // Daylight entering from the upper-left, as in the sheet.
                RadialGradient(
                    colors: [Color.white.opacity(scheme == .dark ? 0.05 : 0.18),
                             Color.clear],
                    center: UnitPoint(x: 0.12, y: 0.02),
                    startRadius: 0,
                    endRadius: artWidth * 0.9
                )
                bubble(size: artWidth * 0.92, x: w * 0.96, y: h * 0.10,
                       opacity: scheme == .dark ? 0.26 : 0.95)
                bubble(size: artWidth * 0.80, x: w * -0.03, y: h * 0.33,
                       opacity: scheme == .dark ? 0.22 : 0.82)
                bubble(size: artWidth * 0.60, x: w * 0.99, y: h * 0.80,
                       opacity: scheme == .dark ? 0.18 : 0.72)
                bubble(size: artWidth * 0.20, x: w * 0.78, y: h * 0.22,
                       opacity: scheme == .dark ? 0.14 : 0.55)
                Image("GSHomeLotusNew")
                    .resizable()
                    .scaledToFit()
                    .frame(width: artWidth * 1.18)
                    // Fade the asset itself, not a screen-wide overlay. The
                    // photograph's upper alpha ramp must not leave a seam.
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.30),
                            .init(color: .black, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .opacity(scheme == .dark ? 0.16 : 0.72)
                    .offset(x: -w * 0.34, y: h * 0.40)
                    .allowsHitTesting(false)
            }
            .frame(width: w, height: h)
            .clipped()
        }
    }

    /// A glass sphere, not a flat pastel disc: the body stays almost
    /// transparent, the colour lives in a thin refraction band, and a crisp
    /// white rim plus a specular crescent carry the read. The first render
    /// proved that a bright centre at high opacity looks like a sticker.
    ///
    /// The gradients and the crescent are named constants before the chain,
    /// since run 40116678867: eight overlays carrying inline gradient
    /// literals in one expression is past what the ios-native compile could
    /// type-check "in reasonable time" — the same class of failure Xcode
    /// named in the dock (run 40117076973). Each `let` is its own
    /// type-check unit, the chain then composes known types, and the paint
    /// order is the one the first render shipped — a split into body and
    /// crown sub-views would have reordered the refraction band under the
    /// crescent, and "no deviation" does not tolerate that either.
    private func bubble(size: CGFloat, x: CGFloat, y: CGFloat, opacity: Double) -> some View {
        let body = RadialGradient(
            colors: [
                Color.white.opacity(0.16),
                Color(red: 1.0, green: 0.84, blue: 0.76).opacity(0.34),
                Color(red: 0.90, green: 0.85, blue: 1.0).opacity(0.24),
                Color(red: 0.78, green: 0.91, blue: 1.0).opacity(0.12),
                Color.clear,
            ],
            center: UnitPoint(x: 0.40, y: 0.40),
            startRadius: 0,
            endRadius: size * 0.52
        )
        let rim = LinearGradient(
            colors: [
                Color.white.opacity(0.90),
                Color(red: 1.0, green: 0.78, blue: 0.84).opacity(0.36),
                Color(red: 0.77, green: 0.87, blue: 1.0).opacity(0.24),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let crescent = Circle()
            .trim(from: 0.60, to: 0.86)
            .stroke(Color.white.opacity(0.85),
                    style: StrokeStyle(lineWidth: size * 0.028, lineCap: .round))
            .padding(size * 0.10)
            .rotationEffect(.degrees(8))
        let broadGlint = Circle()
            .fill(Color.white.opacity(0.80))
            .frame(width: size * 0.22, height: size * 0.13)
            .blur(radius: 2)
            .offset(x: -size * 0.12, y: -size * 0.30)
        let pinGlint = Circle()
            .fill(Color.white.opacity(0.88))
            .frame(width: size * 0.055, height: size * 0.055)
            .offset(x: -size * 0.26, y: -size * 0.34)
        let band = RadialGradient(
            colors: [
                Color.clear,
                Color(red: 1.0, green: 0.80, blue: 0.88).opacity(0.20),
            ],
            center: .center,
            startRadius: size * 0.24,
            endRadius: size * 0.50
        )
        return Circle()
            .fill(body)
            .overlay(
                Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 7)
            )
            .overlay(
                Circle().strokeBorder(rim, lineWidth: 1.2)
            )
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                    .padding(size * 0.055)
            )
            .overlay(crescent)
            .overlay(broadGlint)
            .overlay(pinGlint)
            .overlay(Circle().fill(band))
            .frame(width: size, height: size)
            .shadow(color: Color(red: 0.95, green: 0.68, blue: 0.74).opacity(0.20),
                    radius: 12, y: 4)
            .position(x: x, y: y)
            .opacity(opacity)
    }
}
