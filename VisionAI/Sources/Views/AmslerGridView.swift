import SwiftUI

struct AmslerGridView: View {
    @ObservedObject var cameraManager: CameraManager
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Focus on the center red dot")
                .font(.headline)
                .foregroundStyle(.white)
            
            ZStack {
                // The Grid
                Canvas { context, size in
                    let step: CGFloat = 20
                    let cols = Int(size.width / step)
                    let rows = Int(size.height / step)
                    
                    var path = Path()
                    
                    // Vertical lines
                    for i in 0...cols {
                        let x = CGFloat(i) * step
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    
                    // Horizontal lines
                    for i in 0...rows {
                        let y = CGFloat(i) * step
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    
                    context.stroke(path, with: .color(.white.opacity(0.3)), style: StrokeStyle(lineWidth: 1))
                }
                .frame(width: 300, height: 300)
                .border(Color.white.opacity(0.2), width: 1)
                
                // Center Dot
                Circle()
                    .fill(.red)
                    .frame(width: 10, height: 10)
                
                // --- AI GAZE OVERLAY ---
                // Show a small "stability ring" around the dot that shrinks when stable
                Circle()
                    .stroke(cameraManager.gazeStabilityScore > 80 ? Color.green : Color.orange, lineWidth: 2)
                    .frame(width: CGFloat(150 - cameraManager.gazeStabilityScore), height: CGFloat(150 - cameraManager.gazeStabilityScore))
                    .opacity(0.5)
            }
            
            VStack(spacing: 4) {
                HStack {
                    Image(systemName: "cpu")
                    Text("AI GAZE TRACKER")
                }
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.cyan)
                
                Text("Focus Stability: \(Int(cameraManager.gazeStabilityScore))%")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(cameraManager.gazeStabilityScore > 80 ? .green : .white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.4))
            .clipShape(Capsule())
        }
    }
}
