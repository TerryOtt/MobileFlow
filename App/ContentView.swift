import SwiftUI

struct ContentView: View {
    private let build = BuildInfo(bundle: .main)

    var body: some View {
        VStack(spacing: 16) {
            Text("Hello from MobileFlow")
                .font(.largeTitle)
                .bold()
            Text(build.summary)
                .font(.title3)
                .monospacedDigit()
            Text("Placeholder build. It does not read cards or write to drives.")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

#Preview {
    ContentView()
}
