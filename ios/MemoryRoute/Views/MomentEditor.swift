import SwiftData
import SwiftUI

/// 순간을 남기거나 고친다. 메모, 사진, 영상 중 하나만 있으면 저장할 수 있다.
struct MomentEditor: View {
    private struct Draft: Equatable {
        var note = ""
        var placeName = ""
        var capturedAt = Date.now
        var timeZone = TimeZone.current
        var timeSource = TimeSource.current
        var location: MomentLocation?
        /// 직접 지운 위치는 자동으로 다시 채우지 않는다.
        var isLocationManual = false
    }

    /// 시간과 위치를 가져올 사진.
    private enum Source: Equatable {
        case loading, none
        case photo(UUID, PhotoInfo)
    }

    let trip: Trip
    let moment: Moment?
    /// 장소 블록에서 시작했으면 그 블록.
    let planBlock: PlanBlock?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft
    @State private var original: Draft
    @State private var attachments: [Attachment]
    private let originalAttachmentIDs: [UUID]
    /// 사진의 촬영지를 찾는 중. 끝나야 시간대가 정해진다.
    @State private var isLookingUp = false
    /// 시간대를 몰라 휴대폰 시간대로 넣은 사진.
    @State private var unsureInfo: PhotoInfo?
    /// 지금 시간을 가져온 사진.
    @State private var timeInfo: PhotoInfo?
    /// 자동으로 채우기를 마친 사진. 위치 화면에서 돌아왔을 때 다시 채우지 않는다.
    @State private var autofilled: Source?
    @State private var isTimeExpanded = false
    @State private var isConfirmingDiscard = false
    @State private var failure: String?
    @FocusState private var isNoteFocused: Bool

    init(trip: Trip, moment: Moment?, planBlock: PlanBlock? = nil) {
        self.trip = trip
        self.planBlock = planBlock
        self.moment = moment
        var draft = Draft()
        if let moment {
            draft.note = moment.note
            draft.placeName = moment.placeName
            draft.capturedAt = moment.capturedAt
            draft.timeZone = moment.timeZone
            draft.timeSource = moment.timeSource
            draft.location = moment.location
        } else if let planBlock {
            draft.placeName = planBlock.title
            let place = planBlock.start.place
            if let coordinate = place.coordinate {
                draft.location = MomentLocation(coordinate: coordinate, address: place.address, source: .manual)
                draft.isLocationManual = true
            }
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        let attachments = (moment?.sortedMedia ?? []).map { Attachment(id: $0.id, state: .existing($0)) }
        _attachments = State(initialValue: attachments)
        originalAttachmentIDs = attachments.map(\.id)
    }

    private var isChanged: Bool {
        if attachments.map(\.id) != originalAttachmentIDs { return true }
        guard moment == nil else { return draft != original }
        // 자동으로 채운 위치만 있으면 버릴 내용이 없다.
        return !draft.note.isEmpty || draft.placeName != original.placeName || draft.timeSource == .manual
            || draft.isLocationManual && draft.location != original.location
    }

    /// 순서대로 봐서 촬영 시간이 있는 첫 사진.
    private var source: Source {
        for attachment in attachments {
            if attachment.isLoading { return .loading }
            if case .ready(let imported, _) = attachment.state, imported.info.hasTime {
                return .photo(attachment.id, imported.info)
            }
        }
        return .none
    }

    /// 자동으로 넣지 않은 사진 정보. 저장된 순간이나 직접 고친 값은 사용자가 원할 때만 바꾼다.
    private var offeredInfo: PhotoInfo? {
        guard case .photo(_, let info) = source, !isLookingUp else { return nil }
        let hasNewPlace = info.coordinate != nil && info.coordinate != draft.location?.coordinate
        return info != timeInfo || hasNewPlace ? info : nil
    }

    private var canSave: Bool {
        !attachments.contains(where: \.isLoading) && !isLookingUp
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

    /// 새 순간은 시간을 정하지 않으면 저장할 때의 시간을 쓴다.
    private var isTimeSet: Bool {
        moment == nil ? draft.timeSource != .current
            : draft.capturedAt != original.capturedAt || draft.timeZone != original.timeZone
    }

    private var timeText: String {
        if moment == nil && draft.timeSource == .current { return "지금" }
        let day = Format.day(LocalDay(draft.capturedAt, in: draft.timeZone), year: true)
        return "\(day) \(Format.time(draft.capturedAt, in: draft.timeZone)) · \(Format.city(draft.timeZone))"
    }

    private var timeNotice: String? {
        if isLookingUp { return "촬영한 곳의 시간대를 찾고 있어요." }
        if unsureInfo != nil {
            return "촬영한 곳의 시간대를 알 수 없어 \(Format.city(draft.timeZone)) 시간으로 넣었어요. 맞는지 확인해 주세요."
        }
        switch draft.timeSource {
        case .photo: return "사진을 찍은 시간이에요."
        case .current: return moment == nil ? "정하지 않으면 저장할 때의 시간으로 남겨요." : nil
        case .manual: return nil
        }
    }

    private var locationText: String {
        guard let location = draft.location else { return "없음" }
        return location.address.isEmpty ? "위치 저장됨" : location.address
    }

    private var locationNotice: String? {
        switch draft.location?.source {
        case .photo: "사진을 찍은 위치예요."
        case .current: "현재 위치예요."
        default: nil
        }
    }

    private var capturedAt: Binding<Date> {
        Binding {
            draft.capturedAt
        } set: { new in
            guard new != draft.capturedAt else { return }
            draft.capturedAt = new
            draft.timeSource = .manual
            unsureInfo = nil
            timeInfo = nil
        }
    }

    /// 시간대를 바꿔도 화면의 현지 시각은 그대로 둔다.
    private var timeZone: Binding<TimeZone> {
        Binding {
            draft.timeZone
        } set: { new in
            draft.capturedAt = draft.capturedAt.keepingWallClock(from: draft.timeZone, to: new)
            draft.timeZone = new
            draft.timeSource = .manual
            unsureInfo = nil
            timeInfo = nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AttachmentStrip(attachments: $attachments)
                    if let offeredInfo {
                        Button(offeredInfo.coordinate == nil ? "사진의 시간으로 바꾸기" : "사진의 시간·위치로 바꾸기") {
                            Task { await fill(from: offeredInfo, replacing: true) }
                        }
                        .foregroundStyle(Color.brown80)
                    }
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
                    NavigationLink {
                        LocationPicker(
                            initial: draft.location?.coordinate, address: draft.location?.address ?? "", onPick: setLocation)
                    } label: {
                        LabeledContent("위치", value: locationText)
                    }
                } footer: {
                    if let locationNotice { Text(locationNotice) }
                }
                Section {
                    DisclosureGroup(isExpanded: $isTimeExpanded) {
                        DatePicker("현지 시각", selection: capturedAt)
                            .environment(\.timeZone, draft.timeZone)
                        NavigationLink {
                            TimeZonePicker(selection: timeZone)
                        } label: {
                            LabeledContent("시간대", value: Format.city(draft.timeZone))
                        }
                    } label: {
                        LabeledContent("시간", value: timeText)
                    }
                } footer: {
                    if let timeNotice { Text(timeNotice) }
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
            .task(id: source) { await autofill() }
            .onAppear { isNoteFocused = moment == nil && !isChanged }
        }
        .interactiveDismissDisabled(isChanged)
        .failureAlert($failure)
    }

    /// 새 순간의 비어 있는 시간과 위치를 채운다.
    private func autofill() async {
        let source = source
        guard moment == nil, source != autofilled else { return }
        switch source {
        case .loading: return
        case .photo(_, let info): await fill(from: info, replacing: false)
        case .none:
            isLookingUp = false
            unsureInfo = nil
            timeInfo = nil
            if draft.timeSource == .photo {
                draft.capturedAt = original.capturedAt
                draft.timeZone = original.timeZone
                draft.timeSource = .current
            }
            if draft.location?.source == .photo { draft.location = nil }
            await fillCurrentLocation()
        }
        if !Task.isCancelled { autofilled = source }
    }

    private func fill(from info: PhotoInfo, replacing: Bool) async {
        let setsTime = replacing || draft.timeSource != .manual
        let setsLocation = replacing || !draft.isLocationManual
        if setsTime { setTime(info, placeZone: nil) }
        if setsLocation {
            if let coordinate = info.coordinate {
                draft.location = MomentLocation(coordinate: coordinate, source: .photo)
                draft.isLocationManual = false
            } else if !replacing, abs(draft.capturedAt.timeIntervalSinceNow) > 3600 {
                // 예전에 찍은 사진에 지금 있는 곳을 붙이지 않는다.
                draft.location = nil
            }
        }
        guard let coordinate = info.coordinate else { return isLookingUp = false }
        isLookingUp = true
        let place = await Places.lookup(coordinate)
        // 그사이 다른 사진으로 바뀌었으면 새 작업이 이어받는다.
        guard !Task.isCancelled else { return }
        isLookingUp = false
        guard let place else { return }
        if setsTime, draft.timeSource == .photo { setTime(info, placeZone: place.timeZone) }
        if draft.location?.coordinate == coordinate { draft.location?.address = place.address }
    }

    private func setTime(_ info: PhotoInfo, placeZone: TimeZone?) {
        guard let stamp = info.stamp(placeZone: placeZone, phoneZone: .current) else { return }
        draft.capturedAt = stamp.date
        draft.timeZone = stamp.timeZone
        draft.timeSource = .photo
        timeInfo = info
        unsureInfo = stamp.isCertain ? nil : info
    }

    /// 위치 권한을 이미 받았을 때만 조용히 채운다. 권한은 위치 화면에서 묻는다.
    private func fillCurrentLocation() async {
        guard draft.location == nil, !draft.isLocationManual, Places.canLocate,
              let coordinate = try? await Places.current(), !Task.isCancelled,
              draft.location == nil, !draft.isLocationManual else { return }
        draft.location = MomentLocation(coordinate: coordinate, source: .current)
        let place = await Places.lookup(coordinate)
        if let place, draft.location?.coordinate == coordinate { draft.location?.address = place.address }
    }

    private func setLocation(_ pick: LocationPicker.Pick?) {
        draft.isLocationManual = true
        draft.location = pick.map {
            MomentLocation(coordinate: $0.coordinate, address: $0.place.address, source: .manual)
        }
        guard let place = pick?.place else { return }
        if draft.placeName.isEmpty { draft.placeName = place.name }
        // 시간대를 모르던 사진은 고른 위치로 정한다.
        if let unsureInfo, let zone = place.timeZone { setTime(unsureInfo, placeZone: zone) }
    }

    private func save() {
        let input = MomentInput(
            note: note, placeName: draft.placeName.trimmingCharacters(in: .whitespacesAndNewlines),
            time: isTimeSet ? (draft.capturedAt, draft.timeZone, draft.timeSource) : nil,
            location: draft.location,
            media: attachments.compactMap(\.input), planBlock: planBlock)
        do {
            try context.saveMoment(moment, in: trip, input)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
