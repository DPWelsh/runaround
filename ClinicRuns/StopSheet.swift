import SwiftUI

struct StopSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let stop: Stop
    @State private var note = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        ForEach(stop.systems, id: \.self) { SystemChip(name: $0) }
                        Text(stop.kind).font(.caption).foregroundStyle(Brand.muted)
                    }
                    Text(stop.name).font(Brand.black(34))
                    Text(stop.address).font(.subheadline).foregroundStyle(Brand.muted)
                    if !stop.person.isEmpty { Label("Ask for \(stop.person)", systemImage: "person.fill").font(.subheadline.weight(.medium)) }
                    if !stop.hook.isEmpty { Text("Their site says: \(stop.hook)").font(.footnote).italic().foregroundStyle(Brand.muted) }
                    if !stop.pastNote.isEmpty { Text(stop.pastNote).font(.footnote).foregroundStyle(Brand.accent) }
                }

                HStack(spacing: 10) {
                    LinkPill(title: "Directions", symbol: "arrow.triangle.turn.up.right.diamond.fill") {
                        let query = stop.routeAddress.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                        if let url = URL(string: "http://maps.apple.com/?daddr=\(query)&dirflg=w") { openURL(url) }
                    }
                    if !stop.phone.isEmpty {
                        LinkPill(title: "Call", symbol: "phone.fill") {
                            if let url = URL(string: "tel:\(stop.phone.filter { $0.isNumber || $0 == "+" })") { openURL(url) }
                        }
                    }
                }

                Text("HOW DID IT GO?").font(Brand.label()).tracking(1.2).foregroundStyle(Brand.muted)
                TextField("Note (optional)", text: $note, axis: .vertical)
                    .lineLimit(2...4).padding(12).glass(14)
                VStack(spacing: 10) {
                    ForEach(Outcome.allCases) { outcome in
                        Button { save(outcome) } label: {
                            HStack {
                                Image(systemName: outcome.symbol).frame(width: 26)
                                Text(outcome.label).fontWeight(.semibold)
                                Spacer()
                                if store.visits[stop.id]?.outcome == outcome { Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.ink) }
                            }
                            .padding(.horizontal, 16).padding(.vertical, 15).glass(16)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if store.visits[stop.id] != nil {
                    Button("Clear this tick", role: .destructive) { store.visits[stop.id] = nil; dismiss() }
                        .font(.footnote).frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .background(BrandBackground())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.light)
        .onAppear { note = store.visits[stop.id]?.note ?? "" }
    }

    private func save(_ outcome: Outcome) {
        store.visits[stop.id] = Visit(stopID: stop.id, outcome: outcome, note: note.trimmingCharacters(in: .whitespacesAndNewlines), at: Date())
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

struct LinkPill: View {
    let title: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 11).glass(30)
        }
        .buttonStyle(.plain)
    }
}
