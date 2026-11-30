import SwiftUI

/// The app icon artwork, rounded like the Home Screen icon.
struct AppMark: View {
    var size: CGFloat = 96

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .shadow(color: .accentColor.opacity(0.35), radius: size * 0.12, y: size * 0.06)
            .accessibilityHidden(true)
    }
}

/// Animated level bars (microphone input).
struct LevelBars: View {
    var level: Float
    var active: Bool
    var barCount = 5
    var color: Color = .accentColor

    private let shape: [CGFloat] = [0.45, 0.8, 1, 0.7, 0.5, 0.85, 0.6]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<barCount, id: \.self) { index in
                Capsule()
                    .fill(color)
                    .frame(width: 5)
                    .frame(height: height(for: index))
            }
        }
        .frame(height: 36)
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }

    private func height(for index: Int) -> CGFloat {
        let base: CGFloat = 6
        guard active else { return base }
        let amount = CGFloat(max(0.08, min(1, level)))
        return base + 30 * amount * shape[index % shape.count]
    }
}

/// A row in a status card: an SF Symbol, a title and an optional action.
struct StatusRow<Action: View>: View {
    let symbol: String
    let title: String
    let detail: String
    let ok: Bool
    @ViewBuilder var action: () -> Action

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : symbol)
                .font(.title3)
                .foregroundStyle(ok ? Color.green : Color.orange)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            action()
        }
    }
}

extension StatusRow where Action == EmptyView {
    init(symbol: String, title: String, detail: String, ok: Bool) {
        self.init(symbol: symbol, title: title, detail: detail, ok: ok) { EmptyView() }
    }
}

/// Card background used across the app.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static let modelSize = "740 MB"

    /// The longest dictation, e.g. "10 minutes".
    static var recordingLimit: String {
        let seconds = Int(AudioCapture.maxSeconds)
        return seconds >= 60 ? minutes(seconds / 60) : "\(seconds) seconds"
    }

    /// "1 minute", "5 minutes", "1 hour".
    static func minutes(_ value: Int) -> String {
        switch value {
        case 60: "1 hour"
        case 1: "1 minute"
        default: "\(value) minutes"
        }
    }

    static func number(_ value: Int) -> String {
        value.formatted(.number)
    }
}
