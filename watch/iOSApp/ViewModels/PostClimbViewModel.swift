
import Combine
import Foundation

@MainActor
final class PostClimbViewModel: ObservableObject {
    @Published var srpe: Int?
    @Published var notes: String
    @Published var gym: GymReassignment?
    @Published private(set) var document: SessionDocument

    private let editor: any SessionEditing

    init(document: SessionDocument, editor: any SessionEditing) {
        self.document = document
        self.editor = editor
        srpe = document.payload.session.srpe
        notes = document.payload.session.notes ?? ""
    }

    func save() async throws {
        let fields = document.payload.session
        let ratingChange: FieldChange<Int> = srpe == fields.srpe ? .unchanged : srpe.map(FieldChange.set) ?? .clear
        let notesChange: FieldChange<String> = notes == (fields.notes ?? "") ? .unchanged : (notes.isEmpty ? .clear : .set(notes))
        document = try await editor.editSession(id: document.id, expectedRevision: document.localRevision,
                                                patch: SessionPatch(srpe: ratingChange, notes: notesChange, gym: gym))
    }
}
