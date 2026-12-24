import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Answers words that name no app with the Apple Intelligence model on the phone. No shortcut and no network needed, but it
/// knows nothing about today: no weather, no news.
enum Answer {
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    static func ask(_ said: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: """
                The request was lip-read and may contain wrong words; answer what was most likely meant. \
                Answer in one or two short sentences of plain text. If it needs live information, say you can't look that up.
                """)
            return try await session.respond(to: said).content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        throw SilentError(message: "Apple Intelligence isn't available on this iPhone")
    }
}
