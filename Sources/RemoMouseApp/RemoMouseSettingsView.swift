import SwiftUI
import RemoMouseHardware

private enum RemoMouseSettingsDestination: String, CaseIterable, Identifiable {
    case general = "General"
    case pointer = "Pointer & Click"
    case scrolling = "Scrolling"
    case buttons = "Buttons"
    case airPointer = "Air Pointer"
    case keyboard = "Keyboard"
    case diagnostics = "Diagnostics"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .pointer: "cursorarrow.motionlines"
        case .scrolling: "scroll"
        case .buttons: "appletvremote.gen1"
        case .airPointer: "gyroscope"
        case .keyboard: "keyboard"
        case .diagnostics: "stethoscope"
        }
    }
}

struct RemoMouseSettingsView: View {
    @Bindable var model: RemoMouseModel
    @State private var selection = RemoMouseSettingsDestination.pointer
    @State private var showsCalibration = false

    var body: some View {
        NavigationSplitView {
            List(RemoMouseSettingsDestination.allCases, selection: $selection) { destination in
                Label(destination.rawValue, systemImage: destination.symbol)
                    .tag(destination)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            ScrollView {
                destinationView
                    .frame(maxWidth: 680, alignment: .topLeading)
                    .padding(28)
            }
            .navigationTitle(selection.rawValue)
        }
        .frame(minWidth: 760, minHeight: 560)
        .sheet(isPresented: $showsCalibration) {
            CalibrationView(model: model)
        }
    }

    @ViewBuilder
    private var destinationView: some View {
        switch selection {
        case .general: generalView
        case .pointer: pointerView
        case .scrolling: scrollingView
        case .buttons: buttonsView
        case .airPointer: airPointerView
        case .keyboard: keyboardView
        case .diagnostics: diagnosticsView
        }
    }

    private var generalView: some View {
        Form {
            Section("Availability") {
                Toggle("RemoMouse enabled", isOn: enabledBinding)
                LabeledContent("Remote", value: model.connection.rawValue)
                LabeledContent("Accessibility", value: model.hasAccessibility ? "Allowed" : "Required")
                if !model.hasAccessibility {
                    Button("Open Accessibility Settings…") { model.requestAccessibility() }
                }
            }
            Section("Ergonomics") {
                Picker("Holding hand", selection: handednessBinding) {
                    Text("Right").tag(SiriRemoteHandedness.right)
                    Text("Left").tag(SiriRemoteHandedness.left)
                }
                Text("The smart scroll rail follows the side where your thumb approaches the surface.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var pointerView: some View {
        VStack(alignment: .leading, spacing: 22) {
            RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                .frame(maxWidth: 420)

            Form {
                Section("Feel") {
                    Picker("Preset", selection: presetBinding) {
                        Text("Precise").tag(SiriRemoteSpeedPreset.precise)
                        Text("Balanced").tag(SiriRemoteSpeedPreset.balanced)
                        Text("Fast").tag(SiriRemoteSpeedPreset.fast)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Pointer speed") {
                        Slider(value: pointerSpeedBinding, in: 2...14, step: 0.5)
                            .frame(width: 260)
                    }
                }
                Section("Click") {
                    Toggle("Tap to click", isOn: tapToClickBinding)
                    Text("Physical press stays the primary and most precise click. Pointer movement is anchored while the surface compresses.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button("Personalize for My Thumb…") { showsCalibration = true }
                        .buttonStyle(.borderedProminent)
                    Button("Reset Pointer and Scrolling") { model.resetErgonomicProfile() }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var scrollingView: some View {
        VStack(alignment: .leading, spacing: 22) {
            RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                .frame(maxWidth: 420)
            Text("Begin along the highlighted thumb rail and move vertically. Once scrolling locks, your thumb can drift inward naturally.")
                .foregroundStyle(.secondary)

            Form {
                Section("Smart Thumb Rail") {
                    LabeledContent("Rail width") {
                        HStack {
                            Slider(value: railWidthBinding, in: 0.14...0.24, step: 0.01)
                                .frame(width: 240)
                            Text(model.ergonomicProfile.railWidth, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit()
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                    LabeledContent("Scroll speed") {
                        Slider(value: scrollSpeedBinding, in: 2...14, step: 0.5)
                            .frame(width: 260)
                    }
                    Toggle("Momentum after a deliberate flick", isOn: momentumBinding)
                }
                Section("Direction") {
                    LabeledContent("Scroll direction", value: "Follow macOS")
                    Text("RemoMouse uses the system's natural scrolling preference.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    private var buttonsView: some View {
        Form {
            Section("Touch Surface") {
                mappingRow("Physical press", action: "Primary click", symbol: "cursorarrow.click")
                mappingRow("Press and move", action: "Drag", symbol: "rectangle.and.hand.point.up.left")
                mappingRow("Right thumb rail", action: "Scroll", symbol: "scroll")
            }
            Section("Remote Buttons") {
                mappingRow("Menu", action: "Pause or resume RemoMouse", symbol: "pause.circle")
                mappingRow("Play/Pause", action: "Change interaction mode", symbol: "arrow.triangle.2.circlepath")
                mappingRow("Home / TV", action: "Mission Control", symbol: "rectangle.3.group")
                mappingRow("Volume Up", action: "Increase pointer speed", symbol: "plus.circle")
                mappingRow("Volume Down", action: "Decrease pointer speed", symbol: "minus.circle")
            }
        }
        .formStyle(.grouped)
    }

    private var airPointerView: some View {
        Form {
            Section("Motion") {
                LabeledContent("Status", value: model.hasAirPointer ? "Available" : "Not detected")
                if model.hasAirPointer {
                    Text("Hold still briefly when entering Air Pointer so RemoMouse can establish a neutral pose.")
                } else {
                    Text("Air Pointer becomes available only after the connected remote delivers real gyroscope samples.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var keyboardView: some View {
        Form {
            Section("On-Screen Keyboard") {
                Toggle("Show automatically for text fields", isOn: $model.automaticKeyboard)
                Button(model.isKeyboardVisible ? "Hide Keyboard" : "Show Keyboard") {
                    model.isKeyboardVisible ? model.hideKeyboard() : model.showKeyboard()
                }
                Text("The keyboard appears only after remote-driven focus enters an editable field and stays clear of that field.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Label("Secure fields never expose their contents to RemoMouse.", systemImage: "lock.fill")
            }
        }
        .formStyle(.grouped)
    }

    private var diagnosticsView: some View {
        Form {
            Section("Connection") {
                LabeledContent("State", value: model.connection.rawValue)
                LabeledContent("Last activity", value: model.lastInput)
                LabeledContent("Accessibility", value: model.hasAccessibility ? "Allowed" : "Required")
                Text("If the remote is sleeping, press any button once. RemoMouse retries touch automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Motion Capture") {
                if model.isCapturingMotion {
                    ProgressView(value: Double(model.motionCaptureElapsed), total: 20)
                    LabeledContent("Instruction", value: model.motionCaptureInstruction)
                    LabeledContent("Reports", value: "\(model.motionCaptureReportCount)")
                    Button("Cancel Capture", role: .cancel) { model.cancelMotionCapture() }
                } else {
                    Button("Capture Motion Diagnostics…") { model.startMotionCapture() }
                    Text(model.motionCaptureStatus.isEmpty
                         ? "Twenty seconds; raw sensor data remains on this Mac."
                         : model.motionCaptureStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func mappingRow(_ input: String, action: String, symbol: String) -> some View {
        LabeledContent {
            Label(action, systemImage: symbol)
        } label: {
            Text(input)
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(get: { model.isEnabled }, set: { value in
            if value != model.isEnabled { model.toggle() }
        })
    }

    private var handednessBinding: Binding<SiriRemoteHandedness> {
        profileBinding(\.handedness)
    }

    private var pointerSpeedBinding: Binding<Double> { profileBinding(\.pointerSpeed) }
    private var scrollSpeedBinding: Binding<Double> { profileBinding(\.scrollSpeed) }
    private var railWidthBinding: Binding<Double> { profileBinding(\.railWidth) }
    private var tapToClickBinding: Binding<Bool> { profileBinding(\.tapToClick) }
    private var momentumBinding: Binding<Bool> { profileBinding(\.momentumEnabled) }

    private var presetBinding: Binding<SiriRemoteSpeedPreset> {
        Binding(
            get: {
                switch model.ergonomicProfile.pointerSpeed {
                case ..<5.75: .precise
                case 8.75...: .fast
                default: .balanced
                }
            },
            set: { preset in
                var profile = model.ergonomicProfile
                profile.pointerSpeed = preset.profile.pointerSpeed
                profile.scrollSpeed = preset.profile.scrollSpeed
                model.applyErgonomicProfile(profile)
            }
        )
    }

    private func profileBinding<Value>(
        _ keyPath: WritableKeyPath<SiriRemoteErgonomicProfile, Value>
    ) -> Binding<Value> {
        Binding(
            get: { model.ergonomicProfile[keyPath: keyPath] },
            set: { value in
                var profile = model.ergonomicProfile
                profile[keyPath: keyPath] = value
                model.applyErgonomicProfile(profile)
            }
        )
    }
}
