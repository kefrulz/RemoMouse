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

                Text(model.lastInput)
                    .font(.caption)
                    .foregroundStyle(.secondary)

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
