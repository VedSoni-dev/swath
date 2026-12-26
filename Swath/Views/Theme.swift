import SwiftUI

/// System type, system materials, one brand color. The mown stripe is Swath's only ornament.
enum Theme {
    /// Fill under white text, in both appearances.
    static let meadow = Color(red: 0.13, green: 0.47, blue: 0.29)
    static let sprout = Color(red: 0.62, green: 0.78, blue: 0.42)
    static let removing = Color.red
}

/// Diagonal mown strips. Used behind the top of each tab, in the storage bar's free space, and on empty states.
struct Stripes: Shape {
    var width: CGFloat = 14
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            path.addLine(to: CGPoint(x: x + rect.height + width, y: rect.minY))
            path.addLine(to: CGPoint(x: x + width, y: rect.maxY))
            path.closeSubpath()
            x += width * 2
        }
        return path
    }
}

struct MeadowBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
            ZStack {
                LinearGradient(colors: [Theme.sprout.opacity(scheme == .dark ? 0.20 : 0.45), .clear], startPoint: .top, endPoint: .bottom)
                Stripes(width: 26).fill(Theme.meadow.opacity(scheme == .dark ? 0.10 : 0.05))
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
            .frame(height: 300)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    func meadow() -> some View { scrollContentBackground(.hidden).background { MeadowBackground() } }
}

/// The main action on a screen.
struct MainButtonStyle: ButtonStyle {
    var tint = Theme.meadow
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15).padding(.horizontal, 20)
            .background(tint.gradient, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? 0.05 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 1), value: configuration.isPressed)
    }
}
extension ButtonStyle where Self == MainButtonStyle {
    static var main: MainButtonStyle { MainButtonStyle() }
    static func main(_ tint: Color) -> MainButtonStyle { MainButtonStyle(tint: tint) }
}

/// Icon tile at the start of a row, like the ones in the system Settings app.
struct Tile: View {
    let symbol: String
    var color: Color = Theme.meadow
    @ScaledMetric(relativeTo: .body) private var size = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}
