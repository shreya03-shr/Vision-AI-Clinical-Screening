# Vision AI: Clinical Neuro-Ocular Screening
### *Hackathon 2.0 Submission*

Vision AI is a premium, AI-powered iOS application designed to bring clinical-grade eye screening to anyone with an iPhone or iPad. It leverages advanced computer vision and AR face mesh tracking to provide a comprehensive vision health assessment.

## 🚀 Key Features
- **AR Distance Locking**: Automatically calibrates the 35cm clinical distance for near-vision tests using the front camera's focal length heuristics.
- **AI Gaze Stability (NOGA)**: Real-time analysis of neuro-ocular jitter (30 frames/sec) to detect focus stability.
- **Clinical Test Suite**:
    - **Visual Acuity (Snellen)**: Scaled for mobile displays.
    - **Contrast Sensitivity**: Professional-grade low-contrast detection.
    - **Amsler Grid**: Interactive macular function screening.
- **Dual-Eye Diagnostic**: Separate OD (Right) and OS (Left) selection and scoring.
- **Estimated Power Prediction**: Clinical mapping of acuity scores to approximate Diopters (Prescription).

## 🛠 Tech Stack
- **Languages**: Swift 5.9+
- **Frameworks**: SwiftUI, Vision (Face Landmarks), AVFoundation, Speech Recognition.
- **Compute**: On-device Apple Neural Engine processing for real-time gaze analysis.

## 📦 Setup Instructions

### Prerequisites
- macOS with **Xcode 15.0+**
- **XCodeGen** installed (`brew install xcodegen`)
- A physical iPhone or iPad (iOS 16+) for the best AR experience.

### Installation
1. Clone the repository.
2. Navigate to the `VisionAI-iOS` folder.
3. Generate the Xcode project:
   ```bash
   xcodegen generate
   ```
4. Open `VisionAI.xcodeproj` in Xcode.
5. Select your device and Hit **Cmd + R** to build and run.

## 📜 Clinical Disclaimer
Vision AI is a screening tool. It provides estimates based on digital tests and is not a replacement for a comprehensive medical eye exam performed by a licensed professional.

---
**Developed for Hackathon 2.0**
