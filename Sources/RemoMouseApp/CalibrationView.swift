import SwiftUI
import RemoMouseHardware

struct CalibrationView: View {
    private struct Stage {
        let title: String
        let instruction: String
        let symbol: String
    }

    private static let stages = [
        Stage(title: "Natural Rest", instruction: "Place and lift your thumb five times without trying to move it.", symbol: "hand.point.up.left"),
        Stage(title: "Small Targets", instruction: "Move slowly between the targets. Accuracy matters more than speed.", symbol: "scope"),
        Stage(title: "Across the Screen", instruction: "Make several comfortable, faster sweeps across the surface.", symbol: "arrow.left.and.right"),
        Stage(title: "Precise Click", instruction: "Aim at the center and physically click ten times.", symbol: "cursorarrow.click"),
        Stage(title: "Click and Drag", instruction: "Press, hold, and move past the target three times.", symbol: "rectangle.and.hand.point.up.left"),
        Stage(title: "Natural Scroll", instruction: "Start at the right edge: scroll slowly, then finish with a flick.", symbol: "scroll"),
    ]

    @Bindable var model: RemoMouseModel
    @Environment(\.dismiss) private var dismiss
    @State private var stageIndex = 0
    @State private var isReviewing = false
    @State private var didApply = false
    @State private var lastSample: SiriRemoteMultitouchSample?
    @State private var stationaryDeltas: [Double] = []
    @State private var contactAreas: [Double] = []
    @State private var clickTravel: [Double] = []
    @State private var scrollStarts: [Double] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Personalize for My Thumb", systemImage: "hand.point.up.left.fill")
                    .font(.headline)
                Spacer()
                Text(isReviewing ? "Ready" : "\(stageIndex + 1) of \(Self.stages.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(20)

            Divider()

            VStack(spacing: 24) {
                if isReviewing {
                    review
                } else {
                    stage
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { cancel() }
                Spacer()
                if isReviewing {
                    Button("Apply Personalization") { apply() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(stageIndex == Self.stages.count - 1 ? "Review" : "Continue") {
                        advance()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
        }
        .frame(width: 620, height: 560)
        .onAppear { model.beginCalibration() }
        .onDisappear {
            if !didApply { model.endCalibration() }
        }
        .onChange(of: model.touchPreviewSample) { _, sample in record(sample) }
        .interactiveDismissDisabled(model.isCalibrating)
    }

    private var stage: some View {
        let current = Self.stages[stageIndex]
        return VStack(spacing: 20) {
            Image(systemName: current.symbol)
                .font(.system(size: 40, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
            Text(current.title)
                .font(.title2.bold())
            Text(current.instruction)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430)
            RemoteTouchPreview(sample: model.touchPreviewSample, profile: model.ergonomicProfile)
                .frame(width: 390)
            if stageIndex == 1 {
                HStack(spacing: 54) {
                    target
                    target
                    target
                }
            }
        }
    }

    private var review: some View {
        let candidate = fittedProfile
        return VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 46))
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity)
            Text("Your one-thumb profile is ready")
                .font(.title2.bold())
                .frame(maxWidth: .infinity)
            Text("RemoMouse used your stationary contact, click movement, and edge approach to keep aiming stable without making movement feel heavy.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 12) {
                GridRow { Text("Pointer stability"); Text(candidate.pointerDeadZone, format: .number.precision(.fractionLength(5))).monospacedDigit() }
                GridRow { Text("Drag threshold"); Text(candidate.dragThreshold, format: .percent.precision(.fractionLength(0))).monospacedDigit() }
                GridRow { Text("Thumb rail"); Text(candidate.railWidth, format: .percent.precision(.fractionLength(0))).monospacedDigit() }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var target: some View {
        Circle()
            .fill(.tint.opacity(0.18))
            .overlay(Circle().stroke(.tint, lineWidth: 2))
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }

    private var fittedProfile: SiriRemoteErgonomicProfile {
        var fitted = SiriRemoteCalibrationFitter.fit(
            stationaryDeltas: stationaryDeltas,
            contactAreas: contactAreas,
            clickTravel: clickTravel,
            scrollStarts: scrollStarts
        )
        fitted.pointerSpeed = model.ergonomicProfile.pointerSpeed
        fitted.scrollSpeed = model.ergonomicProfile.scrollSpeed
        fitted.handedness = model.ergonomicProfile.handedness
        fitted.tapToClick = model.ergonomicProfile.tapToClick
        fitted.momentumEnabled = model.ergonomicProfile.momentumEnabled
        return fitted.validated()
    }

    private func advance() {
        lastSample = nil
        if stageIndex < Self.stages.count - 1 {
            stageIndex += 1
        } else {
            isReviewing = true
        }
    }

    private func record(_ sample: SiriRemoteMultitouchSample?) {
        guard !isReviewing else { return }
        guard let sample, sample.isContact else {
            lastSample = nil
            return
        }
        contactAreas.append(sample.contactArea)
        if lastSample == nil, stageIndex == 5 {
            scrollStarts.append(sample.x)
        }
        if let prior = lastSample {
            let travel = hypot(sample.x - prior.x, sample.y - prior.y)
            switch stageIndex {
            case 0: stationaryDeltas.append(travel)
            case 3, 4: clickTravel.append(travel)
            default: break
            }
        }
        lastSample = sample
    }

    private func apply() {
        didApply = true
        model.endCalibration(applying: fittedProfile)
        dismiss()
    }

    private func cancel() {
        model.endCalibration()
        dismiss()
    }
}
