//
//  PvPPasteControl.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import SwiftUI
import UIKit

/// The system paste control, icon only and filled with the paper's own colour, so on the stub it reads as a bare symbol.
/// Being the system control, a tap pastes without the "Allow Paste" prompt.
struct PvPPasteControl: UIViewRepresentable {
    let tint: Color
    /// The stub's paper: the system refuses a clear fill, so the fill matches the paper instead.
    let paper: Color
    let isEnabled: Bool
    let onPaste: (String) -> Void

    func makeUIView(context: Context) -> Host {
        let host = Host()
        host.backgroundColor = .clear
        host.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        let configuration = UIPasteControl.Configuration()
        configuration.displayMode = .iconOnly
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = UIColor(paper)
        configuration.baseForegroundColor = UIColor(tint)
        let control = UIPasteControl(configuration: configuration)
        control.target = host
        control.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(control)
        NSLayoutConstraint.activate([
            control.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            control.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            control.widthAnchor.constraint(equalTo: host.widthAnchor),
            control.heightAnchor.constraint(equalTo: host.heightAnchor),
        ])
        host.control = control
        return host
    }

    func updateUIView(_ host: Host, context: Context) {
        host.onPaste = onPaste
        host.control?.isEnabled = isEnabled
    }

    final class Host: UIView {
        var onPaste: ((String) -> Void)?
        weak var control: UIPasteControl?

        override func paste(itemProviders: [NSItemProvider]) {
            guard let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
            _ = provider.loadObject(ofClass: NSString.self) { [weak self] value, _ in
                guard let text = value as? String else { return }
                DispatchQueue.main.async { self?.onPaste?(text) }
            }
        }
    }
}
