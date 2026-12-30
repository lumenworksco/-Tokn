import SwiftUI
import AppKit

struct MenuBarContentView: View {
    let appModel: AppModel

    var body: some View {
        Group {
            if appModel.isSetupComplete && appModel.setupMode == nil {
                UsageView(appModel: appModel)
            } else {
                SetupView(appModel: appModel)
            }
        }
        .colorScheme(.dark)
        .background(WindowConfigurator())
    }
}

// Reaches into the underlying NSPanel to pin its background color and appearance,
// preventing the system white border and transition flash in light mode.
private struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.backgroundColor = Theme.bgNS
            window.appearance = NSAppearance(named: .darkAqua)
            window.isOpaque = true
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
