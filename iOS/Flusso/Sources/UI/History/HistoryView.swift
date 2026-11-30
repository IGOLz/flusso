import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var confirmClear = false

    var body: some View {
        let history = model.history
        let filtered = search.isEmpty ? history.items
            : history.items.filter { $0.text.localizedStandardContains(search) }
        let days = Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }

        List {
            ForEach(days, id: \.key) { day, items in
                Section {
                    ForEach(items) { item in
                        NavigationLink(value: item) {
                            HistoryRow(item: item)
                        }
                    }
                    .onDelete { offsets in
                        history.delete(Set(offsets.map { items[$0].id }))
                    }
                } header: {
                    Text(Self.dayTitle(day))
                }
            }
        }
        .overlay {
            if history.items.isEmpty {
                ContentUnavailableView {
                    Label("No dictations yet", systemImage: "waveform")
                } description: {
                    Text(model.settings.keepHistory
                         ? "What you dictate appears here, stored only on this iPhone."
                         : "History is off. Turn on Keep history in Settings to save your dictations.")
                }
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search, prompt: "Search dictations")
        .navigationTitle("History")
        .navigationDestination(for: HistoryItem.self) { item in
            HistoryDetailView(item: item)
        }
        .toolbar {
            if !history.items.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear All", role: .destructive) { confirmClear = true }
                }
            }
        }
        .confirmationDialog("Delete all dictations?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete All", role: .destructive) { history.clear() }
        } message: {
            Text("This removes every dictation from this iPhone. Statistics are kept.")
        }
    }

    static func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

private struct HistoryRow: View {
    let item: HistoryItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.text)
                .lineLimit(3)
            HStack(spacing: 6) {
                Text(item.date, format: .dateTime.hour().minute())
                Text("·")
                Text("\(item.wordCount) words")
                if item.fromKeyboard {
                    Image(systemName: "keyboard")
                        .accessibilityLabel("From Flusso Keyboard")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct HistoryDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: HistoryItem
    @State private var copied = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(item.text)
                    .font(.title3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Label {
                    Text("\(item.date.formatted(date: .complete, time: .shortened)) · \(item.wordCount) words · \(Duration.seconds(item.duration).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated)))")
                } icon: {
                    Image(systemName: item.fromKeyboard ? "keyboard" : "iphone")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                HStack {
                    Button {
                        UIPasteboard.general.string = item.text
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .sensoryFeedback(.success, trigger: copied) { _, new in new }
                    ShareLink(item: item.text) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(20)
        }
        .navigationTitle(item.date.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .confirmationDialog("Delete this dictation?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // A failed delete stays here (the alert explains why).
                if model.history.delete([item.id]) { dismiss() }
            }
        }
    }
}
