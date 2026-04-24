import SwiftUI

// MARK: - Home Dashboard

struct HomeView: View {
    @State private var navigateToScan = false
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "0a1628"), Color(hex: "0d1f3c"), Color(hex: "0a1628")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: "eye.fill")
                                .font(.title2)
                                .foregroundStyle(.cyan)
                            Text("Vision AI")
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Text("Clinical Eye Screening")
                            .font(.subheadline)
                            .foregroundStyle(.gray)
                    }
                    
                    // Score card
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("YOUR VISIONSCORE")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.cyan.opacity(0.7))
                                .tracking(2)
                            Text("92 / 100")
                                .font(.system(size: 40, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                            Text("Last tested: Not yet taken")
                                .font(.caption)
                                .foregroundStyle(.gray)
                        }
                        Spacer()
                        ZStack {
                            Circle()
                                .stroke(.cyan.opacity(0.2), lineWidth: 8)
                                .frame(width: 80, height: 80)
                            Circle()
                                .trim(from: 0, to: 0.92)
                                .stroke(.cyan, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                .frame(width: 80, height: 80)
                                .rotationEffect(.degrees(-90))
                            Text("92%")
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundStyle(.cyan)
                        }
                    }
                    .padding(20)
                    .background(GlassCard())
                    
                    // Test Cards
                    Text("SCREENING SUITE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.gray)
                        .tracking(3)
                    
                    ForEach(Array(allTests.enumerated()), id: \.1.id) { idx, test in
                        TestCard(test: test, testNumber: idx + 1)
                    }
                    
                    // Start All Tests button
                    NavigationLink(value: AppRoute.scan) {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Begin Full Screening")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            LinearGradient(colors: [.cyan, Color(hex: "3b82f6")], startPoint: .leading, endPoint: .trailing)
                        )
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .cyan.opacity(0.4), radius: 20, y: 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .navigationBarHidden(true)
    }
}

struct TestCard: View {
    let test: EyeTest
    let testNumber: Int
    
    var accentColor: Color {
        switch test.accentColor {
        case "cyan": return .cyan
        case "purple": return .purple
        case "emerald": return Color(hex: "10b981")
        case "orange": return .orange
        default: return .cyan
        }
    }
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(accentColor.opacity(0.15))
                    .frame(width: 52, height: 52)
                Image(systemName: test.icon)
                    .font(.title2)
                    .foregroundStyle(accentColor)
            }
            
            VStack(alignment: .leading, spacing: 3) {
                Text(test.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Text(test.subtitle)
                    .font(.caption)
                    .foregroundStyle(.gray)
                HStack(spacing: 4) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 6, height: 6)
                    Text("Target: \(Int(test.targetDistanceCm))cm")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(accentColor.opacity(0.8))
                }
                .padding(.top, 2)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.gray)
        }
        .padding(16)
        .background(GlassCard())
    }
}
