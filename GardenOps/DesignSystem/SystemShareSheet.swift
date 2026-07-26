import SwiftUI

#if os(iOS)
import UIKit

struct SystemShareSheet: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    let items: [Any]

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: { dismiss() })
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            context.coordinator.finish()
        }

        if let popover = controller.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(
                x: controller.view.bounds.midX,
                y: controller.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }

        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.prefersScrollingExpandsWhenScrolledToEdge = true
        }

        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}

    final class Coordinator {
        private let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func finish() {
            onFinish()
        }
    }
}
#elseif os(macOS)
import AppKit

struct SystemShareSheet: NSViewControllerRepresentable {
    let items: [Any]

    func makeNSViewController(context: Context) -> SharingViewController {
        SharingViewController(items: items)
    }

    func updateNSViewController(_ controller: SharingViewController, context: Context) {
        controller.items = items
    }
}

final class SharingViewController: NSViewController {
    var items: [Any]
    private var didPresent = false

    init(items: [Any]) {
        self.items = items
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard !didPresent else { return }
        didPresent = true
        NSSharingServicePicker(items: items).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
}
#endif
