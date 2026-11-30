import SwiftUI

struct RunsView: View {
    @Environment(AppStore.self) private var store
    @Environment(Strava.self) private var strava
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ROUTIQ / DOOR TO DOOR").font(Brand.label()).tracking(2).foregroundStyle(Brand.muted)
                        Text("Clinic Runs").font(Brand.black(56))
                        Text("Run to the door. Walk in. Tick it off.")
                            .font(.subheadline).foregroundStyle(Brand.muted)
                    }
                    .padding(.top, 8).padding(.bottom, 6)

                    ForEach(store.plans) { plan in
                        NavigationLink(value: plan) { RunCard(plan: plan) }.buttonStyle(.plain)
                    }

                    if store.plans.isEmpty {
                        Text("No runs found in this build.").foregroundStyle(Brand.muted).padding().glass()
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
            }
            .background(BrandBackground())
            .navigationDestination(for: RunPlan.self) { RunView(plan: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: strava.connected ? "checkmark.seal.fill" : "gearshape.fill")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }
}

struct RunCard: View {
    @Environment(AppStore.self) private var store
    let plan: RunPlan

    var body: some View {
        let done = store.done(in: plan)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("RUN \(plan.number)").font(Brand.label()).tracking(1.5).foregroundStyle(Brand.accent)
                Spacer()
                Text("\(done) of \(plan.stops.count)").font(.caption.monospacedDigit()).foregroundStyle(Brand.muted)
            }
            Text(plan.title).font(Brand.black(30)).multilineTextAlignment(.leading)
            Text(plan.blurb).font(.footnote).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
            ProgressView(value: Double(done), total: Double(max(plan.stops.count, 1))).tint(Brand.ink)
            HStack(spacing: 14) {
                Label("\(plan.stops.count) doors", systemImage: "door.left.hand.open")
                Label("about \(Int(plan.loopKm.rounded())) km", systemImage: "figure.run")
            }
            .font(.footnote.weight(.medium)).foregroundStyle(Brand.muted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }
}
