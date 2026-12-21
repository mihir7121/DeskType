import AVFoundation
import CoreImage
import Vision

struct Frame {
    let image: CGImage
    let hands: [Hand]
    let time: TimeInterval
    var size: CGSize { CGSize(width: image.width, height: image.height) }
}

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "org.desktype.camera", qos: .userInitiated)
    private let context = CIContext()
    private let request = VNDetectHumanHandPoseRequest()
    private var handler: ((Result<Frame, Error>) -> Void)?
    private var rotated = false
    private var observer: NSObjectProtocol?

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.continuityCamera, .external, .builtInWideAngleCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    enum Failure: LocalizedError {
        case unavailable, permission, interrupted
        var errorDescription: String? {
            switch self {
            case .permission: return "Allow DeskType in System Settings → Privacy & Security → Camera, then try again."
            case .unavailable: return "Camera unavailable. Connect a camera, refresh the list and try again."
            case .interrupted: return "Camera disconnected or interrupted. Reconnect it and try again."
            }
        }
    }

    func start(deviceID: String, rotated: Bool, handler: @escaping (Result<Frame, Error>) -> Void) {
        queue.async {
            self.detach()
            self.handler = handler
            self.rotated = rotated
            self.request.maximumHandCount = 2
            guard let device = AVCaptureDevice(uniqueID: deviceID) else {
                handler(.failure(Failure.unavailable))
                return
            }
            do {
                let input = try AVCaptureDeviceInput(device: device)
                let output = AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                output.setSampleBufferDelegate(self, queue: self.queue)
                self.session.beginConfiguration()
                if self.session.canSetSessionPreset(.hd1280x720) { self.session.sessionPreset = .hd1280x720 }
                guard self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    throw Failure.unavailable
                }
                self.session.addInput(input)
                guard self.session.canAddOutput(output) else {
                    self.session.commitConfiguration()
                    throw Failure.unavailable
                }
                self.session.addOutput(output)
                if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = false
                }
                self.session.commitConfiguration()
                self.observer = NotificationCenter.default.addObserver(
                    forName: AVCaptureDevice.wasDisconnectedNotification, object: device, queue: .main
                ) { _ in handler(.failure(Failure.interrupted)) }
                self.session.startRunning()
                if !self.session.isRunning { throw Failure.unavailable }
            } catch {
                self.detach()
                handler(.failure(error))
            }
        }
    }

    func stop() { queue.async { self.detach() } }

    private func detach() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        handler = nil
        session.stopRunning()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixel = CMSampleBufferGetImageBuffer(buffer), let handler else { return }
        let orientation: CGImagePropertyOrientation = rotated ? .down : .up
        let image = CIImage(cvPixelBuffer: pixel).oriented(orientation)
        let size = image.extent.size
        let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        do {
            try VNImageRequestHandler(cvPixelBuffer: pixel, orientation: orientation, options: [:]).perform([request])
            let hands = (request.results ?? []).compactMap { hand($0, size: size) }.sorted { $0.palm.x < $1.palm.x }
            guard let preview = context.createCGImage(image, from: image.extent) else { return }
            handler(.success(Frame(image: preview, hands: hands, time: time)))
        } catch { handler(.failure(error)) }
    }

    private func hand(_ pose: VNHumanHandPoseObservation, size: CGSize) -> Hand? {
        typealias Joint = VNHumanHandPoseObservation.JointName
        func point(_ joint: Joint) -> CGPoint? {
            guard let sample = try? pose.recognizedPoint(joint), sample.confidence > 0.45 else { return nil }
            return CGPoint(x: size.width * sample.location.x, y: size.height * (1 - sample.location.y))
        }
        guard let palm = point(.middleMCP) else { return nil }
        let joints: [Joint] = [.littleTip, .ringTip, .middleTip, .indexTip, .thumbTip]
        var tips: [Finger: CGPoint] = [:]
        for finger in Finger.allCases { tips[finger] = point(joints[finger.rawValue]) }
        return Hand(palm: palm, tips: tips)
    }
}
