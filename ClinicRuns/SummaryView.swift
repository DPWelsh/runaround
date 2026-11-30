import SwiftUI

struct SummaryView: View {
    @Environment(AppStore.self) private var store
    @Environment(Strava.self) private var strava
    @Environment(\.dismiss) private var dismiss
    let session: RunSession
    let plan: RunPlan
    @State private var posting = false
    @State private var message = ""
    @State private var activityID: Int?

    private var visits: [Visit] { store.visits(during: session, plan: plan) }
    private var owners: Int { visits.filter { $0.outcome == .metOwner }.count }
    private var title: String { "Clinic run: \(plan.title)" }
    private var caption: String {
        var lines = ["Ran door to door to \(visits.count) clinic\(visits.count == 1 ? "" : "s") for Routiq."]
        if owners > 0 { lines.append("Met \(owners) owner\(owners == 1 ? "" : "s").") }
        return lines.joined(separator: " ")
    }
    private var log: String {
        let rows = visits.map { visit -> String in
            let name = plan.stops.first { $0.id == visit.stopID }?.name ?? visit.stopID
            return "\(name): \(visit.outcome.label)" + (visit.note.isEmpty ? "" : " (\(visit.note))")
        }
        return ([title, "\(formatKm(session.metres)) in \(formatClock(session.seconds))", ""] + rows).joined(separator: "\n")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("RUN DONE").font(Brand.label()).tracking(2).foregroundStyle(Brand.ink)
                Text(plan.title).font(Brand.black(44))
                HStack(spacing: 22) {
                    Stat(label: "DISTANCE", value: formatKm(session.metres))
                    Stat(label: "TIME", value: formatClock(session.seconds))
                    Stat(label: "DOORS", value: "\(visits.count)")
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).glass()

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Outcome.allCases) { outcome in
                        let count = visits.filter { $0.outcome == outcome }.count
                        if count > 0 {
                            HStack { Label(outcome.label, systemImage: outcome.symbol); Spacer(); Text("\(count)").monospacedDigit().fontWeight(.bold) }
                        }
                    }
                    if visits.isEmpty { Text("No doors ticked on this run.").foregroundStyle(Brand.muted) }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).glass()

                if let activityID, let url = URL(string: "https://www.strava.com/activities/\(activityID)") {
                    Link(destination: url) {
                        Label("Open on Strava", systemImage: "arrow.up.right").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                            .foregroundStyle(.white).background(Brand.strava, in: Rectangle())
                    }
                } else {
                    Button { Task { await addToWatch() } } label: {
                        HStack { if posting { ProgressView().tint(.white) }; Text(posting ? "Working" : "Add to my watch run on Strava").font(.headline) }
                            .frame(maxWidth: .infinity).padding(.vertical, 14).foregroundStyle(.white).background(Brand.strava, in: Rectangle())
                    }
                    .disabled(posting)
                    Text("Sync your watch first. This writes the clinics onto the run your watch recorded.")
                        .font(.footnote).foregroundStyle(Brand.muted)
                    Button { Task { await post() } } label: {
                        Text("No watch? Post the phone's recording instead").font(.footnote.weight(.semibold)).underline()
                    }
                    .disabled(posting || session.points.count < 2)
                }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(Brand.muted) }

                ShareLink(item: log) {
                    Label("Share the door log", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13).glass(30)
                }
                .buttonStyle(.plain)
                Button("Done") { dismiss() }.frame(maxWidth: .infinity).padding(.top, 4)
            }
            .padding(22)
        }
        .background(BrandBackground())
        .preferredColorScheme(.light)
        .onAppear {
            activityID = store.sessions.first { $0.id == session.id }?.stravaActivityID
        }
    }

    private func addToWatch() async {
        guard strava.connected else { message = "Connect Strava in Settings (the gear on the first screen), then come back here."; return }
        posting = true
        defer { posting = false }
        do {
            let id = try await strava.addToWatchRun(session, name: title, description: caption)
            activityID = id
            if let index = store.sessions.firstIndex(where: { $0.id == session.id }) { store.sessions[index].stravaActivityID = id }
            message = "Added to your watch run on Strava."
        } catch {
            message = error.localizedDescription
        }
    }

    private func post() async {
        guard strava.connected else { message = "Connect Strava in Settings (the gear on the first screen), then post from here."; return }
        posting = true
        defer { posting = false }
        do {
            if let id = try await strava.post(session, name: title, description: caption) {
                activityID = id
                if let index = store.sessions.firstIndex(where: { $0.id == session.id }) { store.sessions[index].stravaActivityID = id }
                message = "Posted to Strava."
            } else {
                message = "Sent to Strava. It is still processing, so check the Strava app in a minute."
            }
        } catch {
            message = error.localizedDescription
        }
    }
}
