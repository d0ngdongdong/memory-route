import SwiftData
import SwiftUI

/// 계획 블록을 만들거나 고친다. 이름(메모는 내용)만 필수다.
struct BlockEditor: View {
    let trip: Trip
    private let block: PlanBlock?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: BlockDraft
    @State private var original: BlockDraft
    @State private var isConfirmingDiscard = false
    @State private var isConfirmingDelete = false
    @State private var isWritingMoment = false
    @State private var failure: String?
    @FocusState private var isNameFocused: Bool

    init(trip: Trip, kind: BlockKind, day: LocalDay?) {
        var draft = BlockDraft(kind: kind)
        draft.start.day = day
        // 그날 있을 곳의 시간대를 짐작한다. 출발편의 도착지, 없으면 휴대폰 시간대다.
        let zone = Self.stayZone(trip)
        draft.start.timeZone = zone
        draft.end.timeZone = zone
        self.init(trip: trip, block: nil, draft: draft)
    }

    init(trip: Trip, role: BlockRole) {
        let block = trip.blocks.first { $0.role == role }
        var draft = BlockDraft(kind: .transport, role: role)
        if role == .departure {
            draft.end.timeZone = trip.blocks.first { $0.role == .return }?.start.timeZone ?? .current
        } else {
            draft.start.timeZone = Self.stayZone(trip)
            draft.end.timeZone = trip.blocks.first { $0.role == .departure }?.start.timeZone ?? .current
        }
        self.init(trip: trip, block: block, draft: block?.draft ?? draft)
    }

    init(trip: Trip, block: PlanBlock) {
        self.init(trip: trip, block: block, draft: block.draft)
    }

    private init(trip: Trip, block: PlanBlock?, draft: BlockDraft) {
        self.trip = trip
        self.block = block
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    private static func stayZone(_ trip: Trip) -> TimeZone {
        trip.blocks.first { $0.role == .departure }?.end.timeZone ?? .current
    }

    private var isTerminal: Bool { draft.role != .normal }

    private var defaultDay: LocalDay? {
        switch draft.role {
        case .departure: trip.period?.start
        case .return: trip.period?.end
        case .normal: nil
        }
    }

    private var navigationTitle: String {
        switch draft.role {
        case .departure: "출발"
        case .return: "복귀"
        case .normal: block == nil ? "\(draft.kind.title) 추가" : "\(draft.kind.title) 수정"
        }
    }

    private var linkURL: URL? {
        let text = draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text.contains("://") ? text : "https://" + text),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else { return nil }
        return url
    }

    var body: some View {
        NavigationStack {
            Form {
                if block != nil, draft.kind == .place { momentSection }
                nameSection
                switch draft.kind {
                case .place:
                    StopSection(title: "일정", stop: $draft.start, firstDay: trip.period?.start)
                    Section { locationLink($draft.start.place, label: "위치", fillsTitle: true) }
                case .lodging:
                    Section { locationLink($draft.start.place, label: "위치", fillsTitle: true) }
                    StopSection(title: "체크인", stop: $draft.start, firstDay: trip.period?.start)
                    if let checkin = draft.start.day {
                        StopSection(
                            title: "체크아웃", stop: $draft.end, firstDay: checkin.adding(days: 1), earliest: checkin,
                            needsDay: true)
                    }
                case .transport: transportSections
                case .note:
                    StopSection(title: "일정", stop: $draft.start, firstDay: trip.period?.start)
                }
                if draft.kind != .note { detailSection }
                if let block { deleteSection(block) }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ivory)
            .navigationTitle(navigationTitle)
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
                    Button("저장", action: save).disabled(!draft.canSave)
                }
            }
            // 체크인을 늦추면 체크아웃도 같은 만큼 미뤄 박 수를 지킨다.
            .onChange(of: draft.start.day) { old, new in
                guard draft.kind == .lodging, let old, let new, let out = draft.end.day else { return }
                draft.end.day = out.adding(days: new.days(since: old))
            }
            .onAppear { isNameFocused = block == nil && !isTerminal && draft == original }
        }
        .interactiveDismissDisabled(draft != original)
        .sheet(isPresented: $isWritingMoment) {
            if let block { MomentEditor(trip: trip, moment: nil, planBlock: block) }
        }
        .failureAlert($failure)
    }

    @ViewBuilder
    private var momentSection: some View {
        Section {
            Button("순간 남기기", systemImage: "square.and.pencil") { isWritingMoment = true }
                .foregroundStyle(Color.brown80)
                .disabled(draft != original)
        } footer: {
            if draft != original {
                Text("고친 내용을 먼저 저장해 주세요.")
            } else if let count = block?.moments.count, count > 0 {
                Text("이곳에서 남긴 순간이 \(count)개 있어요.")
            }
        }
    }

    @ViewBuilder
    private var nameSection: some View {
        Section {
            switch draft.kind {
            case .place: TextField("장소 이름", text: $draft.title).focused($isNameFocused)
            case .lodging: TextField("숙소 이름", text: $draft.title).focused($isNameFocused)
            case .transport:
                TextField(isTerminal ? "편명이나 이름 (선택)" : "이름 (예: TGV 6607)", text: $draft.title)
                    .focused($isNameFocused)
                Picker("교통수단", selection: $draft.mode) {
                    Text("선택 안 함").tag(TransportMode?.none)
                    ForEach(TransportMode.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
            case .note:
                TextField("메모", text: $draft.note, axis: .vertical).lineLimit(4...).focused($isNameFocused)
            }
        }
    }

    @ViewBuilder
    private var transportSections: some View {
        StopSection(
            title: "출발", stop: $draft.start, firstDay: defaultDay ?? trip.period?.start,
            placeLabel: "출발지", missingDayNote: defaultDay.map { "날짜를 정하지 않으면 \(Format.shortDay($0))에 보여줘요." }
        ) { locationLink($draft.start.place, label: "출발 위치", zone: $draft.start.timeZone) }
        StopSection(
            title: "도착", stop: $draft.end, firstDay: draft.start.day ?? defaultDay ?? trip.period?.start,
            placeLabel: "도착지", missingDayNote: "날짜를 정하지 않으면 출발한 날로 봐요.",
            warning: draft.arrivesTooEarly(defaultDay: defaultDay)
                ? "도착이 출발보다 빨라요. 날짜와 시간대를 확인해 주세요." : nil
        ) { locationLink($draft.end.place, label: "도착 위치", zone: $draft.end.timeZone) }
    }

    @ViewBuilder
    private var detailSection: some View {
        Section {
            TextField("예약 번호 (선택)", text: $draft.confirmationCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            TextField("링크 (선택)", text: $draft.link)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if let linkURL { Link("링크 열기", destination: linkURL).foregroundStyle(Color.brown80) }
            TextField("메모 (선택)", text: $draft.note, axis: .vertical).lineLimit(2...)
        }
    }

    private func deleteSection(_ block: PlanBlock) -> some View {
        Section {
            Button(isTerminal ? "내용 비우기" : "블록 삭제", role: .destructive) { isConfirmingDelete = true }
        }
        .alert(isTerminal ? "내용을 비울까요?" : "이 블록을 지울까요?", isPresented: $isConfirmingDelete) {
            Button(isTerminal ? "비우기" : "삭제", role: .destructive) { delete(block) }
            Button("취소", role: .cancel) {}
        } message: {
            Text(block.moments.isEmpty ? "되돌릴 수 없어요."
                 : "되돌릴 수 없어요. 이곳에서 남긴 순간 \(block.moments.count)개는 기록에 그대로 남아요.")
        }
    }

    /// 지도에서 고르면 비어 있는 이름을 채우고, 교통편이면 그곳의 시간대도 맞춘다.
    private func locationLink(
        _ place: Binding<PlanPlace>, label: String, fillsTitle: Bool = false, zone: Binding<TimeZone>? = nil
    ) -> some View {
        NavigationLink {
            LocationPicker(initial: place.wrappedValue.coordinate, address: place.wrappedValue.address) { pick in
                place.wrappedValue.coordinate = pick?.coordinate
                place.wrappedValue.address = pick?.place.address ?? ""
                guard let found = pick?.place else { return }
                if fillsTitle {
                    if draft.title.isEmpty { draft.title = found.name }
                    if draft.start.time == nil, draft.end.time == nil, let timeZone = found.timeZone {
                        draft.start.timeZone = timeZone
                        draft.end.timeZone = timeZone
                    }
                } else {
                    if place.wrappedValue.name.isEmpty { place.wrappedValue.name = found.name }
                    if let timeZone = found.timeZone { zone?.wrappedValue = timeZone }
                }
            }
        } label: {
            LabeledContent(label, value: place.wrappedValue.coordinate == nil ? "없음"
                           : place.wrappedValue.address.isEmpty ? "위치 저장됨" : place.wrappedValue.address)
        }
    }

    private func save() {
        do {
            if isTerminal, !draft.normalized().hasContent, draft.start.day == nil {
                // 아무것도 적지 않은 출발·복귀는 저장하지 않는다.
                if let block { try context.deleteBlock(block) }
            } else {
                try context.saveBlock(block, in: trip, draft)
            }
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func delete(_ block: PlanBlock) {
        do {
            try context.deleteBlock(block)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// 날짜와 시각을 각각 켜고 끌 수 있는 칸.
private struct StopSection<Location: View>: View {
    let title: String
    @Binding var stop: PlanStop
    /// 날짜를 켰을 때 처음 보일 값.
    let firstDay: LocalDay?
    var earliest: LocalDay?
    /// 체크아웃처럼 날짜가 있어야 시각도 뜻이 있을 때.
    var needsDay = false
    var placeLabel: String?
    var missingDayNote: String?
    var warning: String?
    @ViewBuilder var location: Location

    private var hasDay: Binding<Bool> {
        Binding { stop.day != nil } set: { stop.day = $0 ? firstDay ?? LocalDay(.now, in: .current) : nil }
    }

    private var hasTime: Binding<Bool> {
        Binding { stop.time != nil } set: { stop.time = $0 ? LocalTime(hour: 10, minute: 0) : nil }
    }

    /// 달력의 '오늘'이 맞도록 휴대폰 시간대에서 고른다. 저장하는 값은 날짜뿐이다.
    private var day: Binding<Date> {
        Binding { (stop.day ?? LocalDay(.now, in: .current)).noon(in: .current) } set: { stop.day = LocalDay($0, in: .current) }
    }

    /// 서머타임으로 없는 시각이 생기지 않게 GMT에서 고른다.
    private var time: Binding<Date> {
        Binding {
            (stop.time ?? LocalTime(hour: 10, minute: 0)).date(on: LocalDay(rawValue: "2026-01-01")!, in: .gmt)
        } set: { stop.time = LocalTime($0, in: .gmt) }
    }

    var body: some View {
        Section {
            if let placeLabel {
                TextField("\(placeLabel) (선택)", text: $stop.place.name)
                location
            }
            Toggle("날짜", isOn: hasDay)
            if stop.day != nil {
                DatePicker(
                    "\(title) 날짜", selection: day, in: (earliest.map { LocalTime(hour: 0, minute: 0).date(on: $0, in: .current) } ?? .distantPast)...,
                    displayedComponents: .date)
            }
            if !needsDay || stop.day != nil {
                Toggle("시각", isOn: hasTime)
                if stop.time != nil {
                    DatePicker("\(title) 시각", selection: time, displayedComponents: .hourAndMinute)
                        .environment(\.timeZone, .gmt)
                    NavigationLink {
                        TimeZonePicker(selection: $stop.timeZone)
                    } label: {
                        LabeledContent("시간대", value: Format.city(stop.timeZone))
                    }
                }
            }
        } header: {
            Text(title)
        } footer: {
            if let warning {
                Text(warning).foregroundStyle(.red)
            } else if stop.day == nil, let missingDayNote {
                Text(missingDayNote)
            }
        }
    }
}

private extension StopSection where Location == EmptyView {
    init(title: String, stop: Binding<PlanStop>, firstDay: LocalDay?, earliest: LocalDay? = nil, needsDay: Bool = false) {
        self.init(
            title: title, stop: stop, firstDay: firstDay, earliest: earliest, needsDay: needsDay,
            placeLabel: nil, missingDayNote: nil) { EmptyView() }
    }
}
