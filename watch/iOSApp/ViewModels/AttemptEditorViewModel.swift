
import Combine
import Foundation

@MainActor
final class AttemptEditorViewModel: ObservableObject {
    @Published var patch = AttemptPatch()
    @Published private(set) var document: SessionDocument
    let attemptID: String
    private let editor: any SessionEditing

    init(document: SessionDocument, attemptID: String, editor: any SessionEditing) {
        self.document = document
        self.attemptID = attemptID
        self.editor = editor
    }

    func save() async throws {
        document = try await editor.editAttempt(sessionID: document.id, attemptID: attemptID,
                                                 expectedRevision: document.localRevision, patch: patch)
        patch = AttemptPatch()
    }

    func setUndone(_ undone: Bool) async throws {
        document = try await editor.setUndone(sessionID: document.id, attemptID: attemptID,
                                               undone: undone, expectedRevision: document.localRevision)
    }
}
