import SwiftUI

struct RemoMousePopoverView: View {
    @Bindable var model: RemoMouseModel

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [RemoMouseVisualLanguage.accent.opacity(0.12), .clear, RemoMouseVisualLanguage.mint.opacity(0.055)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                header

                if !model.hasAccessibility { permissionCard }

                touchSurface
                modeControl
                speedControl
                footer
            }
            .padding(18)
        }
        .frame(width: 390)
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(RemoMouseVisualLanguage.accent.gradient)
                Image(systemName: "appletvremote.gen1.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)
            .shadow(color: RemoMouseVisualLanguage.accent.opacity(0.32), radius: 11, y: 5)

            VStack(alignment: .leading, spacing: 4) {
                Text("RemoMouse")
                    .font(.headline)
                RemoMouseStatusPill(text: connectionText, symbol: connectionSymbol, color: connectionColor)
            }

            Spacer()

            Button { model.toggle() } label: {
                Image(systemName: model.isEnabled ? "pause.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .help(model.isEnabled ? "Pause RemoMouse" : "Enable RemoMouse")
        }
    }

    private var touchSurface: some View {
        RemoMouseCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TOUCH SURFACE")
                            .font(.caption2.weight(.bold))
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                        Text(model.touchPreviewSample == nil ? "Ready for your thumb" : model.lastInput)
                            .font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    Image(systemName: model.touchPreviewSample == nil ? "hand.point.up.left" : "dot.radiowaves.left.and.right")
                        .symbolEffect(.pulse, isActive: model.touchPreviewSample != nil)
                        .foregroundStyle(model.touchPreviewSample == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(RemoMouseVisualLanguage.accent))
                }

                RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                    .frame(height: 164)

                HStack(spacing: 12) {
                    Label("Move anywhere", systemImage: "cursorarrow.motionlines")
                    Spacer()
                    Label("Scroll on blue rail", systemImage: "arrow.up.and.down")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var modeControl: some View {
        HStack(spacing: 6) {
            modeButton(.pointer, title: "Pointer", symbol: "cursorarrow")
            modeButton(.scroll, title: "Scroll", symbol: "scroll")
            modeButton(.airPointer, title: "Air", symbol: "gyroscope", enabled: model.hasAirPointer)
        }
        .padding(5)
        .background(.primary.opacity(0.055), in: .rect(cornerRadius: 16))
    }

    private func modeButton(
        _ mode: RemoMouseInputMode,
        title: String,
        symbol: String,
        enabled: Bool = true
    ) -> some View {
        Button { model.selectMode(mode) } label: {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(model.mode == mode ? .primary : .secondary)
        .background {
            if model.mode == mode {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.background.opacity(0.78))
                    .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
            }
        }
        .opacity(enabled ? 1 : 0.42)
        .disabled(!enabled)
        .help(enabled ? "Use (title) mode" : "Motion is not available from this remote")
    }

    private var speedControl: some View {
        RemoMouseCard(padding: 14) {
            HStack(spacing: 13) {
                Image(systemName: "cursorarrow.motionlines")
                    .foregroundStyle(RemoMouseVisualLanguage.accent)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Pointer Speed").font(.caption.weight(.medium))
                        Spacer()
                        Text(speedName).font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: $model.speed, in: 2...14, step: 0.5)
                        .tint(RemoMouseVisualLanguage.accent)
                        .accessibilityLabel("Pointer speed")
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                model.isKeyboardVisible ? model.hideKeyboard() : model.showKeyboard()
            } label: {
                Label(model.isKeyboardVisible ? "Hide Keyboard" : "Keyboard", systemImage: "keyboard")
            }
            .buttonStyle(.bordered)

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.bordered)

            Spacer()

            Menu {
                Button("Quit RemoMouse", systemImage: "power", action: model.quit)
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 20)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .controlSize(.regular)
    }

    private var permissionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility Needed").font(.subheadline.weight(.semibold))
                Text("Allow pointer control once in System Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Allow…") { model.requestAccessibility() }
                .buttonStyle(.borderedProminent)
        }
        .padding(13)
        .background(.orange.opacity(0.10), in: .rect(cornerRadius: 14))
    }

    private var speedName: String {
        switch model.speed {
        case ..<5.75: "Precise"
        case 8.75...: "Fast"
        default: "Balanced"
        }
    }

    private var connectionText: String {
        if !model.isEnabled { return "Paused" }
        switch model.connection {
        case .connected: return "Connected"
        case .sleeping: return "Sleeping"
        case .looking: return "Searching"
        }
    }

    private var connectionSymbol: String {
        if !model.isEnabled { return "pause.circle.fill" }
        switch model.connection {
        case .connected: return "checkmark.circle.fill"
        case .sleeping: return "moon.zzz.fill"
        case .looking: return "antenna.radiowaves.left.and.right"
        }
    }

    private var connectionColor: Color {
        if !model.isEnabled { return .secondary }
        switch model.connection {
        case .connected: return RemoMouseVisualLanguage.mint
        case .sleeping: return .orange
        case .looking: return RemoMouseVisualLanguage.accent
        }
    }
}
