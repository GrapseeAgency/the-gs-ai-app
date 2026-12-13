import SwiftUI

/// WHAT A TOOL ACTUALLY IS — iOS twin of `ToolCatalog.kt`.
///
/// Every card in Explore used to jump straight into a conversation with a
/// pre-written prompt. That is a real action, but it answers a question the
/// reader has not asked yet: they tapped "Image Studio" to find out what it
/// does, and the app replied with a paragraph already in the composer.
///
/// This catalogue is the missing middle: what the tool is for, the three moves
/// it makes, and three openings short enough to read before choosing one.
struct ToolDetail {
    /// Two sentences on what the tool is for — not a feature list.
    let blurb: String
    /// The three moves it makes, in the order it makes them.
    let steps: [String]
    /// Openings the reader can start from without writing their own.
    let examples: [String]
    /// Tool ids that work well after this one.
    let pairs: [String]
}

enum ToolCatalog {

    /// The Discover cards point at the canonical tool behind them.
    private static let aliases: [String: String] = [
        "discover-image-studio": "image-studio",
        "discover-voice": "voice-assistant",
        "discover-writing": "writing-assistant",
        "discover-code": "code-assistant",
    ]

    static func canonicalID(_ id: String) -> String { aliases[id] ?? id }

    /// The card that was tapped, whichever catalogue it came from.
    static func tool(_ id: String) -> ExploreTool? {
        let canonical = canonicalID(id)
        return ExploreCatalog.tools.first { $0.id == canonical }
            ?? ExploreCatalog.discoverFeatured.first { $0.id == id }
    }

    static func detail(_ id: String) -> ToolDetail? { details[canonicalID(id)] }

    /// Related tools that exist in this build, in the order they were listed.
    static func pairs(_ id: String) -> [ExploreTool] {
        let selfID = canonicalID(id)
        var seen = Set<String>()
        return (detail(id)?.pairs ?? [])
            .compactMap { tool($0) }
            .filter { $0.id != selfID && seen.insert($0.id).inserted }
    }

    private static let details: [String: ToolDetail] = [
        "image-studio": ToolDetail(
            blurb: "Describe your subject, mood and style in chat. Ask for three prompts to use in an image generator.",
            steps: [
                "Describe the subject, mood and style.",
                "Ask for three variations.",
                "Ask for a rewrite of the one you like — same idea, different era or lens.",
            ],
            examples: [
                "A quiet photo of a bookshop in the rain, warm window light",
                "Product shot of a ceramic mug on linen, soft morning sun",
                "An illustrated poster for a night market, two colours only",
            ],
            pairs: ["logo-maker", "video-generator"]
        ),
        "video-generator": ToolDetail(
            blurb: "Plan a short video in chat. Ask for a shot list, narration and on-screen text for each scene.",
            steps: [
                "Say what the video is for and who is watching.",
                "Ask for a shot-by-shot outline with rough timings.",
                "Take the list to any editor, or ask for a tighter cut.",
            ],
            examples: [
                "A 30-second launch teaser for a note-taking app",
                "A one-minute explainer for a community bike-repair workshop",
                "A six-shot product demo for a coffee subscription",
            ],
            pairs: ["image-studio", "writing-assistant"]
        ),
        "voice-assistant": ToolDetail(
            blurb: "Paste a draft of your introduction or speech. Ask for edits and feedback on clarity and tone.",
            steps: [
                "Write the introduction or the pitch the way you would say it.",
                "Ask for a shorter version in your voice.",
                "Ask for delivery notes: pace, pauses, which word carries the sentence.",
            ],
            examples: [
                "Tighten my 40-second conference introduction",
                "Make this toast sound spoken, not written",
                "Give me three ways to open a podcast episode",
            ],
            pairs: ["writing-assistant", "study-plan"]
        ),
        "code-assistant": ToolDetail(
            blurb: "Describe your project and programming language. Ask for a step-by-step explanation of a change or bug.",
            steps: [
                "Describe the bug or the feature, and the stack.",
                "Work through one change at a time.",
                "Ask for the reason behind each suggested change.",
            ],
            examples: [
                "Why does my Compose list lose scroll position on rotation?",
                "Add retry with backoff to this Kotlin HTTP call",
                "Explain what this Swift closure is capturing",
            ],
            pairs: ["doc-summary", "writing-assistant"]
        ),
        "writing-assistant": ToolDetail(
            blurb: "Paste a draft and describe the tone you want. Ask for edits to grammar and flow with a list of changes.",
            steps: [
                "Paste the text you want edited.",
                "Say how heavy the edit should be: light touch or full restructure.",
                "Read the change list, not only the result.",
            ],
            examples: [
                "Tighten this email without making it cold",
                "Make this paragraph plainer for a general reader",
                "Cut 20% from this product description",
            ],
            pairs: ["doc-summary", "voice-assistant"]
        ),
        "study-plan": ToolDetail(
            blurb: "Share your subject, deadline and available hours. Ask for a study schedule with time for review.",
            steps: [
                "Give the subject, the deadline and the weekly hours.",
                "Ask for a day-by-day plan with one review session per week.",
                "Ask it to re-plan when a week goes wrong — that is expected, not failure.",
            ],
            examples: [
                "Six weeks of Spanish, five hours a week",
                "Pass a statistics exam in three weeks",
                "Learn enough Rust to read a codebase in a month",
            ],
            pairs: ["doc-summary", "code-assistant"]
        ),
        "logo-maker": ToolDetail(
            blurb: "Describe the name, mood and intended use of your logo. Ask for three written concepts to discuss with a designer.",
            steps: [
                "Say the name, the feeling, and where the mark will live.",
                "Ask for three concepts, each with shape, weight and colour.",
                "Ask for a tighter version of the one you like.",
            ],
            examples: [
                "A calm logo for a sleep app called Hush",
                "A bold mark for a youth football club",
                "Something hand-drawn for a bakery named after my grandmother",
            ],
            pairs: ["image-studio", "writing-assistant"]
        ),
        "trip-planner": ToolDetail(
            blurb: "Share a destination, dates and pace. Ask for a daily itinerary with meals and breaks.",
            steps: [
                "Say where, when, and how fast you want to move.",
                "Ask for a day-by-day plan with one anchor per day.",
                "Ask for the rainy-day version before you need it.",
            ],
            examples: [
                "Four days in Lisbon in November, slow pace",
                "A weekend in Kyoto with one temple a day",
                "Ten days in Vietnam with two teenagers",
            ],
            pairs: ["doc-summary", "study-plan"]
        ),
        "doc-summary": ToolDetail(
            blurb: "Paste or attach a document. Ask for five key points, important figures and follow-up questions.",
            steps: [
                "Paste the text or attach the file.",
                "Ask for a five-bullet summary and the key figures.",
                "Ask for the questions the document avoids.",
            ],
            examples: [
                "Summarise this tenancy agreement",
                "Pull the numbers out of this quarterly report",
                "What is this contract asking me to agree to?",
            ],
            pairs: ["writing-assistant", "study-plan"]
        ),
    ]
}
