import SwiftUI

struct ProbeView: View {
    var body: some View {
        ContentUnavailableView(
            "Hardware probe not started",
            systemImage: "appletvremote.gen1",
            description: Text("Connect the probe to begin validating the remote.")
        )
        .frame(minWidth: 560, minHeight: 420)
    }
}
