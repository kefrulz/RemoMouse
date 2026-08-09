import SwiftUI
import RemoMouseHardware

private enum RemoMouseSettingsDestination: String, CaseIterable, Identifiable {
    case general = "General"
    case pointer = "Pointer & Click"
    case scrolling = "Scrolling"
    case buttons = "Remote Buttons"
    case airPointer = "Air Pointer"
    case keyboard = "Keyboard"
    case diagnostics = "Diagnostics"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .general: "switch.2"
        case .pointer: "cursorarrow.motionlines"
        case .scrolling: "arrow.up.and.down"
        case .buttons: "appletvremote.gen1"
        case .airPointer: "gyroscope"
        case .keyboard: "keyboard"
        case .diagnostics: "waveform.path.ecg"
        }
    }

    var subtitle: String {
        switch self {
        case .general: "Connection and hand preference"
        case .pointer: "Movement, precision, and physical click"
        case .scrolling: "One-thumb rail, speed, and momentum"
        case .buttons: "A clear map of every physical control"
        case .airPointer: "Move the pointer by moving the remote"
        case .keyboard: "Remote-friendly text entry"
        case .diagnostics: "Connection health and motion capture"
        }
    }
}

struct RemoMouseSettingsView: View {
    @Bindable var model: RemoMouseModel
    @State private var selection = RemoMouseSettingsDestination.pointer
    @State private var showsCalibration = false

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 205, ideal: 218, max: 240)
        } detail: {
            ZStack {
                LinearGradient(
                    colors: [RemoMouseVisualLanguage.accent.opacity(0.075), .clear, RemoMouseVisualLanguage.mint.opacity(0.035)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        RemoMouseSectionTitle(
                            title: selection.rawValue,
                            subtitle: selection.subtitle,
                            symbol: selection.symbol
                        )
                        destinationView
                    }
                    .frame(maxWidth: 720, alignment: .topLeading)
                    .padding(32)
                }
            }
        }
        .frame(minWidth: 860, idealWidth: 940, minHeight: 610, idealHeight: 680)
        .sheet(isPresented: $showsCalibration) {
            CalibrationView(model: model)
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "appletvremote.gen1.fill")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(RemoMouseVisualLanguage.accent.gradient, in: .rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 2) {
                    Text("RemoMouse").font(.headline)
                    Text(model.connection == .connected ? "Remote connected" : model.connection.rawValue)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)

            List(RemoMouseSettingsDestination.allCases, selection: $selection) { destination in
                Label(destination.rawValue, systemImage: destination.symbol)
                    .tag(destination)
                    .padding(.vertical, 2)
            }
            .listStyle(.sidebar)

            HStack(spacing: 7) {
                Circle()
                    .fill(model.isEnabled ? RemoMouseVisualLanguage.mint : .secondary)
                    .frame(width: 7, height: 7)
                Text(model.isEnabled ? "Remote control active" : "RemoMouse paused")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(16)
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
        VStack(spacing: 18) {
            RemoMouseCard {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().fill(connectionColor.opacity(0.14))
                        Image(systemName: connectionSymbol)
                            .font(.system(size: 25, weight: .medium))
                            .foregroundStyle(connectionColor)
                    }
                    .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.isEnabled ? model.connection.rawValue : "RemoMouse paused")
                            .font(.title3.weight(.semibold))
                        Text(model.hasAccessibility ? "Ready to control this Mac" : "Accessibility permission is still required")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Enabled", isOn: enabledBinding).labelsHidden()
                }
            }

            RemoMouseCard {
                VStack(spacing: 14) {
                    RemoMouseSettingRow("Holding Hand", detail: "Places the smart scroll rail under your natural thumb approach") {
                        Picker("Holding Hand", selection: handednessBinding) {
                            Text("Left").tag(SiriRemoteHandedness.left)
                            Text("Right").tag(SiriRemoteHandedness.right)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 180)
                    }
                    if !model.hasAccessibility {
                        RemoMouseDivider()
                        RemoMouseSettingRow("Accessibility", detail: "Needed to move, click, scroll, and type") {
                            Button("Open Settings…") { model.requestAccessibility() }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
        }
    }

    private var pointerView: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top, spacing: 18) {
                RemoMouseCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("LIVE THUMB POSITION")
                            .font(.caption2.weight(.bold))
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                        RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                            .frame(height: 175)
                        Label("Physical clicks stay anchored until you deliberately drag", systemImage: "scope")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)

                RemoMouseCard {
                    VStack(alignment: .leading, spacing: 13) {
                        Label("One Thumb, Three Intentions", systemImage: "hand.point.up.left.fill")
                            .font(.headline)
                        intentRow("Aim", detail: "Glide anywhere on the surface", symbol: "cursorarrow.motionlines")
                        intentRow("Click", detail: "Press without pointer jump", symbol: "cursorarrow.click")
                        intentRow("Drag", detail: "Press, then move deliberately", symbol: "rectangle.and.hand.point.up.left")
                    }
                }
                .frame(width: 285)
            }

            RemoMouseCard {
                VStack(spacing: 14) {
                    RemoMouseSettingRow("Feel", detail: "Affects pointer acceleration and scrolling together") {
                        Picker("Feel", selection: presetBinding) {
                            Text("Precise").tag(SiriRemoteSpeedPreset.precise)
                            Text("Balanced").tag(SiriRemoteSpeedPreset.balanced)
                            Text("Fast").tag(SiriRemoteSpeedPreset.fast)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 285)
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Pointer Speed") {
                        HStack {
                            Image(systemName: "tortoise.fill").foregroundStyle(.secondary)
                            Slider(value: pointerSpeedBinding, in: 2...14, step: 0.5)
                                .tint(RemoMouseVisualLanguage.accent)
                            Image(systemName: "hare.fill").foregroundStyle(.secondary)
                        }
                        .frame(width: 300)
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Tap to Click", detail: "Physical press remains the most stable default") {
                        Toggle("Tap to Click", isOn: tapToClickBinding).labelsHidden()
                    }
                }
            }

            HStack {
                Button("Personalize for My Thumb…", systemImage: "wand.and.stars") { showsCalibration = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("Restore Balanced Defaults") { model.resetErgonomicProfile() }
                    .controlSize(.large)
                Spacer()
            }
        }
    }

    private var scrollingView: some View {
        VStack(spacing: 18) {
            RemoMouseCard {
                HStack(spacing: 26) {
                    RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                        .frame(width: 330, height: 205)
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Smart Thumb Rail", systemImage: "arrow.up.and.down.circle.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(RemoMouseVisualLanguage.accent)
                        Text("Begin vertically on the blue edge. Once scrolling locks, your thumb can drift inward naturally without moving the pointer.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Label("Horizontal intent escapes back to pointer control", systemImage: "arrow.turn.up.left")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            RemoMouseCard {
                VStack(spacing: 14) {
                    RemoMouseSettingRow("Rail Width", detail: "Wider is easier to find; narrower leaves more aiming space") {
                        HStack {
                            Slider(value: railWidthBinding, in: 0.14...0.24, step: 0.01)
                                .tint(RemoMouseVisualLanguage.accent)
                            Text(model.ergonomicProfile.railWidth, format: .percent.precision(.fractionLength(0)))
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                        .frame(width: 300)
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Scroll Speed") {
                        Slider(value: scrollSpeedBinding, in: 2...14, step: 0.5)
                            .tint(RemoMouseVisualLanguage.accent)
                            .frame(width: 300)
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Momentum", detail: "Continue naturally after a deliberate flick") {
                        Toggle("Momentum", isOn: momentumBinding).labelsHidden()
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Direction", detail: "Uses the Natural scrolling choice in macOS") {
                        Text("Follow macOS").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var buttonsView: some View {
        HStack(alignment: .top, spacing: 18) {
            buttonGroup("Touch Surface", rows: [
                ("Physical Press", "Primary Click", "cursorarrow.click"),
                ("Press + Move", "Drag", "rectangle.and.hand.point.up.left"),
                ("Right Thumb Rail", "Scroll", "arrow.up.and.down")
            ])
            buttonGroup("Remote Buttons", rows: [
                ("Menu", "Pause / Resume", "pause.circle"),
                ("Play / Pause", "Change Mode", "arrow.triangle.2.circlepath"),
                ("Home / TV", "Mission Control", "rectangle.3.group"),
                ("Volume", "Pointer Speed", "cursorarrow.motionlines")
            ])
        }
    }

    private func buttonGroup(_ title: String, rows: [(String, String, String)]) -> some View {
        RemoMouseCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.headline)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { RemoMouseDivider() }
                    HStack(spacing: 12) {
                        Image(systemName: row.2)
                            .foregroundStyle(RemoMouseVisualLanguage.accent)
                            .frame(width: 28, height: 28)
                            .background(RemoMouseVisualLanguage.accent.opacity(0.10), in: .rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.0).font(.subheadline.weight(.medium))
                            Text(row.1).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var airPointerView: some View {
        RemoMouseCard {
            VStack(spacing: 20) {
                ZStack {
                    Circle().fill((model.hasAirPointer ? RemoMouseVisualLanguage.accent : Color.secondary).opacity(0.11))
                    Image(systemName: "gyroscope")
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(model.hasAirPointer ? RemoMouseVisualLanguage.accent : .secondary)
                }
                .frame(width: 82, height: 82)
                Text(model.hasAirPointer ? "Motion Ready" : "Motion Not Detected")
                    .font(.title2.weight(.semibold))
                Text(model.hasAirPointer
                     ? "Choose Air Pointer in the menu-bar popover, then hold still briefly to establish a neutral pose."
                     : "Air Pointer appears automatically when this remote and macOS provide real gyroscope samples. Touch control remains fully available.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                if model.hasAirPointer {
                    Button("Use Air Pointer", systemImage: "gyroscope") { model.selectMode(.airPointer) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
        }
    }

    private var keyboardView: some View {
        VStack(spacing: 18) {
            RemoMouseCard {
                VStack(spacing: 18) {
                    HStack(spacing: 7) {
                        ForEach(["Q", "W", "E", "R", "T", "Y", "U"], id: \.self) { key in
                            Text(key)
                                .font(.caption.weight(.medium))
                                .frame(width: 42, height: 34)
                                .background(.primary.opacity(0.07), in: .rect(cornerRadius: 8))
                        }
                    }
                    Text("The keyboard opens only after the remote focuses a text field and positions itself away from what you are typing.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            RemoMouseCard {
                VStack(spacing: 14) {
                    RemoMouseSettingRow("Show Automatically", detail: "Only for text fields focused using RemoMouse") {
                        Toggle("Show Automatically", isOn: $model.automaticKeyboard).labelsHidden()
                    }
                    RemoMouseDivider()
                    RemoMouseSettingRow("Keyboard Preview", detail: "Secure fields never expose their contents") {
                        Button(model.isKeyboardVisible ? "Hide Keyboard" : "Show Keyboard") {
                            model.isKeyboardVisible ? model.hideKeyboard() : model.showKeyboard()
                        }
                    }
                }
            }
        }
    }

    private var diagnosticsView: some View {
        VStack(spacing: 18) {
            RemoMouseCard {
                VStack(spacing: 14) {
                    diagnosticRow("Connection", value: model.connection.rawValue, symbol: connectionSymbol, color: connectionColor)
                    RemoMouseDivider()
                    diagnosticRow("Last Activity", value: model.lastInput, symbol: "waveform", color: RemoMouseVisualLanguage.accent)
                    RemoMouseDivider()
                    diagnosticRow("Accessibility", value: model.hasAccessibility ? "Allowed" : "Required", symbol: "hand.raised.fill", color: model.hasAccessibility ? RemoMouseVisualLanguage.mint : .orange)
                }
            }
            RemoMouseCard {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Motion Capture", systemImage: "gyroscope")
                        .font(.headline)
                    if model.isCapturingMotion {
                        ProgressView(value: Double(model.motionCaptureElapsed), total: 20)
                            .tint(RemoMouseVisualLanguage.accent)
                        Text(model.motionCaptureInstruction).foregroundStyle(.secondary)
                        HStack {
                            Text("\(model.motionCaptureReportCount) reports").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Cancel", role: .cancel) { model.cancelMotionCapture() }
                        }
                    } else {
                        Text(model.motionCaptureStatus.isEmpty ? "Capture a short local sensor trace when diagnosing Air Pointer availability." : model.motionCaptureStatus)
                            .foregroundStyle(.secondary)
                        Button("Capture Motion Diagnostics…") { model.startMotionCapture() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }

    private func intentRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(RemoMouseVisualLanguage.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func diagnosticRow(_ title: String, value: String, symbol: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 24)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(get: { model.isEnabled }, set: { value in
            if value != model.isEnabled { model.toggle() }
        })
    }

    private var handednessBinding: Binding<SiriRemoteHandedness> { profileBinding(\.handedness) }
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

    private func profileBinding<Value>(_ keyPath: WritableKeyPath<SiriRemoteErgonomicProfile, Value>) -> Binding<Value> {
        Binding(
            get: { model.ergonomicProfile[keyPath: keyPath] },
            set: { value in
                var profile = model.ergonomicProfile
                profile[keyPath: keyPath] = value
                model.applyErgonomicProfile(profile)
            }
        )
    }

    private var connectionColor: Color {
        if !model.isEnabled { return .secondary }
        return switch model.connection {
        case .connected: RemoMouseVisualLanguage.mint
        case .sleeping: .orange
        case .looking: RemoMouseVisualLanguage.accent
        }
    }

    private var connectionSymbol: String {
        if !model.isEnabled { return "pause.circle.fill" }
        return switch model.connection {
        case .connected: "checkmark.circle.fill"
        case .sleeping: "moon.zzz.fill"
        case .looking: "antenna.radiowaves.left.and.right"
        }
    }
}
