import SwiftUI

enum GsArt {
    case bloom, conversation, search, offline, error, library, voice
    case success, privacy, archive, notifications
    case video, clarity, reflection, lotus, pearl
    case lotusOrb
}

struct GsArtwork: View {
    var art: GsArt
    var size: CGFloat = 120
    var label: String = "GS illustration"

    @ViewBuilder
    private var illustration: some View {
        switch art {
        case .bloom: Image("GSArtBloom").resizable().scaledToFit()
        case .conversation: Image("GSArtConversation").resizable().scaledToFit()
        case .search: Image("GSArtSearch").resizable().scaledToFit()
        case .offline: Image("GSArtOffline").resizable().scaledToFit()
        case .error: Image("GSArtError").resizable().scaledToFit()
        case .library: Image("GSArtLibrary").resizable().scaledToFit()
        case .voice: Image("GSArtVoice").resizable().scaledToFit()
        case .success: Image("GSArtSuccess").resizable().scaledToFit()
        case .privacy: Image("GSArtPrivacy").resizable().scaledToFit()
        case .archive: Image("GSArtArchive").resizable().scaledToFit()
        case .notifications: Image("GSArtNotifications").resizable().scaledToFit()
        case .video: Image("GSArtVideo").resizable().scaledToFit()
        case .clarity: Image("GSArtClarity").resizable().scaledToFit()
        case .reflection: Image("GSArtReflection").resizable().scaledToFit()
        case .lotus: Image("GSArtLotus").resizable().scaledToFit()
        case .pearl: Image("GSArtPearl").resizable().scaledToFit()
        case .lotusOrb: Image("GSArtClarity").resizable().scaledToFit()
        }
    }

    var body: some View {
        illustration
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isImage)
    }
}
