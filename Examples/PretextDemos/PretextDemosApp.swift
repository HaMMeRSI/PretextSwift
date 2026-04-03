import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct PretextDemosApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(PretextDemosAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            TabView {
                NewspaperDemo()
                    .tabItem { Label("Newspaper", systemImage: "newspaper") }
                RichNoteDemo()
                    .tabItem { Label("Rich Note", systemImage: "doc.richtext") }
                AccordionDemo()
                    .tabItem { Label("Accordion", systemImage: "rectangle.expand.vertical") }
                ChatDemo()
                    .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
                MatrixDemo()
                    .tabItem { Label("Code Rain", systemImage: "chevron.left.forwardslash.chevron.right") }
                TextExplosionDemo()
                    .tabItem { Label("Explosion", systemImage: "sparkles") }
                FirecrackerDemo()
                    .tabItem { Label("Firecrackers", systemImage: "flame") }
            }
            #if os(macOS)
            .frame(minWidth: 540, minHeight: 480)
            #endif
        }
    }
}

#if os(macOS)
final class PretextDemosAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
#endif

// MARK: - Shared Color Palette (warm paper tones from the original demos)

extension Color {
    static let pageBg = Color(red: 0.96, green: 0.95, blue: 0.92)
    static let panelBg = Color(red: 1.0, green: 0.99, blue: 0.97)
    static let ink = Color(red: 0.13, green: 0.11, blue: 0.09)
    static let muted = Color(red: 0.43, green: 0.39, blue: 0.36)
    static let rule = Color(red: 0.85, green: 0.81, blue: 0.76)
    static let demoAccent = Color(red: 0.58, green: 0.37, blue: 0.23)

    static let chipMention = Color(red: 0.08, green: 0.35, blue: 0.53)
    static let chipStatus = Color(red: 0.57, green: 0.38, blue: 0.03)
    static let chipPriority = Color(red: 0.56, green: 0.14, blue: 0.14)
    static let chipTime = Color(red: 0.21, green: 0.37, blue: 0.22)
    static let chipCount = Color(red: 0.28, green: 0.24, blue: 0.51)
}

// MARK: - Shared Components

func statChip(label: String, value: String) -> some View {
    HStack(spacing: 6) {
        Text(label.uppercased())
            .font(.system(size: 11, design: .monospaced).weight(.semibold))
            .foregroundColor(.muted)
        Text(value)
            .font(.system(size: 13, design: .monospaced).weight(.semibold))
            .foregroundColor(.ink)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(
        Capsule()
            .fill(Color.panelBg)
            .overlay(Capsule().stroke(Color.rule, lineWidth: 1))
    )
}
