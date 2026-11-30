import CoreLocation
import MapKit
import SwiftUI

struct RunView: View {
    @Environment(AppStore.self) private var store
    @Environment(Recorder.self) private var recorder
    @Environment(\.openURL) private var openURL
    let plan: RunPlan
    @State private var camera: MapCameraPosition = .automatic
    @State private var picked: Stop?
    @State private var finished: RunSession?
    @State private var confirmFinish = false

    /// The next unticked doors, in run order. Google Maps takes about nine stops in one route.
    private var nextDoors: [Stop] { Array(plan.stops.filter { store.visits[$0.id] == nil }.prefix(9)) }
    private var running: Bool { store.active?.planID == plan.id }
    private var otherRunActive: Bool { store.active != nil && !running }

    var body: some View {
        VStack(spacing: 0) {
            map.frame(height: 260)
            ScrollView {
                VStack(spacing: 0) {
                    statusCard.padding(.bottom, 8)
                    ForEach(plan.stops) { stop in
                        Button { picked = stop } label: { StopRow(stop: stop, visit: store.visits[stop.id], distance: distance(to: stop)) }
                            .buttonStyle(.plain)
                    }
                    if !plan.extras.isEmpty {
                        Text("ALSO NEARBY, ON TIMELY").font(Brand.label()).tracking(1.2)
                            .foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                        ForEach(plan.extras) { stop in
                            Button { picked = stop } label: { StopRow(stop: stop, visit: store.visits[stop.id], distance: distance(to: stop)) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
            }
        }
        .background(BrandBackground())
        .navigationTitle(plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .sheet(item: $picked) { StopSheet(stop: $0) }
        .sheet(item: $finished) { SummaryView(session: $0, plan: plan) }
        .confirmationDialog("Finish this run?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish run") { finished = recorder.finish() }
            Button("Keep running", role: .cancel) {}
        }
    }

    private var map: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(plan.stops) { stop in
                Annotation(stop.name, coordinate: stop.coordinate) {
                    Button { picked = stop } label: { Pin(number: stop.n ?? 0, done: store.visits[stop.id] != nil) }
                }
                .annotationTitles(.hidden)
            }
            if let points = store.active?.points, running, points.count > 1 {
                MapPolyline(coordinates: points.map { .init(latitude: $0.lat, longitude: $0.lon) })
                    .stroke(Brand.accent, lineWidth: 4)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapUserLocationButton() }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if running {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    HStack(spacing: 22) {
                        Stat(label: "TIME", value: formatClock(store.active?.seconds ?? 0))
                        Stat(label: "DISTANCE", value: formatKm(store.active?.metres ?? 0))
                        Stat(label: "DOORS", value: "\(store.done(in: plan))/\(plan.stops.count)")
                    }
                }
            }
            if let next = store.nextStop(in: plan) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("NEXT DOOR").font(Brand.label()).tracking(1.2).foregroundStyle(Brand.muted)
                    Text(next.name).font(.headline)
                    Text([distance(to: next).map(formatDistance), next.address].compactMap { $0 }.joined(separator: "  ·  "))
                        .font(.footnote).foregroundStyle(Brand.muted)
                }
            } else {
                Label("Every door on this run is ticked.", systemImage: "checkmark.seal.fill").foregroundStyle(Brand.ink)
            }
            if recorder.denied {
                Text("Location is off for Runaround. Turn it on in Settings to record the run.")
                    .font(.footnote).foregroundStyle(Brand.accent)
            }
            Button {
                if running { confirmFinish = true } else { recorder.start(plan: plan) }
            } label: {
                Label(running ? "FINISH RUN" : "START RUN", systemImage: running ? "stop.fill" : "play.fill")
                    .font(Brand.black(24)).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .foregroundStyle(Brand.paper)
                    .background(running ? Brand.accent : Brand.ink, in: Rectangle())
            }
            .disabled(otherRunActive || recorder.denied)
            .opacity(otherRunActive ? 0.4 : 1)
            if !nextDoors.isEmpty {
                Button { if let url = directionsURL(to: nextDoors) { openURL(url) } } label: {
                    Label(nextDoors.count == 1 ? "Navigate to the next door" : "Navigate the next \(nextDoors.count) doors",
                          systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 13)
                        .foregroundStyle(Brand.ink).overlay(Rectangle().strokeBorder(Brand.ink))
                }
            }
            if otherRunActive {
                Text("Another run is being recorded. Finish it first.").font(.footnote).foregroundStyle(Brand.muted)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).glass()
    }

    private func distance(to stop: Stop) -> Double? { recorder.here.map { $0.distance(from: stop.location) } }
}

func formatDistance(_ metres: Double) -> String {
    metres < 950 ? "\(Int((metres / 10).rounded() * 10)) m away" : String(format: "%.1f km away", metres / 1000)
}

struct Stat: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Brand.label()).tracking(1.2).foregroundStyle(Brand.muted)
            Text(value).font(Brand.black(30))
        }
    }
}

struct Pin: View {
    let number: Int
    let done: Bool
    var body: some View {
        ZStack {
            Circle().fill(done ? Brand.muted : Brand.ink).frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(Brand.paper, lineWidth: 2))
            if done { Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Brand.paper) }
            else { Text("\(number)").font(.caption.weight(.bold)).foregroundStyle(Brand.paper) }
        }
    }
}

struct StopRow: View {
    let stop: Stop
    let visit: Visit?
    let distance: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if visit != nil { Image(systemName: "checkmark").font(.title3.weight(.heavy)).foregroundStyle(Brand.muted) }
                else if let n = stop.n { Text(String(format: "%02d", n)).font(Brand.black(30)).foregroundStyle(Brand.accent) }
                else { Image(systemName: "plus").font(.title3.weight(.bold)).foregroundStyle(Brand.muted) }
            }
            .frame(width: 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Text(stop.name).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                    .foregroundStyle(visit == nil ? Brand.ink : Brand.muted)
                    .strikethrough(visit != nil, color: Brand.muted)
                HStack(spacing: 8) {
                    ForEach(stop.systems, id: \.self) { SystemChip(name: $0) }
                    Text(stop.kind).font(.caption).foregroundStyle(Brand.muted)
                }
                Text(stop.address).font(.caption).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                if let visit {
                    Text("DONE / \(visit.outcome.label.uppercased())").font(Brand.label()).tracking(1.2).foregroundStyle(Brand.ink)
                } else if let distance {
                    Text(formatDistance(distance).uppercased()).font(Brand.label()).tracking(1).foregroundStyle(Brand.accent)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted).padding(.top, 8)
        }
        .padding(.vertical, 14).padding(.horizontal, visit == nil ? 0 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(visit == nil ? Color.clear : Brand.paperDeep)
        .overlay(alignment: .bottom) { Rectangle().fill(Brand.rule).frame(height: 1) }
        .contentShape(Rectangle())
    }
}
