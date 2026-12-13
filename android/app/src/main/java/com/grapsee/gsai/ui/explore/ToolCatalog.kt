package com.grapsee.gsai.ui.explore

/**
 * WHAT A TOOL ACTUALLY IS.
 *
 * Every card in Explore used to jump straight into a conversation with a
 * pre-written prompt. That is a real action, but it answers a question the
 * reader has not asked yet: they tapped "Image Studio" to find out what it
 * does, and the app replied with a paragraph already in the composer.
 *
 * This catalogue is the missing middle. For each tool: what it is for, the
 * three moves it makes, and three openings short enough to read before
 * choosing one. The page around it is [ToolDetailScreen]; the examples start
 * the conversation, so the page never becomes a wall between the reader and
 * the thing they came for.
 *
 * The Discover mock's four cards are aliases, not separate tools: "Code
 * Helper" and "Code Assistant" are the same capability with different copy,
 * and giving them separate pages would drift the two mocks apart.
 */
data class ToolDetail(
    /** Two sentences on what the tool is for — not a feature list. */
    val blurb: String,
    /** The three moves it makes, in the order it makes them. */
    val steps: List<String>,
    /** Openings the reader can start from without writing their own. */
    val examples: List<String>,
    /** Tool ids that work well after this one. */
    val pairs: List<String>,
)

object ToolCatalog {

    /** The Discover cards point at the canonical tool behind them. */
    private val aliases = mapOf(
        "discover-image-studio" to "image-studio",
        "discover-voice" to "voice-assistant",
        "discover-writing" to "writing-assistant",
        "discover-code" to "code-assistant",
    )

    fun canonicalId(id: String): String = aliases[id] ?: id

    /** The card that was tapped, whichever catalogue it came from. */
    fun tool(id: String): ExploreTool? {
        val canonical = canonicalId(id)
        return ExploreCatalog.tools.firstOrNull { it.id == canonical }
            ?: ExploreCatalog.discoverFeatured.firstOrNull { it.id == id }
    }

    fun detail(id: String): ToolDetail? = details[canonicalId(id)]

    /** Related tools that exist in this build, in the order they were listed. */
    fun pairs(id: String): List<ExploreTool> =
        (detail(id)?.pairs ?: emptyList())
            .mapNotNull { tool(it) }
            .filter { it.id != canonicalId(id) }
            .distinctBy { it.id }

    private val details: Map<String, ToolDetail> = mapOf(
        "image-studio" to ToolDetail(
            blurb = "Describe your subject, mood and style in chat. Ask for three prompts to use in an image generator.",
            steps = listOf(
                "Describe the subject, mood and style.",
                "Ask for three variations.",
                "Ask for a rewrite of the one you like — same idea, different era or lens.",
            ),
            examples = listOf(
                "A quiet photo of a bookshop in the rain, warm window light",
                "Product shot of a ceramic mug on linen, soft morning sun",
                "An illustrated poster for a night market, two colours only",
            ),
            pairs = listOf("logo-maker", "video-generator"),
        ),
        "video-generator" to ToolDetail(
            blurb = "Plan a short video in chat. Ask for a shot list, narration and on-screen text for each scene.",
            steps = listOf(
                "Say what the video is for and who is watching.",
                "Ask for a shot-by-shot outline with rough timings.",
                "Take the list to any editor, or ask for a tighter cut.",
            ),
            examples = listOf(
                "A 30-second launch teaser for a note-taking app",
                "A one-minute explainer for a community bike-repair workshop",
                "A six-shot product demo for a coffee subscription",
            ),
            pairs = listOf("image-studio", "writing-assistant"),
        ),
        "voice-assistant" to ToolDetail(
            blurb = "Paste a draft of your introduction or speech. Ask for edits and feedback on clarity and tone.",
            steps = listOf(
                "Write the introduction or the pitch the way you would say it.",
                "Ask for a shorter version in your voice.",
                "Ask for delivery notes: pace, pauses, which word carries the sentence.",
            ),
            examples = listOf(
                "Tighten my 40-second conference introduction",
                "Make this toast sound spoken, not written",
                "Give me three ways to open a podcast episode",
            ),
            pairs = listOf("writing-assistant", "study-plan"),
        ),
        "code-assistant" to ToolDetail(
            blurb = "Describe your project and programming language. Ask for a step-by-step explanation of a change or bug.",
            steps = listOf(
                "Describe the bug or the feature, and the stack.",
                "Work through one change at a time.",
                "Ask for the reason behind each suggested change.",
            ),
            examples = listOf(
                "Why does my Compose list lose scroll position on rotation?",
                "Add retry with backoff to this Kotlin HTTP call",
                "Explain what this Swift closure is capturing",
            ),
            pairs = listOf("doc-summary", "writing-assistant"),
        ),
        "writing-assistant" to ToolDetail(
            blurb = "Paste a draft and describe the tone you want. Ask for edits to grammar and flow with a list of changes.",
            steps = listOf(
                "Paste the text you want edited.",
                "Say how heavy the edit should be: light touch or full restructure.",
                "Read the change list, not only the result.",
            ),
            examples = listOf(
                "Tighten this email without making it cold",
                "Make this paragraph plainer for a general reader",
                "Cut 20% from this product description",
            ),
            pairs = listOf("doc-summary", "voice-assistant"),
        ),
        "study-plan" to ToolDetail(
            blurb = "Share your subject, deadline and available hours. Ask for a study schedule with time for review.",
            steps = listOf(
                "Give the subject, the deadline and the weekly hours.",
                "Ask for a day-by-day plan with one review session per week.",
                "Ask it to re-plan when a week goes wrong — that is expected, not failure.",
            ),
            examples = listOf(
                "Six weeks of Spanish, five hours a week",
                "Pass a statistics exam in three weeks",
                "Learn enough Rust to read a codebase in a month",
            ),
            pairs = listOf("doc-summary", "code-assistant"),
        ),
        "logo-maker" to ToolDetail(
            blurb = "Describe the name, mood and intended use of your logo. Ask for three written concepts to discuss with a designer.",
            steps = listOf(
                "Say the name, the feeling, and where the mark will live.",
                "Ask for three concepts, each with shape, weight and colour.",
                "Ask for a tighter version of the one you like.",
            ),
            examples = listOf(
                "A calm logo for a sleep app called Hush",
                "A bold mark for a youth football club",
                "Something hand-drawn for a bakery named after my grandmother",
            ),
            pairs = listOf("image-studio", "writing-assistant"),
        ),
        "trip-planner" to ToolDetail(
            blurb = "Share a destination, dates and pace. Ask for a daily itinerary with meals and breaks.",
            steps = listOf(
                "Say where, when, and how fast you want to move.",
                "Ask for a day-by-day plan with one anchor per day.",
                "Ask for the rainy-day version before you need it.",
            ),
            examples = listOf(
                "Four days in Lisbon in November, slow pace",
                "A weekend in Kyoto with one temple a day",
                "Ten days in Vietnam with two teenagers",
            ),
            pairs = listOf("doc-summary", "study-plan"),
        ),
        "doc-summary" to ToolDetail(
            blurb = "Paste or attach a document. Ask for five key points, important figures and follow-up questions.",
            steps = listOf(
                "Paste the text or attach the file.",
                "Ask for a five-bullet summary and the key figures.",
                "Ask for the questions the document avoids.",
            ),
            examples = listOf(
                "Summarise this tenancy agreement",
                "Pull the numbers out of this quarterly report",
                "What is this contract asking me to agree to?",
            ),
            pairs = listOf("writing-assistant", "study-plan"),
        ),
    )
}
