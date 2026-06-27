import SwiftUI

struct StatusBadge: View {
    let status: RuntimeStatus
    @Environment(\.locale) var locale

    private var color: Color {
        switch status {
        case .running: .green
        case .stopped: .gray
        case .stopping: .orange
        case .unknown: .red
        }
    }

    private var bgColor: Color {
        switch status {
        case .running: .green.opacity(0.2)
        case .stopped: .gray.opacity(0.2)
        case .stopping: .orange.opacity(0.2)
        case .unknown: .red.opacity(0.2)
        }
    }

    var body: some View {
        Text(L(status.localizationKey, locale: locale))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(bgColor)
            .clipShape(Capsule())
            .font(.caption.bold())
            .foregroundStyle(color)
    }
}
