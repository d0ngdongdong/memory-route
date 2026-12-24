import SwiftData
import SwiftUI

/// 순간을 남기거나 고친다. 사진은 다음 단계에서 추가하므로 지금은 메모가 필수다.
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
    @State private var isConfirmingDiscard = false
    @State private var isConfirmingDelete = false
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
                if moment != nil {
                    Section {
                        Button("순간 삭제", role: .destructive) { isConfirmingDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ivory)
            .navigationTitle(moment == nil ? "순간 남기기" : "순간 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if draft == original { dismiss() } else { isConfirmingDiscard = true }
                    }
                    .confirmationDialog("입력한 내용을 버릴까요?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("버리기", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(note.isEmpty)
                }
            }
            .alert("이 순간을 지울까요?", isPresented: $isConfirmingDelete) {
                Button("삭제", role: .destructive, action: delete)
                Button("취소", role: .cancel) {}
            } message: {
                Text("되돌릴 수 없어요.")
            }
            .onAppear { isNoteFocused = moment == nil && draft == original }
        }
        .interactiveDismissDisabled(draft != original)
        .failureAlert($failure)
    }

    private func save() {
        let placeName = draft.placeName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let moment {
            moment.note = note
            moment.placeName = placeName
            if isTimeEdited {
                moment.capturedAt = draft.capturedAt
                moment.timeZoneID = draft.timeZone.identifier
                moment.timeSource = .manual
            }
            moment.updatedAt = .now
        } else {
            let now = Date.now
            let new = Moment(
                capturedAt: isTimeEdited ? draft.capturedAt : now,
                timeZone: draft.timeZone,
                timeSource: isTimeEdited ? .manual : .current,
                placeName: placeName, note: note, now: now)
            context.insert(new)
            new.trip = trip
        }
        saveAndClose()
    }

    private func delete() {
        guard let moment else { return }
        context.delete(moment)
        saveAndClose()
    }

    private func saveAndClose() {
        do {
            try context.saveOrRollback()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
