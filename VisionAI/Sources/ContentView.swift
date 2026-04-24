import SwiftUI

struct ContentView: View {
    @State private var path = NavigationPath()
    
    var body: some View {
        NavigationStack(path: $path) {
            HomeView()
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .scan:
                        ScanView()
                    case .report(let results):
                        ReportView(results: results)
                    }
                }
        }
        .tint(.cyan)
    }
}

enum AppRoute: Hashable {
    case scan
    case report(TestResults)
}
