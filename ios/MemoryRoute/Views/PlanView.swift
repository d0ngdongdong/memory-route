import SwiftData
import SwiftUI

extension BlockKind {
    var title: String {
        switch self {
        case .place: "장소"
        case .lodging: "숙소"
        case .transport: "교통"
        case .note: "메모"
        }
    }

    var hint: String {
        switch self {
        case .place: "가고 싶은 곳, 식당, 명소"
        case .lodging: "체크인과 체크아웃"
        case .transport: "비행기, 기차, 버스"
        case .note: "자유롭게 적기"
        }
    }

    var symbol: String {
        switch self {
        case .place: "mappin.and.ellipse"
        case .lodging: "bed.double"
        case .transport: "tram"
        case .note: "note.text"
        }
    }
}

extension TransportMode {
    var title: String {
        switch self {
        case .flight: "비행기"
        case .train: "기차"
        case .bus: "버스"
        case .car: "자동차"
        case .ferry: "배"
        case .other: "기타"
        }
    }

    var symbol: String {
        switch self {
        case .flight: "airplane"
        case .train: "tram"
        case .bus: "bus"
        case .car: "car"
        case .ferry: "ferry"
        case .other: "arrow.triangle.swap"
        }
    }
}

extension PlanBlock {
    var symbol: String { kind == .transport ? mode?.symbol ?? kind.symbol : kind.symbol }

    /// 목록과 알림에 쓰는 이름.
    var displayTitle: String {
        if !title.isEmpty { return title }
        switch role {
        case .departure: return "출발"
        case .return: return "복귀"
        case .normal: return note
        }
    }
}

/// 여행의 계획. 날짜 구분선 사이에 블록을 놓는다.
struct PlanView: View {
    private enum Sheet: Identifiable {
        case add(PlanSlot)
        case edit(PlanBlock)
        case terminal(BlockRole)
        case period

        var id: String {
            switch self {
            case .add(let slot): "add-\(slot.day?.rawValue ?? "")"
            case .edit(let block): block.id.uuidString
            case .terminal(let role): role.rawValue
            case .period: "period"
            }
        }
    }

    let trip: Trip
    let blocks: [PlanBlock]

    @Environment(\.modelContext) private var context
    @State private var sheet: Sheet?
    @State private var failure: String?
    /// List는 놓은 자리와 실제 순서가 달라도 스스로 되돌리지 않는다. 값을 올리면 모든 줄을 새로 그린다.
    @State private var revision = 0

    private struct ListRow: Identifiable {
        let id: String
        let item: PlanItem
    }

    private var layout: PlanLayout {
        PlanLayout(blocks: blocks, period: trip.period, extraDays: trip.extraDays)
    }

    var body: some View {
        let layout = layout
        let items = layout.items
        List {
            if trip.period == nil {
                periodButton.planRow()
            }
            ForEach(items.map { ListRow(id: "\(revision)-\($0.id)", item: $0) }) { row in
                view(for: row.item, layout: layout).planRow()
            }
            // moveDisabled로 막은 줄이 있으면 그 줄을 넘어 다른 날짜로 옮길 수 없다.
            // 그래서 막지 않고, 일반 블록이 아니면 옮기지 않은 채 제자리로 돌려보낸다.
            .onMove { source, offset in
                guard let index = source.first else { return }
                if let target = layout.destination(from: index, to: offset) {
                    move(target.row, to: target.slot, at: target.index, layout: layout)
                }
                var dropped = items.map(\.id)
                dropped.move(fromOffsets: source, toOffset: offset)
                let actual = PlanLayout(blocks: trip.blocks, period: trip.period, extraDays: trip.extraDays).items.map(\.id)
                if dropped != actual { revision += 1 }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 40, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 0)
        // 시트보다 안쪽에 둬야 편집 화면의 꺼진 버튼이 흐리게 보인다.
        .foregroundStyle(Color.ink)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .add(let slot): AddBlockSheet(trip: trip, slot: slot, layout: layout)
            case .edit(let block): BlockEditor(trip: trip, block: block)
            case .terminal(let role): BlockEditor(trip: trip, role: role)
            case .period: TripEditor(trip: trip, startsWithPeriod: true)
            }
        }
        .failureAlert($failure)
    }

    @ViewBuilder
    private func view(for item: PlanItem, layout: PlanLayout) -> some View {
        switch item {
        case .departure: terminal(.departure)
        case .return: terminal(.return)
        case .header(let slot): header(slot, layout: layout)
        case .row(let row): self.row(row, layout: layout)
        case .add(let slot):
            Button { sheet = .add(slot) } label: {
                Label("블록 추가", systemImage: "plus")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brown80)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(Color.dash, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(slot.day.map { "\(Format.day($0))에 블록 추가" } ?? "블록 추가")
        }
    }

    private var periodButton: some View {
        Button { sheet = .period } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").foregroundStyle(Color.brown80)
                Text("기간 추가").font(.headline)
                Spacer()
                Text("날짜 구분선이 생겨요").font(.footnote).foregroundStyle(Color.mutedInk)
            }
            .blockCard()
        }
        .buttonStyle(.plain)
    }

    private func header(_ slot: PlanSlot, layout: PlanLayout) -> some View {
        HStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                switch slot {
                case .undated: title("날짜 미정")
                case .day(let day):
                    if case .day(let number, _) = Timeline.heading(for: day, period: trip.period) {
                        title("Day \(number)")
                        Text(Format.day(day)).font(.footnote).foregroundStyle(Color.mutedInk)
                    } else {
                        title(Format.day(day))
                    }
                }
            }
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Rectangle().fill(Color.divider).frame(height: 1).accessibilityHidden(true)
            if let day = slot.day, canRemove(day, layout: layout) {
                Button("날짜 구분선 빼기", systemImage: "xmark") { removeDay(day) }
                    .labelStyle(.iconOnly)
                    .font(.footnote)
                    .foregroundStyle(Color.mutedInk)
                    .frame(width: 32, height: 32)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(.headline, design: .serif, weight: .bold))
    }

    private func terminal(_ role: BlockRole) -> some View {
        let block = blocks.first { $0.role == role }
        return Button { sheet = .terminal(role) } label: {
            if let block, block.draft.hasContent {
                TerminalCard(block: block, defaultDay: role == .departure ? trip.period?.start : trip.period?.end)
            } else {
                EmptyTerminalCard(role: role)
            }
        }
        .buttonStyle(.plain)
    }

    private func row(_ row: PlanRow, layout: PlanLayout) -> some View {
        Button { sheet = .edit(row.block) } label: { BlockRow(row: row) }
            .buttonStyle(.plain)
            .accessibilityHint("눌러서 고치고, 길게 눌러서 옮겨요")
            .accessibilityActions {
                if let target = layout.neighbor(of: row, up: true) {
                    Button("위로") { move(row, to: target.slot, at: target.index, layout: layout) }
                }
                if let target = layout.neighbor(of: row, up: false) {
                    Button("아래로") { move(row, to: target.slot, at: target.index, layout: layout) }
                }
                Button("날짜 변경") { sheet = .edit(row.block) }
            }
    }

    private func move(_ row: PlanRow, to slot: PlanSlot, at index: Int, layout: PlanLayout) {
        attempt { try context.moveBlock(row, to: slot, at: index, in: layout) }
    }

    /// 직접 추가했고 비어 있는 날짜만 뺄 수 있다.
    private func canRemove(_ day: LocalDay, layout: PlanLayout) -> Bool {
        trip.extraDays.contains(day) && layout.rows[.day(day)] == nil
            && day != layout.departureDay && day != layout.returnDay
            && !(trip.period.map { ($0.start...$0.end).contains(day) } ?? false)
    }

    private func removeDay(_ day: LocalDay) {
        trip.extraDays.removeAll { $0 == day }
        trip.updatedAt = .now
        attempt { try context.saveOrRollback() }
    }

    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { failure = error.localizedDescription }
    }
}

private extension View {
    func planRow() -> some View {
        listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    func blockCard() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.paper, in: .rect(cornerRadius: 18))
            .shadow(color: Color.ink.opacity(0.08), radius: 6, y: 2)
            .contentShape(.rect)
    }
}

private struct BlockRow: View {
    let row: PlanRow

    private var block: PlanBlock { row.block }

    private var details: String {
        var parts: [String] = []
        switch block.kind {
        case .lodging:
            if row.part == .end {
                parts.append("체크아웃")
            } else if let from = block.start.day {
                let nights = block.end.day.map { $0.days(since: from) }
                parts.append(nights.map { $0 > 0 ? "체크인 · \($0)박" : "체크인" } ?? "체크인")
            }
        case .transport:
            let places = [block.start.place.name, block.end.place.name].filter { !$0.isEmpty }
            if !places.isEmpty { parts.append(places.joined(separator: " → ")) }
            if let arrival = block.end.time {
                let otherDay = block.end.day.flatMap { $0 == block.start.day ? nil : Format.shortDay($0) + " " } ?? ""
                parts.append("\(otherDay)\(arrival.rawValue) 도착")
            }
        case .place, .note: break
        }
        if block.kind != .note, row.part == .start {
            if !block.confirmationCode.isEmpty { parts.append("예약 \(block.confirmationCode)") }
            if !block.link.isEmpty { parts.append("링크") }
            if !block.note.isEmpty { parts.append(block.note) }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: block.symbol)
                .foregroundStyle(Color.brown80)
                .frame(width: 26)
                .accessibilityLabel(block.kind.title)
            VStack(alignment: .leading, spacing: 1) {
                Text(block.displayTitle)
                    .font(block.kind == .note ? .system(.subheadline, design: .serif) : .subheadline.bold())
                    .lineLimit(3)
                if !details.isEmpty {
                    Text(details).font(.footnote).foregroundStyle(Color.mutedInk).lineLimit(2)
                }
                if block.kind == .place, !block.moments.isEmpty {
                    Label("다녀왔어요", systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.brown80)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let time = row.time {
                Text(time.rawValue).font(.subheadline.bold()).foregroundStyle(Color.brown80)
            }
        }
        .blockCard()
        .accessibilityElement(children: .combine)
    }
}

private struct EmptyTerminalCard: View {
    let role: BlockRole

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(role == .departure ? "출발" : "복귀")
                    .font(.system(.title2, design: .serif, weight: .bold))
                Text(role == .departure ? "언제, 무엇을 타고 가나요?" : "언제, 무엇을 타고 오나요?")
                    .font(.subheadline)
                    .foregroundStyle(Color.mutedInk)
            }
            Spacer()
            Image(systemName: "plus").font(.title2).foregroundStyle(Color.brown80)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 140)
        .background(Color.blush, in: .rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(Color.dash, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct TerminalCard: View {
    let block: PlanBlock
    let defaultDay: LocalDay?

    private static let faint = Color(red: 0xF6 / 255, green: 0xE3 / 255, blue: 0xD6 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: block.mode?.symbol ?? "airplane")
                    .scaleEffect(x: block.role == .return ? -1 : 1)
                    .accessibilityHidden(true)
                Text(block.role == .departure ? "출발" : "복귀")
                    .font(.system(.title3, design: .serif, weight: .bold))
                Spacer()
                Text([block.mode?.title, block.title.isEmpty ? nil : block.title].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(Self.faint)
            }
            HStack(spacing: 14) {
                stop(block.start, placeholder: "출발지", alignment: .leading)
                Line().stroke(Color(red: 0xCF / 255, green: 0x9F / 255, blue: 0x86 / 255), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    .frame(minWidth: 16, maxHeight: 2)
                    .accessibilityHidden(true)
                stop(block.end, placeholder: "도착지", alignment: .trailing)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 164)
        .background(Color.brown80, in: .rect(cornerRadius: 24))
        .shadow(color: Color.ink.opacity(0.22), radius: 10, y: 5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func stop(_ stop: PlanStop, placeholder: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(stop.place.name.isEmpty ? placeholder : stop.place.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(stop.place.name.isEmpty ? Self.faint : .white)
            Text(stop.time?.rawValue ?? "--:--")
                .font(.system(.largeTitle, weight: .bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityLabel(stop.time?.rawValue ?? "시각 미정")
            Text(caption(stop)).font(.footnote).foregroundStyle(Self.faint)
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
    }

    private func caption(_ stop: PlanStop) -> String {
        guard stop.time != nil else { return "시각 미정" }
        let zone = "\(Format.city(stop.timeZone)) 시각"
        guard let day = stop.day, day != block.start.day ?? defaultDay else { return zone }
        return "\(Format.shortDay(day)) · \(zone)"
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// 블록의 종류를 고르면 같은 시트에서 바로 적는다.
private struct AddBlockSheet: View {
    let trip: Trip
    let slot: PlanSlot
    let layout: PlanLayout

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kind: BlockKind?
    @State private var isPickingDay = false
    @State private var newDay = Date.now
    @State private var detent = PresentationDetent.fraction(0.65)
    @State private var failure: String?

    /// 이 날짜 다음에 비어 있는 첫 날짜.
    private var nextDay: LocalDay {
        var day = slot.day ?? layout.days.last ?? LocalDay(.now, in: .current).adding(days: -1)
        repeat { day = day.adding(days: 1) } while layout.days.contains(day)
        return day
    }

    var body: some View {
        Group {
            if let kind {
                BlockEditor(trip: trip, kind: kind, day: slot.day)
            } else {
                chooser
            }
        }
        .presentationDetents([.fraction(0.65), .large], selection: $detent)
        .failureAlert($failure)
    }

    private var chooser: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(isPickingDay ? "날짜 추가" : "블록 추가")
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(Color.mutedInk).padding(.bottom, 10)
                if isPickingDay {
                    DatePicker("날짜", selection: $newDay, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Button("날짜 구분선 추가", action: addDay)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .disabled(layout.days.contains(LocalDay(newDay, in: .current)))
                } else {
                    ForEach(BlockKind.allCases, id: \.self) { kind in
                        choice(kind.title, kind.hint, symbol: kind.symbol) {
                            self.kind = kind
                            detent = .large
                        }
                    }
                    choice("날짜", "날짜 구분선", symbol: "calendar") {
                        newDay = nextDay.noon(in: .current)
                        isPickingDay = true
                        detent = .large
                    }
                }
            }
            .padding(24)
            .foregroundStyle(Color.ink)
        }
        .background(Color.paper)
    }

    private var subtitle: String {
        if isPickingDay { return "고른 날짜로 구분선을 만들어요" }
        guard let day = slot.day else { return "날짜는 나중에 정해도 돼요" }
        if case .day(let number, _) = Timeline.heading(for: day, period: trip.period) {
            return "Day \(number) · \(Format.shortDay(day))에 넣어요"
        }
        return "\(Format.shortDay(day))에 넣어요"
    }

    private func choice(_ title: String, _ hint: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .foregroundStyle(Color.brown80)
                    .frame(width: 44, height: 44)
                    .background(Color.blush, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading) {
                    Text(title).font(.headline)
                    Text(hint).font(.footnote).foregroundStyle(Color.mutedInk)
                }
                Spacer()
            }
            .frame(minHeight: 64)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.divider.opacity(0.5)).frame(height: 1) }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private func addDay() {
        trip.extraDays.append(LocalDay(newDay, in: .current))
        trip.updatedAt = .now
        do {
            try context.saveOrRollback()
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
