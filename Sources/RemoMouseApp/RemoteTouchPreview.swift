import SwiftUI
import RemoMouseHardware

struct RemoteTouchPreview: View {
    let sample: SiriRemoteMultitouchSample?
    let profile: SiriRemoteErgonomicProfile
    var showsRail = true

    var body: some View {
        GeometryReader { proxy in
            let bounds = CGRect(origin: .zero, size: proxy.size)
            ZStack(alignment: profile.handedness == .right ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.11), .black.opacity(0.11)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 1)

                Circle()
                    .stroke(.primary.opacity(0.055), lineWidth: 1)
                    .frame(width: min(proxy.size.width, proxy.size.height) * 0.64)

                Circle()
                    .fill(.primary.opacity(0.03))
                    .frame(width: 7, height: 7)

                if showsRail {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [RemoMouseVisualLanguage.accent.opacity(0.08), RemoMouseVisualLanguage.accent.opacity(0.24)],
                                startPoint: profile.handedness == .right ? .leading : .trailing,
                                endPoint: profile.handedness == .right ? .trailing : .leading
                            )
                        )
                        .frame(width: proxy.size.width * profile.railWidth)
                        .mask(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Image(systemName: "arrow.up.and.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RemoMouseVisualLanguage.accent.opacity(0.72))
                        .padding(.horizontal, max(7, proxy.size.width * profile.railWidth / 2 - 7))
                }

                if let sample, sample.isContact {
                    let areaScale = min(max(sample.contactArea / 0.012, 0.35), 1.4)
                    Ellipse()
                        .fill(RemoMouseVisualLanguage.accent.opacity(0.86))
                        .frame(width: 30 * areaScale, height: 22 * areaScale)
                        .position(
                            x: min(max(sample.x, 0), 1) * bounds.width,
                            y: min(max(sample.y, 0), 1) * bounds.height
                        )
                        .overlay(Ellipse().stroke(.white.opacity(0.55), lineWidth: 1))
                        .shadow(color: RemoMouseVisualLanguage.accent.opacity(0.45), radius: 8)
                }
            }
            .shadow(color: .black.opacity(0.14), radius: 18, y: 9)
        }
        .aspectRatio(1.55, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Remote touch surface preview")
        .accessibilityValue(sample?.isContact == true ? "Thumb detected" : "No touch")
    }
}
