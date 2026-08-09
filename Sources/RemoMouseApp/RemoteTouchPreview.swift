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
                    .fill(.quaternary)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.separator, lineWidth: 1)

                if showsRail {
                    Rectangle()
                        .fill(.tint.opacity(0.14))
                        .frame(width: proxy.size.width * profile.railWidth)
                        .mask(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }

                if let sample, sample.isContact {
                    let areaScale = min(max(sample.contactArea / 0.012, 0.35), 1.4)
                    Ellipse()
                        .fill(.tint.opacity(0.72))
                        .frame(width: 30 * areaScale, height: 22 * areaScale)
                        .position(
                            x: min(max(sample.x, 0), 1) * bounds.width,
                            y: min(max(sample.y, 0), 1) * bounds.height
                        )
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                }
            }
        }
        .aspectRatio(1.55, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Remote touch surface preview")
        .accessibilityValue(sample?.isContact == true ? "Thumb detected" : "No touch")
    }
}
