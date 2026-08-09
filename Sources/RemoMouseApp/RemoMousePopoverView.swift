import SwiftUI

struct RemoMousePopoverView: View {
    @Bindable var model: RemoMouseModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if !model.hasAccessibility {
                permissionCard
            }

            Button {
                model.toggle()
            } label: {
                Label(
                    model.isEnabled ? "Pause RemoMouse" : "Enable RemoMouse",
                    systemImage: model.isEnabled ? "pause.fill" : "play.fill"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Pointer speed", systemImage: "cursorarrow.motionlines")
                    Spacer()
                    Text(model.speed, format: .number.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.speed, in: 2...14, step: 0.5)
                    .accessibilityLabel("Pointer speed")
            }

            HStack(spacing: 8) {
                Label(model.mode.rawValue, systemImage: modeSymbol)
                    .foregroundStyle(.secondary)
                Spacer()
                if model.hasAirPointer {
                    Label("Motion ready", systemImage: "gyroscope")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption)

            Divider()

            if model.isKeyboardVisible {
                Button("Hide Keyboard", systemImage: "keyboard.badge.ellipsis") {
                    model.hideKeyboard()
                }
            } else {
                Button("Show Keyboard", systemImage: "keyboard") {
                    model.showKeyboard()
                }
            }

            SettingsLink {
                Label("Settings…", systemImage: "gearshape")
            }
            Button("Quit RemoMouse", systemImage: "power") { model.quit() }
        }
        .padding(16)
        .frame(width: 330)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "appletvremote.gen1.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 38, height: 38)
                .background(.quaternary, in: .rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text("RemoMouse")
                    .font(.headline)
                Label(connectionText, systemImage: connectionSymbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility required", systemImage: "hand.raised.fill")
                .font(.subheadline.weight(.semibold))
            Text("Allow RemoMouse to move, click, and scroll the pointer.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Open Accessibility Settings…") {
                model.requestAccessibility()
            }
        }
        .padding(12)
        .background(.quaternary, in: .rect(cornerRadius: 12))
    }

    private var connectionText: String {
        if !model.isEnabled { return "Paused" }
        return model.connection.rawValue
    }

    private var connectionSymbol: String {
        if !model.isEnabled { return "pause.circle.fill" }
        switch model.connection {
        case .connected: return "checkmark.circle.fill"
        case .sleeping: return "moon.zzz.fill"
        case .looking: return "antenna.radiowaves.left.and.right"
        }
    }

    private var modeSymbol: String {
        switch model.mode {
        case .pointer: "cursorarrow"
        case .scroll: "scroll"
        case .airPointer: "gyroscope"
        }
    }
}
