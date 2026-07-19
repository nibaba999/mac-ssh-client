import AppKit
@preconcurrency import SwiftTerm
import SwiftUI

struct SwiftTermSSHView: NSViewRepresentable {
    let request: TerminalLaunchRequest
    let clearGeneration: Int
    let commandRequest: TerminalCommandRequest?
    let onProcessLaunched: (UUID) -> Void
    let onProcessTerminated: (UUID, Int32?) -> Void
    let onDirectoryChanged: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            requestID: request.id,
            clearGeneration: clearGeneration,
            onProcessLaunched: onProcessLaunched,
            onProcessTerminated: onProcessTerminated,
            onDirectoryChanged: onDirectoryChanged
        )
    }

    func makeNSView(context: Context) -> DirectoryTrackingTerminalView {
        let terminal = DirectoryTrackingTerminalView(frame: .zero)
        terminal.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        terminal.nativeForegroundColor = .textColor
        terminal.nativeBackgroundColor = .textBackgroundColor
        terminal.changeScrollback(300)
        terminal.terminal.options.kittyImageCacheLimitBytes = 16 * 1_024 * 1_024
        terminal.terminal.options.enableSixelReported = false
        terminal.processDelegate = context.coordinator
        terminal.onHostOutput = context.coordinator.receiveHostOutput
        context.coordinator.terminal = terminal
        context.coordinator.start(request)
        return terminal
    }

    func updateNSView(_ terminal: DirectoryTrackingTerminalView, context: Context) {
        context.coordinator.onProcessLaunched = onProcessLaunched
        context.coordinator.onProcessTerminated = onProcessTerminated
        context.coordinator.onDirectoryChanged = onDirectoryChanged
        context.coordinator.clearIfNeeded(clearGeneration)
        context.coordinator.sendIfNeeded(commandRequest)
    }

    static func dismantleNSView(_ terminal: DirectoryTrackingTerminalView, coordinator: Coordinator) {
        terminal.processDelegate = nil
        terminal.terminate()
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency LocalProcessTerminalViewDelegate {
        weak var terminal: LocalProcessTerminalView?
        let requestID: UUID
        private var handledClearGeneration: Int
        private var handledCommandID: UUID?
        private var outputTail = ""
        var onProcessLaunched: (UUID) -> Void
        var onProcessTerminated: (UUID, Int32?) -> Void
        var onDirectoryChanged: (String) -> Void

        init(
            requestID: UUID,
            clearGeneration: Int,
            onProcessLaunched: @escaping (UUID) -> Void,
            onProcessTerminated: @escaping (UUID, Int32?) -> Void,
            onDirectoryChanged: @escaping (String) -> Void
        ) {
            self.requestID = requestID
            self.handledClearGeneration = clearGeneration
            self.onProcessLaunched = onProcessLaunched
            self.onProcessTerminated = onProcessTerminated
            self.onDirectoryChanged = onDirectoryChanged
        }

        func start(_ request: TerminalLaunchRequest) {
            guard let terminal else { return }
            guard let environment = SSHLaunchSupport.terminalEnvironment(password: request.password) else {
                DispatchQueue.main.async { [onProcessTerminated, requestID] in
                    onProcessTerminated(requestID, nil)
                }
                return
            }

            terminal.startProcess(
                executable: "/usr/bin/ssh",
                args: SSHLaunchSupport.arguments(
                    for: request.server,
                    interactive: true,
                    controlPath: request.controlPath
                ),
                environment: environment,
                execName: "ssh"
            )

            DispatchQueue.main.async { [weak terminal, onProcessLaunched, requestID] in
                terminal?.window?.makeFirstResponder(terminal)
                onProcessLaunched(requestID)
            }
        }

        func clearIfNeeded(_ generation: Int) {
            guard generation != handledClearGeneration else { return }
            terminal?.terminal.resetToInitialState()
            handledClearGeneration = generation
        }

        func sendIfNeeded(_ request: TerminalCommandRequest?) {
            guard let request, request.id != handledCommandID, let terminal else { return }
            let data = Array((request.command + "\r").utf8)
            terminal.send(source: terminal, data: data[...])
            handledCommandID = request.id
        }

        func receiveHostOutput(_ output: String) {
            outputTail += output
            if outputTail.count > 8_192 {
                outputTail = String(outputTail.suffix(8_192))
            }
            guard let directory = TerminalDirectoryParser.promptDirectory(in: outputTail) else { return }
            onDirectoryChanged(directory)
        }

        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
            guard let directory, let path = TerminalDirectoryParser.directoryFromOSC7(directory) else { return }
            onDirectoryChanged(path)
        }

        func processTerminated(source: TerminalView, exitCode: Int32?) {
            DispatchQueue.main.async { [onProcessTerminated, requestID] in
                onProcessTerminated(requestID, exitCode)
            }
        }
    }
}

final class DirectoryTrackingTerminalView: LocalProcessTerminalView {
    var onHostOutput: ((String) -> Void)?
    private var shouldCopySelectionOnMouseUp = false

    override func dataReceived(slice: ArraySlice<UInt8>) {
        super.dataReceived(slice: slice)
        onHostOutput?(String(decoding: slice, as: UTF8.self))
    }

    override func mouseDown(with event: NSEvent) {
        shouldCopySelectionOnMouseUp = event.clickCount >= 2 || event.modifierFlags.contains(.shift)
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        shouldCopySelectionOnMouseUp = true
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        defer { shouldCopySelectionOnMouseUp = false }
        guard shouldCopySelectionOnMouseUp, selectedRange().length > 0 else { return }
        copy(self)
    }
}
