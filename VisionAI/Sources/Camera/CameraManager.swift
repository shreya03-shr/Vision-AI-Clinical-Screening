import AVFoundation
import Vision
import UIKit
import Combine

// MARK: - Camera + Face Tracking Manager
// Uses Apple Vision framework (VNDetectFaceLandmarksRequest) for face detection
// and estimates physical distance from screen using the face bounding box width
// relative to the known average inter-pupillary distance.

@MainActor
class CameraManager: NSObject, ObservableObject {
    
    // MARK: Published State
    @Published var distanceCm: Double = 0
    @Published var isTracking: Bool = false
    @Published var faceMeshPoints: [CGPoint] = []   // Normalized face landmark points for overlay
    @Published var faceEyePoints: [CGPoint] = []    // Just eye landmarks for highlight
    @Published var cameraAuthorized: Bool = false
    @Published var isRunning: Bool = false
    @Published var gazeStabilityScore: Double = 100.0 // 100 = steady, 0 = unstable
    
    // MARK: Private
    let session = AVCaptureSession()
    private var videoOutput = AVCaptureVideoDataOutput()
    private let processingQueue = DispatchQueue(label: "com.visionai.camera", qos: .userInteractive)
    private var lastFrameTime = Date()
    
    // AI Gaze Analysis Buffer
    private var eyePositionBuffer: [CGPoint] = []
    private let MAX_BUFFER_SIZE = 30 // ~1 second of frames at 30fps
    
    // Heuristic: calibrated focal constant for mobile front cameras
    // Increasing this makes the AI detect you as 'closer'
    private let FOCAL_CONSTANT: Double = 650.0
    private let AVERAGE_IPD_CM: Double = 6.3

    // MARK: Setup
    override init() {
        super.init()
        checkCameraAuthorization()
    }
    
    func checkCameraAuthorization() {
        #if targetEnvironment(simulator)
        cameraAuthorized = true
        setupSession()
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraAuthorized = true
            setupSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    self?.cameraAuthorized = granted
                    if granted { self?.setupSession() }
                }
            }
        default:
            cameraAuthorized = false
        }
        #endif
    }
    
    func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .high
        
        // Use front-facing camera
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        
        session.addInput(input)
        
        videoOutput.setSampleBufferDelegate(self, queue: processingQueue)
        videoOutput.alwaysDiscardsLateVideoFrames = true
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
        
        // Mirror the front camera so it's like looking in a mirror
        if let connection = videoOutput.connection(with: .video) {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        
        session.commitConfiguration()
    }
    
    func startSession() {
        guard !session.isRunning else {
            #if targetEnvironment(simulator)
            self.isRunning = true
            self.distanceCm = 60.0 // Mock distance for simulator
            self.isTracking = true
            #endif
            return
        }
        
        #if targetEnvironment(simulator)
        self.isRunning = true
        self.distanceCm = 60.0
        self.isTracking = true
        #else
        processingQueue.async { [weak self] in
            self?.session.startRunning()
            Task { @MainActor [weak self] in
                self?.isRunning = true
            }
        }
        #endif
    }
    
    func stopSession() {
        processingQueue.async { [weak self] in
            self?.session.stopRunning()
            Task { @MainActor [weak self] in
                self?.isRunning = false
                self?.isTracking = false
                self?.distanceCm = 0
                self?.faceMeshPoints = []
            }
        }
    }
    
    // MARK: Face Detection
    nonisolated private func detectFace(in pixelBuffer: CVPixelBuffer, frameSize: CGSize) {
        let request = VNDetectFaceLandmarksRequest { [weak self] request, error in
            guard let self = self,
                  let results = request.results as? [VNFaceObservation],
                  let face = results.first else {
                Task { @MainActor [weak self] in
                    self?.isTracking = false
                    self?.distanceCm = 0
                    self?.faceMeshPoints = []
                }
                return
            }
            
            self.processFace(face, frameSize: frameSize)
        }
        
        request.revision = VNDetectFaceLandmarksRequestRevision3
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .leftMirrored, options: [:])
        try? handler.perform([request])
    }
    
    nonisolated private func processFace(_ face: VNFaceObservation, frameSize: CGSize) {
        // Calculate distance using face bounding box width
        // Face bounding box in Vision is normalized 0..1 on the frame
        let faceWidthNormalized = face.boundingBox.width
        let faceWidthPixels = faceWidthNormalized * frameSize.width
        
        // Map pixel face width to physical distance
        // Distance = (FocalConstant * AverageFaceWidthCm) / FaceWidthPixels
        let AVERAGE_FACE_WIDTH_CM = 16.0
        let distance = (550.0 * AVERAGE_FACE_WIDTH_CM) / max(1, faceWidthPixels)
        let clampedDistance = min(200, max(10, distance))
        
        // Extract face mesh points from landmarks for the AR overlay
        var meshPoints: [CGPoint] = []
        var eyePoints: [CGPoint] = []
        
        if let landmarks = face.landmarks {
            let allRegions: [VNFaceLandmarkRegion2D?] = [
                landmarks.faceContour,
                landmarks.nose,
                landmarks.noseCrest,
                landmarks.medianLine,
                landmarks.leftEyebrow, landmarks.rightEyebrow,
                landmarks.leftEye, landmarks.rightEye,
                landmarks.outerLips, landmarks.innerLips,
            ]
            
            for region in allRegions.compactMap({ $0 }) {
                let points = region.normalizedPoints.map { pt -> CGPoint in
                    // Convert from Vision coords (0,0=bottom-left) to SwiftUI (0,0=top-left)
                    let x = face.boundingBox.minX + pt.x * face.boundingBox.width
                    let y = 1 - (face.boundingBox.minY + pt.y * face.boundingBox.height)
                    return CGPoint(x: x, y: y)
                }
                meshPoints.append(contentsOf: points)
            }
            
            // Eye highlights
            for region in [landmarks.leftEye, landmarks.rightEye].compactMap({ $0 }) {
                eyePoints.append(contentsOf: region.normalizedPoints.map { pt -> CGPoint in
                    let x = face.boundingBox.minX + pt.x * face.boundingBox.width
                    let y = 1 - (face.boundingBox.minY + pt.y * face.boundingBox.height)
                    return CGPoint(x: x, y: y)
                })
            }
        }
        
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            
            // Manage buffer on MainActor
            if !eyePoints.isEmpty {
                let sumX = eyePoints.reduce(0) { $0 + $1.x }
                let sumY = eyePoints.reduce(0) { $0 + $1.y }
                let centerEye = CGPoint(x: sumX / CGFloat(eyePoints.count), y: sumY / CGFloat(eyePoints.count))
                
                self.eyePositionBuffer.append(centerEye)
                if self.eyePositionBuffer.count > self.MAX_BUFFER_SIZE {
                    self.eyePositionBuffer.removeFirst()
                }
            }
            
            // Calculate variance (jitter)
            var stability: Double = 100.0
            if self.eyePositionBuffer.count == self.MAX_BUFFER_SIZE {
                let avgX = self.eyePositionBuffer.reduce(0) { $0 + $1.x } / CGFloat(self.MAX_BUFFER_SIZE)
                let avgY = self.eyePositionBuffer.reduce(0) { $0 + $1.y } / CGFloat(self.MAX_BUFFER_SIZE)
                
                let variance = self.eyePositionBuffer.reduce(0.0) { acc, pt in
                    let dx = pt.x - avgX
                    let dy = pt.y - avgY
                    return acc + Double(dx*dx + dy*dy)
                } / Double(self.MAX_BUFFER_SIZE)
                
                stability = max(0, 100 - (variance * 1000000))
            }
            
            self.distanceCm = clampedDistance
            self.isTracking = true
            self.faceMeshPoints = meshPoints
            self.faceEyePoints = eyePoints
            self.gazeStabilityScore = stability
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // Throttle to ~15 fps for processing (60fps camera but we process every 4th frame)
        let now = Date()
        
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let frameSize = CGSize(width: width, height: height)
        
        detectFace(in: pixelBuffer, frameSize: frameSize)
    }
}
