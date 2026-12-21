import AVFoundation
import SwiftUI

@MainActor
final class Session: ObservableObject {
    enum Mode { case practice, starting, setup, calibrating, typing, paused }

    @Published var devices = [AVCaptureDevice]()
    @Published var selection = ""
    @Published var rotate = false
    @Published var mode = Mode.practice {
        didSet { if mode != .typing { pendingSpace?.cancel() } }
    }
    @Published var message: String?
    @Published var frame: Frame?
    @Published var keyboard: Keyboard = .practice
    @Published var typing = Typing()
    @Published var guides = true
    @Published var sensitivity = 0.5
    @Published var autoSpace = false {
        didSet { pendingSpace?.cancel() }
    }
    @Published var progress = 0.0
    @Published var flash = ""
    @Published var copied = false
    private let camera = Camera()
    private var generation = 0
    private var calibration = Calibration()
    private var detector = TapDetector()
    private var pendingSpace: Task<Void, Never>?
    private var flashID = 0

    var active: Bool { mode != .practice }
    var ready: Bool { mode == .typing || mode == .paused }
    var size: CGSize { frame?.size ?? CGSize(width: 1280, height: 720) }
    var count: Int { frame?.hands.reduce(0) { $0 + $1.tips.count } ?? 0 }

    func refresh() {
        devices = Camera.devices()
        if !devices.contains(where: { $0.uniqueID == selection }) {
            selection = devices.first?.uniqueID ?? ""
        }
    }

    func start() {
        generation += 1
        let token = generation
        mode = .starting
        message = nil
        Task { [self] in
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard generation == token else { return }
            guard allowed else { stop(Camera.Failure.permission); return }
            refresh()
            camera.start(deviceID: selection, rotated: rotate) { [weak self] result in
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    switch result {
                    case .success(let frame): self.receive(frame)
                    case .failure(let error): self.stop(error)
                    }
                }
            }
            try? await Task.sleep(for: .seconds(12))
            if generation == token, mode == .starting { stop(Camera.Failure.unavailable) }
        }
    }

    func stop(_ error: Error? = nil) {
        generation += 1
        camera.stop()
        mode = .practice
        frame = nil
        keyboard = .practice
        guides = true
        message = error?.localizedDescription
        progress = 0
    }

    func calibrate() {
        progress = 0
        calibration = Calibration()
        mode = .calibrating
        guides = true
    }

    func togglePause() {
        detector = TapDetector()
        mode = mode == .typing ? .paused : .typing
    }

    private func receive(_ next: Frame) {
        if frame?.size != next.size || mode == .starting { mode = .setup }
        frame = next
        switch mode {
        case .calibrating:
            if let result = calibration.add(next.hands, size: next.size) {
                keyboard = result
                detector = TapDetector()
                mode = .typing
            }
            progress = calibration.progress
        case .typing:
            detector.threshold = 0.30 - sensitivity * 0.20
            for key in detector.update(next.hands, keyboard: keyboard, now: next.time) {
                if autoSpace, key == "space", typing.text.last == " " { continue }
                press(key)
                if autoSpace, key != "space", key != "⌫" {
                    pendingSpace = Task { [weak self] in
                        do { try await Task.sleep(for: .milliseconds(850)) }
                        catch { return }
                        guard !Task.isCancelled, let self, self.mode == .typing,
                              self.autoSpace, !self.typing.text.isEmpty else { return }
                        self.press("space")
                    }
                }
            }
        default: break
        }
    }

    func press(_ key: String) {
        pendingSpace?.cancel()
        typing.press(key)
        copied = false
        flash = key
        flashID += 1
        let token = flashID
        Task {
            try? await Task.sleep(for: .milliseconds(170))
            if token == flashID { flash = "" }
        }
    }

    func copy() {
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(typing.text, forType: .string)
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}
