import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class KeyboardOverlayState {
    var isShifted = false
    var isSecure = false
    var action: (String) -> Void = { _ in }

    let rows = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m", ",", ".", "?"],
    ]

    func label(for key: String) -> String {
        isShifted ? key.uppercased() : key
    }

    func press(_ key: String) {
        action(label(for: key))
        if isShifted { isShifted = false }
    }
}

struct KeyboardOverlayView: View {
    @Bindable var state: KeyboardOverlayState
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Label(state.isSecure ? "Secure Keyboard" : "Smart Keyboard",
                      systemImage: state.isSecure ? "lock.fill" : "keyboard")
                    .font(.headline)
                Spacer()
                Button("Hide", systemImage: "chevron.down", action: dismiss)
                    .buttonStyle(.borderless)
            }
            .padding(.horizontal, 6)

            ForEach(Array(state.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 7) {
                    ForEach(row, id: \.self) { key in
                        keyButton(state.label(for: key)) { state.press(key) }
                    }
                }
            }

            HStack(spacing: 8) {
                keyButton("⇧", width: 78, selected: state.isShifted) {
                    state.isShifted.toggle()
                }
                keyButton("⌫", width: 78) { state.action("backspace") }
                keyButton("space", width: 390) { state.action(" ") }
                keyButton("return", width: 120) { state.action("return") }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 30, y: 12)
        .padding(20)
    }

    private func keyButton(
        _ title: String,
        width: CGFloat = 72,
        selected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .frame(width: width, height: 43)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(selected ? Color.accentColor : Color.primary.opacity(0.10),
                    in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(.white.opacity(selected ? 0.35 : 0.12), lineWidth: 1)
        }
        .accessibilityLabel(title)
    }
}

@MainActor
final class KeyboardOverlayController {
    private let state = KeyboardOverlayState()
    private var panel: NSPanel?
    var onVisibilityChanged: (Bool) -> Void = { _ in }

    init() {
        state.action = { [weak self] key in self?.send(key) }
    }

    func show(context: FocusedTextContext) {
        state.isSecure = context.isSecure
        let panel = panel ?? makePanel()
        self.panel = panel
        position(panel, near: context.frame)
        panel.orderFrontRegardless()
        onVisibilityChanged(true)
    }

    func showManually() {
        let panel = panel ?? makePanel()
        self.panel = panel
        let screen = NSScreen.main?.visibleFrame ?? .zero
        panel.setFrameOrigin(CGPoint(
            x: screen.midX - panel.frame.width / 2,
            y: screen.minY + 28
        ))
        panel.orderFrontRegardless()
        onVisibilityChanged(true)
    }

    func hide() {
        panel?.orderOut(nil)
        onVisibilityChanged(false)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 860, height: 330),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: KeyboardOverlayView(
            state: state,
            dismiss: { [weak self] in self?.hide() }
        ))
        return panel
    }

    private func position(_ panel: NSPanel, near focusedFrame: CGRect) {
        let quartzCenter = CGPoint(x: focusedFrame.midX, y: focusedFrame.midY)
        let match = NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return false }
            return CGDisplayBounds(CGDirectDisplayID(number.uint32Value)).contains(quartzCenter)
        }
        guard let screen = match ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
            .map { CGDirectDisplayID($0.uint32Value) }
        let quartzBounds = displayID.map(CGDisplayBounds) ?? CGRect(
            x: screen.frame.minX,
            y: 0,
            width: screen.frame.width,
            height: screen.frame.height
        )
        let field = CGRect(
            x: screen.frame.minX + focusedFrame.minX - quartzBounds.minX,
            y: screen.frame.maxY - (focusedFrame.maxY - quartzBounds.minY),
            width: focusedFrame.width,
            height: focusedFrame.height
        )
        let x = min(max(field.midX - panel.frame.width / 2, visible.minX + 12),
                    visible.maxX - panel.frame.width - 12)
        let gap: CGFloat = 16
        let above = field.maxY + gap
        let below = field.minY - gap - panel.frame.height
        let y: CGFloat
        if below >= visible.minY + 12 {
            y = below
        } else if above + panel.frame.height <= visible.maxY - 12 {
            y = above
        } else if field.midY > visible.midY {
            y = visible.minY + 12
        } else {
            y = visible.maxY - panel.frame.height - 12
        }
        panel.setFrameOrigin(CGPoint(x: x, y: y))
    }

    private func send(_ key: String) {
        if key == "backspace" {
            postKey(code: 51)
        } else if key == "return" {
            postKey(code: 36)
        } else {
            postText(key)
        }
    }

    private func postKey(code: CGKeyCode) {
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }

    private func postText(_ text: String) {
        let utf16 = Array(text.utf16)
        utf16.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
            down?.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: base)
            down?.post(tap: .cghidEventTap)
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
            up?.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: base)
            up?.post(tap: .cghidEventTap)
        }
    }
}
