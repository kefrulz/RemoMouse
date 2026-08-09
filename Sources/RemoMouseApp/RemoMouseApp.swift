import SwiftUI

@main
struct RemoMouseApp: App {
    @State private var model = RemoMouseModel()

    var body: some Scene {
        MenuBarExtra("RemoMouse", systemImage: model.isEnabled ? "appletvremote.gen1.fill" : "pause.circle.fill") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "appletvremote.gen1.fill")
                        .font(.title2)
                        .frame(width: 32, height: 32)
                        .background(.quaternary, in: .rect(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RemoMouse").font(.headline)
                        Text(model.connection.rawValue).foregroundStyle(.secondary)
                    }
                }

                if !model.hasAccessibility {
                    Button("Allow Accessibility…", systemImage: "hand.raised.fill") {
                        model.requestAccessibility()
                    }
                    Text("Required to move and click the pointer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Pointer speed") {
                    Slider(value: $model.speed, in: 2...14)
                        .frame(width: 140)
                }

                LabeledContent("Mode", value: model.mode.rawValue)

                Label(
                    model.hasAirPointer ? "Air Pointer ready" : "Move remote to detect motion",
                    systemImage: model.hasAirPointer ? "gyroscope" : "gyroscope"
                )
                .font(.caption)
                .foregroundStyle(model.hasAirPointer ? .primary : .secondary)

                Text(model.lastInput)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Toggle("Automatic keyboard", isOn: $model.automaticKeyboard)
                Button(model.isKeyboardVisible ? "Hide Keyboard" : "Show Keyboard",
                       systemImage: "keyboard") {
                    model.isKeyboardVisible ? model.hideKeyboard() : model.showKeyboard()
                }

                Divider()

                if model.isCapturingMotion {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Motion diagnostics", systemImage: "gyroscope")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(model.motionCaptureElapsed)s / 20s")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(model.motionCaptureElapsed), total: 20)
                        Text(model.motionCaptureInstruction)
                            .font(.headline)
                        Text("\(model.motionCaptureReportCount) sensor reports")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Cancel Capture", role: .cancel) {
                            model.cancelMotionCapture()
                        }
                    }
                } else {
                    Button("Capture Motion Diagnostics…", systemImage: "gyroscope") {
                        model.startMotionCapture()
                    }
                    if !model.motionCaptureStatus.isEmpty {
                        Text(model.motionCaptureStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("20 seconds. Raw sensor data stays on this Mac.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                Button(model.isEnabled ? "Pause RemoMouse" : "Enable RemoMouse",
                       systemImage: model.isEnabled ? "pause.fill" : "play.fill") {
                    model.toggle()
                }
                Button("Quit RemoMouse", systemImage: "power") { model.quit() }
            }
            .padding(14)
            .frame(width: 320)
        }
        .menuBarExtraStyle(.window)
    }
}
