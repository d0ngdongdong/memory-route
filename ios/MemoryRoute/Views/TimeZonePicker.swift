import SwiftUI

struct TimeZonePicker: View {
    private struct Option: Identifiable {
        let timeZone: TimeZone
        let city: String
        var id: String { timeZone.identifier }
    }

    private static let options: [Option] = TimeZone.knownTimeZoneIdentifiers
        .compactMap(TimeZone.init(identifier:))
        .map { Option(timeZone: $0, city: Format.city($0)) }
        .sorted { $0.city.compare($1.city, locale: Format.locale) == .orderedAscending }

    @Binding var selection: TimeZone
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var results: [Option] {
        search.isEmpty ? Self.options : Self.options.filter {
            $0.city.localizedStandardContains(search) || $0.id.localizedStandardContains(search)
        }
    }

    var body: some View {
        List(results) { option in
            Button {
                selection = option.timeZone
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(option.city)
                        Text(option.id).font(.caption).foregroundStyle(Color.mutedInk)
                    }
                    Spacer()
                    if option.id == selection.identifier {
                        Image(systemName: "checkmark").foregroundStyle(Color.brown80)
                    }
                }
            }
            .foregroundStyle(Color.ink)
            .accessibilityAddTraits(option.id == selection.identifier ? .isSelected : [])
        }
        .scrollContentBackground(.hidden)
        .background(Color.ivory)
        .overlay {
            if results.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "도시 이름")
        .navigationTitle("시간대")
        .navigationBarTitleDisplayMode(.inline)
    }
}
