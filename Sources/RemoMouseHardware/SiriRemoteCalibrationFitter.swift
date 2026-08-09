import Foundation

public enum SiriRemoteCalibrationFitter {
    public static func fit(
        stationaryDeltas: [Double],
        contactAreas: [Double],
        clickTravel: [Double],
        scrollStarts: [Double]
    ) -> SiriRemoteErgonomicProfile {
        let stationary = usable(stationaryDeltas)
        let areas = usable(contactAreas)
        let clicks = usable(clickTravel)
        let scroll = usable(scrollStarts)
        guard !stationary.isEmpty, !areas.isEmpty, !clicks.isEmpty, !scroll.isEmpty else {
            return .balanced
        }

        let area = percentile(areas, 0.75)
        let areaFactor = min(max((area - 0.002) / 0.012, 0), 1)
        var result = SiriRemoteErgonomicProfile.balanced
        result.pointerDeadZone = percentile(stationary, 0.95) * (1.30 + areaFactor * 0.20)
        result.dragThreshold = percentile(clicks, 0.95) * 1.75
        result.railWidth = 1 - percentile(scroll, 0.50)
        return result.validated()
    }

    private static func usable(_ values: [Double]) -> [Double] {
        values.filter { $0.isFinite && $0 >= 0 }.sorted()
    }

    private static func percentile(_ sorted: [Double], _ fraction: Double) -> Double {
        guard sorted.count > 1 else { return sorted.first ?? 0 }
        let position = min(max(fraction, 0), 1) * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = Int(position.rounded(.up))
        guard lower != upper else { return sorted[lower] }
        let weight = position - Double(lower)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * weight
    }
}
