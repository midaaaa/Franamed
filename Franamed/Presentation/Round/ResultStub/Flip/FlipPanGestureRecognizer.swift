//
//  FlipPanGestureRecognizer.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 25.09.2026.
//

import UIKit

final class FlipPanGestureRecognizer: UIPanGestureRecognizer {
    var onTouchesBegan: (() -> Void)?
    var onTouchSample: ((TimeInterval, CGFloat) -> Void)?

    private weak var activeTouch: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if activeTouch == nil {
            activeTouch = touches.first
        }
        super.touchesBegan(touches, with: event)
        guard let activeTouch, touches.contains(activeTouch) else { return }
        onTouchesBegan?()
        record(activeTouch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let activeTouch, touches.contains(activeTouch) else { return }
        record(activeTouch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        if let activeTouch, touches.contains(activeTouch) {
            self.activeTouch = nil
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        if let activeTouch, touches.contains(activeTouch) {
            self.activeTouch = nil
        }
    }

    override func reset() {
        super.reset()
        activeTouch = nil
    }

    private func record(_ touch: UITouch, event: UIEvent) {
        guard let view else { return }
        for sample in event.coalescedTouches(for: touch) ?? [touch] {
            onTouchSample?(sample.timestamp, sample.location(in: view).x)
        }
    }
}
