import AVFoundation
import UIKit

/// Front camera, portrait, un-mirrored frames (what the server's alignment expects). Frames go to `onFrame` on a
/// background queue. There is no preview: the user never sees their own face.
/// With the voip background mode (project.yml) iOS 18+ lets the camera keep running behind a Picture in Picture window.
final class CameraService: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    var onFrame: ((CVPixelBuffer, TimeInterval) -> Void)?
    private let queue = DispatchQueue(label: "silent.camera")
    private var configured = false
    private var device: AVCaptureDevice?

    override init() {
        super.init()
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { n in
            let r = (n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int) ?? -1
            Log.add("camera interrupted, reason \(r)")  // 1 = in background, 3 = in use elsewhere, 4 = multitasking not allowed
        }
        nc.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { _ in
            Log.add("camera interruption ended")
        }
        nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { n in
            Log.add("camera error: \((n.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "?")")
        }
    }

    func start(completion: @escaping (String?) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run(completion)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.run(completion) : completion("Camera access was denied. Allow it in Settings > Silent.") }
            }
        default: completion("Camera access is off. Allow it in Settings > Silent.")
        }
    }

    private func run(_ completion: @escaping (String?) -> Void) {
        queue.async {
            if !self.configured {
                guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                      let input = try? AVCaptureDeviceInput(device: cam) else {
                    DispatchQueue.main.async { completion("No front camera found.") }
                    return
                }
                self.device = cam
                self.session.beginConfiguration()
                self.session.sessionPreset = .vga640x480
                if self.session.canAddInput(input) { self.session.addInput(input) }
                let out = AVCaptureVideoDataOutput()
                out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                out.alwaysDiscardsLateVideoFrames = true
                out.setSampleBufferDelegate(self, queue: self.queue)
                if self.session.canAddOutput(out) { self.session.addOutput(out) }
                if let c = out.connection(with: .video) {
                    if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
                    if c.isVideoMirroringSupported {
                        c.automaticallyAdjustsVideoMirroring = false
                        c.isVideoMirrored = false
                    }
                }
                let multitasking = self.session.isMultitaskingCameraAccessSupported
                if multitasking { self.session.isMultitaskingCameraAccessEnabled = true }
                self.session.commitConfiguration()
                Log.add("camera over other apps: \(multitasking ? "allowed" : "NOT allowed")")
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { completion(nil) }
        }
    }

    /// Dim room: let the sensor gather more light. Exposure bias up (as far as 2 EV), 24 fps instead of 30 (the server reads 25 fps; 20 would repeat every fifth frame) so exposures can run to 1/24 s (the app
    /// repeats frames to keep its 25 fps timeline), and iOS's low light boost where the camera has one. Off again restores
    /// the defaults. Works with Silent behind another app, unlike the white screen.
    func setLowLight(_ on: Bool) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            defer { d.unlockForConfiguration() }
            d.setExposureTargetBias(on ? min(2, d.maxExposureTargetBias) : 0)
            if d.isLowLightBoostSupported { d.automaticallyEnablesLowLightBoostWhenAvailable = on }
            // A longer frame time lets auto exposure use longer exposures. Only inside what the format supports.
            let fps = on ? 24.0 : 30.0
            if d.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= fps && fps <= $0.maxFrameRate }) {
                d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
                d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
            }
            Log.add("camera low light mode: \(on ? "on" : "off")")
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let px = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame?(px, CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer)))
    }
}
