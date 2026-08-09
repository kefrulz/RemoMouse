import RemoMouseDomain
import SwiftUI

struct ProbeView: View {
    @State private var model = ProbeModel()

    var body: some View {
        Form {
            Section("Connection") {
                LabeledContent("GameController") {
                    statusLabel(
                        model.state.observed.contains(.gameController),
                        waiting: model.isRunning
                    )
                }
                LabeledContent("CoreHID diagnostics") {
                    statusLabel(
                        model.state.observed.contains(.coreHID),
                        waiting: model.isRunning
                    )
                }
                LabeledContent("Latest activity", value: model.lastEvent)
            }

            Section("Live Input") {
                LabeledContent("Touch surface") {
                    if let touch = model.currentTouch {
                        Text("x \(touch.x, format: .number.precision(.fractionLength(3)))  ·  y \(touch.y, format: .number.precision(.fractionLength(3)))")
                            .monospacedDigit()
                    } else {
                        Text("No touch yet").foregroundStyle(.secondary)
                    }
                }
                buttonStrip
                LabeledContent("Motion") {
                    if let motion = model.currentMotion {
                        Text("g \(motion.gravityX, format: .number.precision(.fractionLength(2))), \(motion.gravityY, format: .number.precision(.fractionLength(2))), \(motion.gravityZ, format: .number.precision(.fractionLength(2)))")
                            .monospacedDigit()
                    } else {
                        Text("No motion yet").foregroundStyle(.secondary)
                    }
                }
            }

            Section("Capture Script") {
                scriptRow(1, "Wake the remote", done: connectionObserved)
                scriptRow(2, "Move slowly left/right and up/down", done: touchObserved)
                scriptRow(3, "Make four fast edge-to-edge swipes", done: touchObserved)
                scriptRow(4, "Click, double-click, then hold for two seconds", done: model.observedButtons.contains(.touchClick))
                scriptRow(5, "Press Menu, Home, Play/Pause, Volume Up, Volume Down, and Siri", done: requiredButtons.isSubset(of: model.observedButtons))
                scriptRow(6, "Rotate and tilt on all three axes for five seconds", done: model.state.observed.contains(.motion))
                scriptRow(7, "Leave the remote untouched for ten seconds", done: model.state.phase == .complete)
                scriptRow(8, "Stop capture and generate the report", done: model.state.phase == .complete)
            }

            Section("Privacy") {
                Label(
                    "Identifiers are redacted before writing. Raw captures remain local in Application Support.",
                    systemImage: "hand.raised.fill"
                )
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) { actionBar }
        .frame(minWidth: 680, idealWidth: 740, minHeight: 690, idealHeight: 760)
        .navigationTitle("Siri Remote Hardware Probe")
    }

    private var actionBar: some View {
        HStack {
            if model.state.phase == .failed {
                Label(model.state.failureMessage ?? "Probe failed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .lineLimit(2)
            } else if model.state.phase == .complete {
                Label("Capture complete", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            Spacer()
            Button("Reveal Capture") { model.revealCapture() }
                .disabled(model.captureURL == nil)
            Button("Reveal Report") { model.revealReport() }
                .disabled(model.reportURL == nil)
            if model.isRunning {
                Button("Stop and Generate Report") { model.stop() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button(model.state.phase == .failed ? "Retry" : "Start Capture") { model.start() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .background(.bar)
    }

    private var buttonStrip: some View {
        LabeledContent("Buttons") {
            HStack(spacing: 6) {
                ForEach(RemoteButton.allCases, id: \.self) { button in
                    Text(shortTitle(button))
                        .font(.caption)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            model.pressedButtons.contains(button) ? Color.accentColor : Color.secondary.opacity(0.12),
                            in: Capsule()
                        )
                        .foregroundStyle(model.pressedButtons.contains(button) ? .white : .secondary)
                }
            }
        }
    }

    private func statusLabel(_ connected: Bool, waiting: Bool) -> some View {
        Label(
            connected ? "Detected" : (waiting ? "Searching" : "Not detected"),
            systemImage: connected ? "checkmark.circle.fill" : (waiting ? "wave.3.right" : "minus.circle")
        )
        .foregroundStyle(connected ? .green : .secondary)
    }

    private func scriptRow(_ number: Int, _ title: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .foregroundStyle(done ? .green : .secondary)
                .imageScale(.large)
            Text(title)
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private var connectionObserved: Bool {
        model.state.observed.contains(.gameController) || model.state.observed.contains(.coreHID)
    }

    private var touchObserved: Bool {
        model.state.observed.contains(.touch)
    }

    private var requiredButtons: Set<RemoteButton> {
        [.touchClick, .menu, .home, .playPause, .volumeUp, .volumeDown, .siri]
    }

    private func shortTitle(_ button: RemoteButton) -> String {
        switch button {
        case .touchClick: "Click"
        case .menu: "Menu"
        case .home: "Home"
        case .playPause: "Play"
        case .volumeUp: "Vol+"
        case .volumeDown: "Vol−"
        case .siri: "Siri"
        }
    }
}
