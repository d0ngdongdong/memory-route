import SwiftData
import SwiftUI

/// 여행을 만들거나 고친다. 제목만 필수다.
struct TripEditor: View {
    private struct Draft: Equatable {
        var title = ""
        var subtitle = ""
        var hasPeriod = false
        var start = Date.now
        var end = Date.now
    }

    let trip: Trip?
    var onSave: (Trip) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft
    @State private var original: Draft
    @State private var isConfirmingDiscard = false
    @State private var failure: String?
    @FocusState private var isTitleFocused: Bool

    /// `startsWithPeriod`는 기간을 바로 정하려고 열었을 때 켠다.
    init(trip: Trip?, startsWithPeriod: Bool = false, onSave: @escaping (Trip) -> Void = { _ in }) {
        self.trip = trip
        self.onSave = onSave
        var draft = Draft()
        if let trip {
            draft.title = trip.title
            draft.subtitle = trip.subtitle
            if let period = trip.period {
                draft.hasPeriod = true
                draft.start = period.start.noon(in: .current)
                draft.end = period.end.noon(in: .current)
            }
        }
        _original = State(initialValue: draft)
        if startsWithPeriod { draft.hasPeriod = true }
        _draft = State(initialValue: draft)
    }

    private var title: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("여행 제목", text: $draft.title)
                        .focused($isTitleFocused)
                    TextField("한 줄 소개 (선택)", text: $draft.subtitle)
                }
                Section {
                    Toggle("기간 정하기", isOn: $draft.hasPeriod)
                    if draft.hasPeriod {
                        DatePicker("시작일", selection: $draft.start, displayedComponents: .date)
                        DatePicker("종료일", selection: $draft.end, in: draft.start..., displayedComponents: .date)
                    }
                } footer: {
                    Text("기간은 나중에 정해도 돼요.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ivory)
            .navigationTitle(trip == nil ? "여행 만들기" : "여행 수정")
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
                    Button("저장", action: save).disabled(title.isEmpty)
                }
            }
            .onChange(of: draft.start) { _, start in
                if draft.end < start { draft.end = start }
            }
            .onAppear { isTitleFocused = trip == nil }
        }
        .interactiveDismissDisabled(draft != original)
        .failureAlert($failure)
    }

    private func save() {
        let subtitle = draft.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let period = draft.hasPeriod
            ? TripPeriod(start: LocalDay(draft.start, in: .current), end: LocalDay(draft.end, in: .current))
            : nil
        let saved: Trip
        if let trip {
            trip.title = title
            trip.subtitle = subtitle
            trip.period = period
            trip.updatedAt = .now
            saved = trip
        } else {
            saved = Trip(title: title, subtitle: subtitle, period: period)
            context.insert(saved)
        }
        do {
            try context.saveOrRollback()
            onSave(saved)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
