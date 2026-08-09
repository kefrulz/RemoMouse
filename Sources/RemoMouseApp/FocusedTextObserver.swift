import AppKit
import ApplicationServices

struct FocusedTextContext: Equatable {
    let frame: CGRect
    let isSecure: Bool
}

@MainActor
final class FocusedTextObserver {
    private(set) var currentContext: FocusedTextContext?
    private var task: Task<Void, Never>?
    private let handler: (FocusedTextContext?) -> Void

    init(handler: @escaping (FocusedTextContext?) -> Void) {
        self.handler = handler
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
    }

    deinit { task?.cancel() }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func refresh() {
        guard AXIsProcessTrusted(), let element = focusedElement() else {
            update(nil)
            return
        }
        var roleValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue) == .success,
              let role = roleValue as? String
        else {
            update(nil)
            return
        }

        let editableRoles: Set<String> = [
            kAXTextFieldRole as String,
            kAXTextAreaRole as String,
            kAXComboBoxRole as String,
            "AXSearchField",
        ]
        var settable = DarwinBoolean(false)
        let canSetValue = AXUIElementIsAttributeSettable(
            element,
            kAXValueAttribute as CFString,
            &settable
        ) == .success && settable.boolValue
        guard editableRoles.contains(role), canSetValue else {
            update(nil)
            return
        }

        var subroleValue: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleValue)
        let subrole = subroleValue as? String
        update(FocusedTextContext(
            frame: frame(of: element),
            isSecure: subrole == "AXSecureTextField"
        ))
    }

    private func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            system,
            kAXFocusedUIElementAttribute as CFString,
            &value
        ) == .success else { return nil }
        return (value as! AXUIElement)
    }

    private func frame(of element: AXUIElement) -> CGRect {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        var position = CGPoint.zero
        var size = CGSize.zero
        if AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
           let positionValue,
           CFGetTypeID(positionValue) == AXValueGetTypeID() {
            AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        }
        if AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
           let sizeValue,
           CFGetTypeID(sizeValue) == AXValueGetTypeID() {
            AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: position, size: size)
    }

    private func update(_ context: FocusedTextContext?) {
        guard context != currentContext else { return }
        currentContext = context
        handler(context)
    }
}
