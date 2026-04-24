import SwiftUI
import AVFoundation

// MARK: - Live Camera Preview with AR Mesh Overlay

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    
    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.session = session
        return view
    }
    
    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    
    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
    
    var session: AVCaptureSession? {
        didSet {
            previewLayer.session = session
            previewLayer.videoGravity = .resizeAspectFill
            previewLayer.connection?.automaticallyAdjustsVideoMirroring = false
            previewLayer.connection?.isVideoMirrored = true
        }
    }
}

// MARK: - AR Mesh Overlay Canvas

struct FaceMeshOverlay: View {
    let meshPoints: [CGPoint]    // Normalized 0..1 points
    let eyePoints: [CGPoint]
    
    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let scaleX = size.width
                let scaleY = size.height
                
                // Draw face mesh as dots
                for pt in meshPoints {
                    let screenPt = CGPoint(x: pt.x * scaleX, y: pt.y * scaleY)
                    let rect = CGRect(x: screenPt.x - 1.5, y: screenPt.y - 1.5, width: 3, height: 3)
                    context.fill(Path(ellipseIn: rect), with: .color(.cyan.opacity(0.5)))
                }
                
                // Draw eye highlights with a brighter glow
                for pt in eyePoints {
                    let screenPt = CGPoint(x: pt.x * scaleX, y: pt.y * scaleY)
                    let rect = CGRect(x: screenPt.x - 2.5, y: screenPt.y - 2.5, width: 5, height: 5)
                    context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0, green: 1, blue: 1).opacity(0.9)))
                    // Glow ring
                    let glowRect = CGRect(x: screenPt.x - 4, y: screenPt.y - 4, width: 8, height: 8)
                    context.stroke(Path(ellipseIn: glowRect), with: .color(.cyan.opacity(0.4)), lineWidth: 1)
                }
                
                // Connect eye points to form eye outline
                if eyePoints.count > 2 {
                    var eyePath = Path()
                    let leftEyePts = Array(eyePoints.prefix(eyePoints.count / 2))
                    let rightEyePts = Array(eyePoints.suffix(eyePoints.count / 2))
                    
                    for eyePts in [leftEyePts, rightEyePts] {
                        if let first = eyePts.first {
                            eyePath.move(to: CGPoint(x: first.x * scaleX, y: first.y * scaleY))
                            for pt in eyePts.dropFirst() {
                                eyePath.addLine(to: CGPoint(x: pt.x * scaleX, y: pt.y * scaleY))
                            }
                            eyePath.closeSubpath()
                        }
                    }
                    context.stroke(eyePath, with: .color(.cyan.opacity(0.7)), lineWidth: 1.5)
                }
            }
        }
    }
}

// MARK: - HUD Distance Badge

struct DistanceHUDBadge: View {
    let distanceCm: Double
    let targetCm: Double
    let toleranceCm: Double
    
    var isPerfect: Bool { abs(distanceCm - targetCm) <= toleranceCm && distanceCm > 0 }
    var isTooClose: Bool { distanceCm > 0 && distanceCm < targetCm - toleranceCm }
    
    var statusText: String {
        if distanceCm == 0 { return "Searching for face..." }
        if isPerfect { return "✓ Perfect Range" }
        return isTooClose ? "↑ Move Back" : "↓ Move Closer"
    }
    
    var statusColor: Color {
        if distanceCm == 0 { return .gray }
        return isPerfect ? .green : .orange
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DISTANCE ESTIMATION")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.cyan.opacity(0.7))
                .tracking(2)
            
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(distanceCm > 0 ? "\(Int(distanceCm))cm" : "--cm")
                    .font(.system(size: 42, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                
                Text(statusText)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(statusColor.opacity(0.15))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(statusColor.opacity(0.4), lineWidth: 1))
            }
        }
        .padding(16)
        .background(.black.opacity(0.7))
        .background(.ultraThinMaterial)
    }
}

// MARK: - Full WebCam Tracker View (Camera + Mesh + HUD)

struct WebcamTrackerView: View {
    @ObservedObject var cameraManager: CameraManager
    let targetDistance: Double
    let tolerance: Double
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // 1. Live camera feed
            CameraPreviewView(session: cameraManager.session)
            
            // 2. AR Mesh overlay
            if cameraManager.isTracking {
                FaceMeshOverlay(
                    meshPoints: cameraManager.faceMeshPoints,
                    eyePoints: cameraManager.faceEyePoints
                )
                .allowsHitTesting(false)
            }
            
            // 3. Corner reticles
            CornerReticles()
                .allowsHitTesting(false)
            
            // 4. Distance HUD at bottom
            DistanceHUDBadge(
                distanceCm: cameraManager.distanceCm,
                targetCm: targetDistance,
                toleranceCm: tolerance
            )
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .cyan.opacity(0.1), radius: 20)
        .onAppear { cameraManager.startSession() }
        .onDisappear { cameraManager.stopSession() }
    }
}

struct CornerReticles: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let size: CGFloat = 24
            let padding: CGFloat = 16
            
            ZStack {
                // Top-left
                Path { p in
                    p.move(to: CGPoint(x: padding + size, y: padding))
                    p.addLine(to: CGPoint(x: padding, y: padding))
                    p.addLine(to: CGPoint(x: padding, y: padding + size))
                }.stroke(Color.cyan.opacity(0.6), lineWidth: 2)
                
                // Top-right
                Path { p in
                    p.move(to: CGPoint(x: w - padding - size, y: padding))
                    p.addLine(to: CGPoint(x: w - padding, y: padding))
                    p.addLine(to: CGPoint(x: w - padding, y: padding + size))
                }.stroke(Color.cyan.opacity(0.6), lineWidth: 2)
                
                // Bottom-left
                Path { p in
                    p.move(to: CGPoint(x: padding, y: h - padding - size))
                    p.addLine(to: CGPoint(x: padding, y: h - padding))
                    p.addLine(to: CGPoint(x: padding + size, y: h - padding))
                }.stroke(Color.cyan.opacity(0.6), lineWidth: 2)
                
                // Bottom-right
                Path { p in
                    p.move(to: CGPoint(x: w - padding, y: h - padding - size))
                    p.addLine(to: CGPoint(x: w - padding, y: h - padding))
                    p.addLine(to: CGPoint(x: w - padding - size, y: h - padding))
                }.stroke(Color.cyan.opacity(0.6), lineWidth: 2)
            }
        }
    }
}
