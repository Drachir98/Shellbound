import SwiftUI
import UIKit

/// Hosts the active tab's persistent `HardwareKeyboardTerminalView` without recreating it on tab switches.
final class TerminalHostContainerView: UIView {
    private weak var currentTerminalView: HardwareKeyboardTerminalView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func mount(_ terminalView: HardwareKeyboardTerminalView, shouldFocus: Bool) {
        if currentTerminalView !== terminalView {
            currentTerminalView?.removeFromSuperview()
            terminalView.removeFromSuperview()
            terminalView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(terminalView)

            NSLayoutConstraint.activate([
                terminalView.topAnchor.constraint(equalTo: topAnchor),
                terminalView.bottomAnchor.constraint(equalTo: bottomAnchor),
                terminalView.leadingAnchor.constraint(equalTo: leadingAnchor),
                terminalView.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
            currentTerminalView = terminalView
            setNeedsLayout()
            layoutIfNeeded()
        }

        if shouldFocus, !terminalView.isFirstResponder {
            DispatchQueue.main.async {
                if terminalView.window != nil, !terminalView.isFirstResponder {
                    _ = terminalView.becomeFirstResponder()
                }
            }
        }
    }
}

struct SwiftTermContainerView: UIViewRepresentable {
    @ObservedObject var session: TerminalTabSession
    let settings: TerminalSettings
    let shouldFocus: Bool

    func makeUIView(context: Context) -> TerminalHostContainerView {
        let container = TerminalHostContainerView()
        session.applySettings(settings)
        container.mount(session.terminalView, shouldFocus: shouldFocus)
        return container
    }

    func updateUIView(_ uiView: TerminalHostContainerView, context: Context) {
        session.applySettings(settings)
        uiView.mount(session.terminalView, shouldFocus: shouldFocus)
    }
}
