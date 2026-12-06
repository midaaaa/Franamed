//
//  PvPCodeInput.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import SwiftUI
import UIKit

/// The invisible field behind the room-code digits, the usual one-time-code pattern:
/// the system field only takes the keyboard, the digits are drawn by SwiftUI on top.
/// It never shows its own text, caret, selection or edit menu, and any tap leaves the caret at the end,
/// so the drawn digits are the only thing you see. A tap anywhere else on screen puts the keyboard away.
struct PvPCodeInput: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let length: Int
    let isLocked: Bool

    func makeCoordinator() -> Coordinator { Coordinator(input: self) }

    func makeUIView(context: Context) -> CodeField {
        let field = CodeField()
        field.keyboardType = .numberPad
        field.textContentType = .oneTimeCode
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.textColor = .clear
        field.tintColor = .clear
        field.backgroundColor = .clear
        field.borderStyle = .none
        field.delegate = context.coordinator
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        field.accessibilityLabel = "Код комнаты"
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: CodeField, context: Context) {
        context.coordinator.input = self
        if field.text != text { field.text = text }
        field.isUserInteractionEnabled = !isLocked
        guard field.window != nil else { return }
        if isFocused, !isLocked, !field.isFirstResponder {
            DispatchQueue.main.async { field.becomeFirstResponder() }
        } else if (!isFocused || isLocked), field.isFirstResponder {
            DispatchQueue.main.async { field.resignFirstResponder() }
        }
    }

    final class CodeField: UITextField {
        var onFocusChange: ((Bool) -> Void)?
        private var outsideTap: UITapGestureRecognizer?

        // Nothing of the system field should ever be seen or picked.
        override func caretRect(for position: UITextPosition) -> CGRect { .zero }
        override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
        override func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
        override func buildMenu(with builder: any UIMenuBuilder) {
            builder.remove(menu: .standardEdit)
            builder.remove(menu: .lookup)
            builder.remove(menu: .share)
            super.buildMenu(with: builder)
        }

        override func becomeFirstResponder() -> Bool {
            let became = super.becomeFirstResponder()
            if became {
                selectedTextRange = textRange(from: endOfDocument, to: endOfDocument)
                installOutsideTap()
                onFocusChange?(true)
            }
            return became
        }

        override func resignFirstResponder() -> Bool {
            let resigned = super.resignFirstResponder()
            if resigned {
                removeOutsideTap()
                onFocusChange?(false)
            }
            return resigned
        }

        /// The native way to put the keyboard away on a tap elsewhere: a window tap that never
        /// steals the touch from whatever was tapped.
        private func installOutsideTap() {
            guard outsideTap == nil, let window else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(tappedOutside(_:)))
            tap.cancelsTouchesInView = false
            tap.requiresExclusiveTouchType = false
            window.addGestureRecognizer(tap)
            outsideTap = tap
        }

        private func removeOutsideTap() {
            guard let outsideTap else { return }
            outsideTap.view?.removeGestureRecognizer(outsideTap)
            self.outsideTap = nil
        }

        @objc private func tappedOutside(_ tap: UITapGestureRecognizer) {
            let point = tap.location(in: self)
            guard !bounds.insetBy(dx: -8, dy: -12).contains(point) else { return }
            _ = resignFirstResponder()
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var input: PvPCodeInput

        init(input: PvPCodeInput) {
            self.input = input
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            (textField as? CodeField)?.onFocusChange = { [weak self] focused in
                guard let self, self.input.isFocused != focused else { return }
                self.input.isFocused = focused
            }
            if !input.isFocused { input.isFocused = true }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if input.isFocused { input.isFocused = false }
        }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            let end = textField.endOfDocument
            guard textField.selectedTextRange?.start != end || textField.selectedTextRange?.isEmpty == false else { return }
            textField.selectedTextRange = textField.textRange(from: end, to: end)
        }

        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                       replacementString string: String) -> Bool {
            let current = textField.text ?? ""
            guard let swapped = Range(range, in: current) else { return false }
            let digits = current.replacingCharacters(in: swapped, with: string).filter(\.isNumber)
            let next = String(digits.prefix(input.length))
            textField.text = next
            if input.text != next { input.text = next }
            return false
        }

        @objc func changed(_ field: UITextField) {
            let next = String((field.text ?? "").filter(\.isNumber).prefix(input.length))
            if input.text != next { input.text = next }
        }
    }
}
