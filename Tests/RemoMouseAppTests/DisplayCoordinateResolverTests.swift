import CoreGraphics
import Testing
@testable import RemoMouseApp

@Test func coordinateResolverClampsAcrossDisplaysAboveAndLeftOfPrimary() {
    let frames = [
        CGRect(x: 0, y: 0, width: 1_440, height: 900),
        CGRect(x: -1_080, y: -300, width: 1_080, height: 1_920),
    ]

    #expect(
        DisplayCoordinateResolver.clamp(CGPoint(x: -500, y: 1_200), to: frames)
            == CGPoint(x: -500, y: 1_200)
    )
    #expect(DisplayCoordinateResolver.clamp(CGPoint(x: 2_000, y: 500), to: frames).x == 1_439)
}

@Test func coordinateResolverChoosesNearestDisplayAcrossLayoutGap() {
    let frames = [
        CGRect(x: 0, y: 0, width: 1_000, height: 800),
        CGRect(x: 1_200, y: 200, width: 800, height: 600),
    ]

    #expect(
        DisplayCoordinateResolver.clamp(CGPoint(x: 1_100, y: 100), to: frames)
            == CGPoint(x: 999, y: 100)
    )
}
