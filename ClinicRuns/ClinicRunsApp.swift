import SwiftUI

@main
struct ClinicRunsApp: App {
    @State private var store = AppStore()
    @State private var recorder = Recorder()
    @State private var strava = Strava()

    var body: some Scene {
        WindowGroup {
            RunsView()
                .environment(store)
                .environment(recorder)
                .environment(strava)
                .preferredColorScheme(.light)
                .tint(Brand.accent)
                .foregroundStyle(Brand.ink)
                .onAppear { recorder.attach(store) }
        }
    }
}

struct BrandBackground: View {
    var body: some View { Brand.paper.ignoresSafeArea() }
}

/// A flat panel on the paper, with a hairline edge.
struct Glass: ViewModifier {
    var radius: CGFloat = 0
    func body(content: Content) -> some View {
        content.background(Brand.paperDeep).overlay(Rectangle().strokeBorder(Brand.rule))
    }
}

extension View {
    func glass(_ radius: CGFloat = 0) -> some View { modifier(Glass()) }
}

struct SystemChip: View {
    let name: String
    var body: some View {
        Text(name.uppercased())
            .font(Brand.label(12)).tracking(1.2)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .foregroundStyle(name == "Timely" ? Brand.muted : Brand.ink)
            .overlay(Rectangle().strokeBorder(name == "Timely" ? Brand.muted : Brand.ink, style: StrokeStyle(lineWidth: 1, dash: name == "Timely" ? [3, 3] : [])))
    }
}
