import SwiftUI

struct WelcomeView: View {
    let start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var cut: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    field.frame(height: 210).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Clear a path through\nyour camera roll").font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                        Text("Free, open source, and it all happens on your iPhone.").foregroundStyle(.secondary)
                    }
                    point("square.on.square", "Finds the extras", "Copies, retakes, blurry shots, big videos and duplicate contacts.")
                    point("hand.tap", "You decide", "Swath suggests. You review, and iPhone asks before anything goes.")
                    point("clock.arrow.circlepath", "Time to change your mind", "Photos wait in Recently Deleted for up to 30 days.")
                }
                .padding(24)
            }
            Button("Get Started", action: start).buttonStyle(.main).padding(24).accessibilityIdentifier("welcome-start")
        }
        .background(Color(.systemBackground))
        .onAppear { withAnimation(calm ? nil : .easeInOut(duration: 1.4).delay(0.3)) { cut = 1 } }
    }

    /// A meadow seen from above, with one strip being mown.
    private var field: some View {
        GeometryReader { geo in
            ZStack {
                Theme.meadow
                Stripes(width: 30).fill(.black.opacity(0.10))
                Path { p in
                    p.move(to: CGPoint(x: -30, y: geo.size.height * 0.95))
                    p.addCurve(to: CGPoint(x: geo.size.width + 30, y: geo.size.height * 0.10),
                               control1: CGPoint(x: geo.size.width * 0.45, y: geo.size.height * 1.0), control2: CGPoint(x: geo.size.width * 0.45, y: 0))
                }
                .trim(from: 0, to: cut)
                .stroke(Theme.sprout, style: StrokeStyle(lineWidth: 58))
            }
        }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Tile(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}
