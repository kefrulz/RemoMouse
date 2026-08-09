import SwiftUI

enum RemoMouseVisualLanguage {
    static let accent = Color(red: 0.30, green: 0.55, blue: 1.0)
    static let mint = Color(red: 0.28, green: 0.82, blue: 0.66)
    static let cardRadius: CGFloat = 18
}

struct RemoMouseCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(.background.opacity(0.64), in: .rect(cornerRadius: RemoMouseVisualLanguage.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: RemoMouseVisualLanguage.cardRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.09))
            }
            .shadow(color: .black.opacity(0.07), radius: 16, y: 7)
    }
}

struct RemoMouseSectionTitle: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(RemoMouseVisualLanguage.accent)
                .frame(width: 38, height: 38)
                .background(RemoMouseVisualLanguage.accent.opacity(0.13), in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct RemoMouseStatusPill: View {
    let text: String
    let symbol: String
    var color = RemoMouseVisualLanguage.mint

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.12), in: .capsule)
    }
}

struct RemoMouseSettingRow<Content: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder var content: Content

    init(_ title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 28)
            content
        }
        .padding(.vertical, 5)
    }
}

struct RemoMouseDivider: View {
    var body: some View {
        Divider().opacity(0.55)
    }
}
