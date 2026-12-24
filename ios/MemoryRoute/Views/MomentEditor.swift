import SwiftData
import SwiftUI

/// 순간을 남기거나 고친다. 메모, 사진, 영상 중 하나만 있으면 저장할 수 있다.
struct MomentEditor: View {
    private struct Draft: Equatable {
        var note = ""
        var placeName = ""
        var capturedAt = Date.now
        var timeZone = TimeZone.current
    }

    let trip: Trip
    let moment: Moment?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft
    @State private var original: Draft
    @State private var attachments: [Attachment]
    private let originalAttachmentIDs: [UUID]
    @State private var isConfirmingDiscard = false
    @State private var failure: String?
    @FocusState private var isNoteFocused: Bool

    init(trip: Trip, moment: Moment?) {
        self.trip = trip
        self.moment = moment
        var draft = Draft()
        if let moment {
            draft.note = moment.note
            draft.placeName = moment.placeName
            draft.capturedAt = moment.capturedAt
            draft.timeZone = moment.timeZone
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        let attachments = (moment?.sortedMedia ?? []).map { Attachment(id: $0.id, state: .existing($0)) }
        _attachments = State(initialValue: attachments)
        originalAttachmentIDs = attachments.map(\.id)
    }

    private var isChanged: Bool { draft != original || attachments.map(\.id) != originalAttachmentIDs }

    private var canSave: Bool {
        !attachments.contains(where: \.isLoading)
            && (!note.isEmpty || attachments.contains { $0.input != nil })
    }

    /// 사진을 불러오는 중이거나 실패했을 때, 저장하면 어떻게 되는지 알려준다.
    private var attachmentNotice: String? {
        if attachments.contains(where: \.isLoading) { return "사진을 준비하고 있어요." }
        let reasons = attachments.compactMap { if case .failed(let reason) = $0.state { reason } else { nil } }
        guard let reason = reasons.first else { return nil }
        return "\(reason) 불러오지 못한 \(reasons.count)개는 저장되지 않아요. 나중에 다시 추가할 수 있어요."
    }

    private var note: String { draft.note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isTimeEdited: Bool {
        draft.capturedAt != original.capturedAt || draft.timeZone != original.timeZone
    }

    /// 시간대를 바꿔도 화면의 현지 시각은 그대로 둔다.
    private var timeZone: Binding<TimeZone> {
        Binding {
            draft.timeZone
        } set: { new in
            draft.capturedAt = draft.capturedAt.keepingWallClock(from: draft.timeZone, to: new)
            draft.timeZone = new
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AttachmentStrip(attachments: $attachments)
                } footer: {
                    if let attachmentNotice { Text(attachmentNotice) }
                }
                Section {
                    TextField("이 순간을 적어 보세요", text: $draft.note, axis: .vertical)
                        .lineLimit(5...)
                        .focused($isNoteFocused)
                }
                Section {
                    TextField("장소 이름 (선택)", text: $draft.placeName)
                }
                Section {
                    DisclosureGroup("시간 직접 정하기") {
                        DatePicker("현지 시각", selection: $draft.capturedAt)
                            .environment(\.timeZone, draft.timeZone)
                        NavigationLink {
                            TimeZonePicker(selection: timeZone)
                        } label: {
                            LabeledContent("시간대", value: Format.city(draft.timeZone))
                        }
                    }
                } footer: {
                    if moment == nil && !isTimeEdited { Text("정하지 않으면 저장할 때의 시간으로 남겨요.") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ivory)
            .navigationTitle(moment == nil ? "순간 남기기" : "순간 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if !isChanged { dismiss() } else { isConfirmingDiscard = true }
                    }
                    .confirmationDialog("입력한 내용을 버릴까요?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("버리기", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(!canSave)
                }
            }
            .onAppear { isNoteFocused = moment == nil && !isChanged }
        }
        .interactiveDismissDisabled(isChanged)
        .failureAlert($failure)
    }

    private func save() {
        let input = MomentInput(
            note: note, placeName: draft.placeName.trimmingCharacters(in: .whitespacesAndNewlines),
            time: isTimeEdited ? (draft.capturedAt, draft.timeZone, .manual) : nil,
            media: attachments.compactMap(\.input))
        do {
            try context.saveMoment(moment, in: trip, input)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
