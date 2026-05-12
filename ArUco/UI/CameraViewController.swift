//
//  CameraViewController.swift
//  ArUco
//
//  Created by Herman Kononets on 5/11/26.
//

import UIKit
import AVFoundation
 
/// Manages the AVCaptureSession, preview layer, and orchestrates
/// frame delivery -> OpenCV ArUco detection -> overlay rendering.
final class CameraViewController: UIViewController {
 
    // MARK: - Configuration
 
    /// Physical side length of your printed/displayed marker in centimetres.
    /// Measure the actual printout for accurate distance readings.
    let markerSizeCm: Float = 14.0
 
    // MARK: - Private
 
    private let session         = AVCaptureSession()
    private let videoOutput     = AVCaptureVideoDataOutput()
    private let sessionQueue    = DispatchQueue(label: "aruco.session",    qos: .userInteractive)
    private let processingQueue = DispatchQueue(label: "aruco.processing", qos: .userInteractive)
 
    private var previewLayer: AVCaptureVideoPreviewLayer!
    private var overlayView:  MarkerOverlayView!
 
    /// Camera intrinsics from the first sample buffer that carries them.
    private var intrinsics: matrix_float3x3?
 
    private let frameW: CGFloat = 1280   // landscape width
    private let frameH: CGFloat = 720    // landscape height
 
    // MARK: - Lifecycle
 
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupPreview()
        setupOverlay()
        checkPermissionAndStart()
    }
 
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer.frame = view.bounds
        overlayView.frame  = view.bounds
    }
 
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }
 
    // MARK: - Setup
 
    private func setupPreview() {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = view.bounds
        view.layer.addSublayer(previewLayer)
    }
 
    private func setupOverlay() {
        overlayView = MarkerOverlayView()
        overlayView.backgroundColor = .clear
        overlayView.isUserInteractionEnabled = false
        view.addSubview(overlayView)
    }
 
    // MARK: - Permission & Session
 
    private func checkPermissionAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureSession() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { self.sessionQueue.async { self.configureSession() } }
            }
        default:
            showPermissionAlert()
        }
    }
 
    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
 
        //  Input
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input  = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else { session.commitConfiguration(); return }
        session.addInput(input)
 
        if device.isFocusModeSupported(.continuousAutoFocus) {
            try? device.lockForConfiguration()
            device.focusMode = .continuousAutoFocus
            device.unlockForConfiguration()
        }
 
        // Output
        videoOutput.setSampleBufferDelegate(self, queue: processingQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        guard session.canAddOutput(videoOutput) else {
            session.commitConfiguration(); return
        }
        session.addOutput(videoOutput)
 
        if let connection = videoOutput.connection(with: .video) {
            if connection.isCameraIntrinsicMatrixDeliverySupported {
                connection.isCameraIntrinsicMatrixDeliveryEnabled = true
            }
        }
 
        session.commitConfiguration()
        session.startRunning()
    }
 
    // MARK: - Coordinate conversion
 
    private func convertPoint(_ pt: CGPoint, in viewSize: CGSize) -> CGPoint {
        // Step 1 — rotate 90° CCW (back camera, portrait)
        //   rotated.x = frameH - landscape.y   (0…720  →  0…720, but mirrored)
        //   rotated.y = landscape.x             (0…1280 →  0…1280)
        let rx = frameH - pt.y   // now in [0, frameH] = [0, 720]
        let ry = pt.x            // now in [0, frameW] = [0, 1280]
 
        // Step 2 — resizeAspectFill scale
        //   rotated portrait size: 720 wide × 1280 tall
        let scaleX = viewSize.width  / frameH    // frameH=720 is now the portrait width
        let scaleY = viewSize.height / frameW     // frameW=1280 is now the portrait height
        let scale  = max(scaleX, scaleY)
 
        // Step 3 — scaled size and crop offsets (centred)
        let scaledW = frameH * scale              // might be wider than viewSize.width
        let scaledH = frameW * scale              // might be taller than viewSize.height
        let cropX   = (scaledW - viewSize.width)  / 2
        let cropY   = (scaledH - viewSize.height) / 2
 
        // Step 4 — final screen point
        let sx = rx * scale - cropX
        let sy = ry * scale - cropY
        return CGPoint(x: sx, y: sy)
    }
 
    // MARK: - Alert
 
    private func showPermissionAlert() {
        DispatchQueue.main.async {
            let ac = UIAlertController(
                title: "Camera Access Required",
                message: "Enable camera in Settings → ArUcoDetector → Camera.",
                preferredStyle: .alert
            )
            ac.addAction(UIAlertAction(title: "Settings", style: .default) { _ in
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
            })
            ac.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            self.present(ac, animated: true)
        }
    }
}
 
// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
 
extension CameraViewController: AVCaptureVideoDataOutputSampleBufferDelegate {
 
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        
        if intrinsics == nil {
            intrinsics = sampleBuffer.cameraIntrinsicMatrix
        }
 
        // Build OpenCV camera matrix
        let (fx, fy, cx, cy): (Float, Float, Float, Float)
 
        if let m = intrinsics {
            // CMSampleBuffer delivers a column-major matrix_float3x3:
            //   col 0 = (fx, 0, 0)   col 1 = (0, fy, 0)   col 2 = (cx, cy, 1)
            fx = m.columns.0.x
            fy = m.columns.1.y
            cx = m.columns.2.x
            cy = m.columns.2.y
        } else {
            // Fallback: 65° horizontal FOV typical for back wide lens
            let fovRad = Float(65.0 * .pi / 180.0)
            fx = Float(frameW) / (2.0 * tan(fovRad / 2.0))
            fy = fx
            cx = Float(frameW) / 2.0
            cy = Float(frameH) / 2.0
        }
 
        let cameraMatrix: [NSNumber] = [
            NSNumber(value: Double(fx)), 0, NSNumber(value: Double(cx)),
            0, NSNumber(value: Double(fy)), NSNumber(value: Double(cy)),
            0, 0, 1
        ]
        let distCoeffs: [NSNumber] = [0, 0, 0, 0, 0]
 
        // Detect (Obj-C++ → OpenCV)
        let results = ArUcoBridge.detectMarkers(
            in: sampleBuffer,
            cameraMatrix: cameraMatrix,
            distCoeffs: distCoeffs,
            markerSizeCm: markerSizeCm
        )

        let viewSize = previewLayer.bounds.size
 
        let detected: [DetectedMarker] = results.map { r in
            DetectedMarker(
                id: r.markerId,
                corners: [
                    convertPoint(r.topLeft,     in: viewSize),
                    convertPoint(r.topRight,    in: viewSize),
                    convertPoint(r.bottomRight, in: viewSize),
                    convertPoint(r.bottomLeft,  in: viewSize)
                ],
                distanceCm: r.distanceCm
            )
        }
 
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.overlayView.update(markers: detected, viewSize: viewSize)
        }
    }
}
 
// MARK: - CMSampleBuffer camera intrinsics helper
 
private extension CMSampleBuffer {
    var cameraIntrinsicMatrix: matrix_float3x3? {
        guard
            let attachments = CMCopyDictionaryOfAttachments(
                allocator: nil,
                target: self,
                attachmentMode: kCMAttachmentMode_ShouldPropagate
            ) as? [String: Any],
            let data = attachments[
                kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix as String
            ] as? Data,
            data.count == MemoryLayout<matrix_float3x3>.size
        else { return nil }
 
        return data.withUnsafeBytes { $0.load(as: matrix_float3x3.self) }
    }
}
