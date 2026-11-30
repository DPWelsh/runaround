import SwiftUI

struct SettingsView: View {
    @Environment(Strava.self) private var strava
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var clientID = ""
    @State private var secret = ""
    @State private var message = ""
    @State private var busy = false
    @State private var resend: RunSession?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(strava.connected ? "Strava connected\(strava.athlete.isEmpty ? "" : " as \(strava.athlete)")" : "Strava not connected",
                              systemImage: strava.connected ? "checkmark.seal.fill" : "link")
                            .font(.headline).foregroundStyle(strava.connected ? Brand.ink : .white)
                        if strava.connected {
                            Button("Disconnect", role: .destructive) { strava.disconnect() }.font(.subheadline)
                        } else {
                            Text("1. On strava.com open Settings, then My API Application, and create an app.\n2. Set Authorization Callback Domain to: localhost\n3. Paste the Client ID and Client Secret below.")
                                .font(.footnote).foregroundStyle(Brand.muted)
                            TextField("Client ID", text: $clientID).keyboardType(.numberPad).padding(12).glass(14)
                            SecureField("Client Secret", text: $secret).padding(12).glass(14)
                            Button { Task { await connect() } } label: {
                                HStack { if busy { ProgressView().tint(.white) }; Text("Connect Strava").font(.headline) }
                                    .frame(maxWidth: .infinity).padding(.vertical, 14).foregroundStyle(.white).background(Brand.strava, in: Rectangle())
                            }
                            .disabled(busy || clientID.isEmpty || secret.isEmpty)
                        }
                        if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(Brand.accent) }
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading).glass()

                    if !store.sessions.isEmpty {
                        Text("PAST RUNS").font(Brand.label()).tracking(1.2).foregroundStyle(Brand.muted)
                        ForEach(store.sessions.reversed()) { session in
                            Button { resend = session } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(session.planTitle).font(.subheadline.weight(.semibold))
                                        Text("\(session.startedAt.formatted(date: .abbreviated, time: .shortened))  ·  \(formatKm(session.metres))  ·  \(formatClock(session.seconds))")
                                            .font(.caption).foregroundStyle(Brand.muted)
                                    }
                                    Spacer()
                                    Image(systemName: session.stravaActivityID == nil ? "chevron.right" : "checkmark.circle.fill")
                                        .foregroundStyle(session.stravaActivityID == nil ? Brand.muted : Brand.strava)
                                }
                                .padding(14).glass(16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Tip: set a privacy zone around your home in Strava so the start of each run is hidden.")
                        .font(.footnote).foregroundStyle(Brand.muted)
                }
                .padding(20)
            }
            .background(BrandBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .sheet(item: $resend) { session in
                if let plan = store.plans.first(where: { $0.id == session.planID }) { SummaryView(session: session, plan: plan) }
            }
        }
        .preferredColorScheme(.light)
        .onAppear { clientID = strava.clientID }
    }

    private func connect() async {
        busy = true
        defer { busy = false }
        strava.clientID = clientID
        strava.clientSecret = secret
        do { try await strava.connect(); message = ""; secret = "" } catch { message = error.localizedDescription }
    }
}
