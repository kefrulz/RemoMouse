import CoreGraphics

enum DisplayCoordinateResolver {
    static func clamp(_ point: CGPoint, to frames: [CGRect]) -> CGPoint {
        let usableFrames = frames.filter { !$0.isEmpty && !$0.isNull && !$0.isInfinite }
        guard !usableFrames.isEmpty else { return point }
        if usableFrames.contains(where: { $0.contains(point) }) { return point }

        return usableFrames
            .map { frame -> (point: CGPoint, distance: CGFloat) in
                let maximumX = frame.maxX - 1
                let maximumY = frame.maxY - 1
                let candidate = CGPoint(
                    x: min(max(point.x, frame.minX), maximumX),
                    y: min(max(point.y, frame.minY), maximumY)
                )
                let distance = pow(candidate.x - point.x, 2) + pow(candidate.y - point.y, 2)
                return (candidate, distance)
            }
            .min(by: { $0.distance < $1.distance })?.point ?? point
    }
}
