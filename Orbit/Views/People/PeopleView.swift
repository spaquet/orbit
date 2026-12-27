import SwiftUI

/// People in reach and people met, with the selected profile beside the list when there is room.
struct PeopleView: View {
    /// Which people the list shows.
    enum Filter: CaseIterable {
        case nearMe, proximity, met

        var title: LocalizedStringKey {
            switch self {
            case .nearMe: "Near Me"
            case .proximity: "Proximity"
            case .met: "People Met"
            }
        }
    }

    @Environment(OrbitModel.self) private var model
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router
    @State private var filter = Filter.nearMe
    @State private var query = ""
    @State private var isSearching = false

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(preferredCompactColumn: $router.peopleColumn) {
            CardList(selection: $router.person) {
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowBackground(Color.clear)
                .listRowInsets(.init())
                .listRowSeparator(.hidden)
                content
            }
            .listStyle(.insetGrouped)
            .orbitForm()
            .searchable(text: $query, isPresented: $isSearching, prompt: "Find a person")
            .searchToolbarBehavior(.minimize)
            .navigationTitle("People")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                DefaultToolbarItem(kind: .search, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) {
                    Button("My profiles") { router.tab = .profile }
                        .buttonStyle(ProfileButtonStyle(photo: account.image(account.profile.card.photo)))
                }
            }
            .onAppear { model.radio.boostDiscovery() }
            // A name typed for one profile must not stay visible under another.
            .onChange(of: account.localID) {
                query = ""
                isSearching = false
            }
        } detail: {
            NavigationStack {
                if let id = router.person {
                    ProfileDetailView(id: id).id(id)
                } else {
                    ContentUnavailableView("No selection", systemImage: "person.2", description: Text("Select someone from the list."))
                }
            }
        }
    }

    private var people: [(id: ProfileID, name: String)] {
        let people = switch filter {
        case .nearMe: account.nearMe.map { ($0.id, $0.card.name) }
        case .proximity: account.inProximity.map { ($0.id, $0.card.name) }
        case .met: account.peopleMet.map { ($0.id, $0.card.name) }
        }
        return query.isEmpty ? people : people.filter { $0.1.localizedStandardContains(query) }
    }

    @ViewBuilder
    private var content: some View {
        if filter != .met, model.radio.status != .on, model.radio.status != .starting {
            BluetoothProblem().listRowBackground(Color.clear).listRowSeparator(.hidden)
        } else if filter != .met, !model.isSharing {
            ContentUnavailableView {
                Label("Sharing is off", systemImage: "eye.slash")
            } description: {
                Text("Turn on sharing to see nearby people. They can then see your photo, name and bio.")
            } actions: {
                Button("Turn on sharing") { model.setSharing(true) }.primaryAction()
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        } else {
            let people = people
            if filter != .met, query.isEmpty, !people.isEmpty {
                Radar(people: people) { router.person = $0 }
                    .listRowBackground(Color.clear)
                    .listRowInsets(.init())
                    .listRowSeparator(.hidden)
            }
            if people.isEmpty {
                ContentUnavailableView("No people found", systemImage: "person.2", description: Text(emptyText))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(people, id: \.id) { person in
                        NavigationLink(value: person.id) { PersonRow(id: person.id, name: person.name) }
                            .selectableRow(router.person == person.id)
                    }
                } header: {
                    HStack {
                        SectionHeading(heading)
                        Spacer()
                        Text("^[\(people.count) person](inflect: true)")
                    }
                } footer: {
                    if filter == .proximity { Text("Profiles within one or two Bluetooth links.") }
                }
            }
        }
    }

    private var heading: LocalizedStringKey {
        switch filter {
        case .nearMe: "Direct Bluetooth links"
        case .proximity: "Within two hops"
        case .met: "People met"
        }
    }

    private var emptyText: LocalizedStringKey {
        if !query.isEmpty { return "Try another name." }
        return filter == .met ? "Saved profiles will appear here." : "Shared profiles will appear when people are nearby."
    }
}

private struct ProfileButtonStyle: ButtonStyle {
    let photo: Data?

    func makeBody(configuration: Configuration) -> some View {
        Avatar(photo: photo, size: 34)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .accessibilityLabel("My profiles")
    }
}

/// Explains why nobody can be reached and how to fix it.
struct BluetoothProblem: View {
    @Environment(OrbitModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "antenna.radiowaves.left.and.right.slash")
        } description: {
            Text(detail)
        } actions: {
            if model.radio.status == .notAsked {
                Button("Review Bluetooth") { model.radio.activate() }.primaryAction()
            } else if model.radio.status == .denied {
                Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }.primaryAction()
            }
        }
    }

    private var title: LocalizedStringKey {
        switch model.radio.status {
        case .denied: "Bluetooth access denied"
        case .unsupported: "Bluetooth unavailable"
        case .notAsked: "Bluetooth isn’t set up"
        default: "Bluetooth is off"
        }
    }

    private var detail: LocalizedStringKey {
        switch model.radio.status {
        case .denied: "Allow Bluetooth for Orbit in Settings to discover people and chat."
        case .unsupported: "This device can’t use Bluetooth Low Energy."
        case .notAsked: "Orbit needs Bluetooth to discover people and chat."
        default: "Turn on Bluetooth in Control Center or Settings to discover people and chat."
        }
    }
}

/// An illustration of who is reachable. Rings show no physical distance, and the list below has the same people.
private struct Radar: View {
    let people: [(id: ProfileID, name: String)]
    let open: (ProfileID) -> Void
    @Environment(Account.self) private var account
    @Environment(Router.self) private var router

    private static let spots: [(x: Double, y: Double, size: CGFloat)] = [
        (0.73, 0.22, 61), (0.15, 0.52, 50), (0.59, 0.87, 44), (0.86, 0.68, 44), (0.37, 0.12, 44),
    ]

    var body: some View {
        GeometryReader { space in
            let size = space.size
            let orbit = min(size.width * 0.78, 360)
            ZStack {
                EllipticalGradient(colors: [Color(.sky), .clear], center: .center)
                Ellipse()
                    .stroke(Color.accentColor.opacity(0.32), style: .init(lineWidth: 1, dash: [4, 4]))
                    .frame(width: orbit, height: orbit / 1.48)
                    .rotationEffect(.degrees(-16))
                Ellipse()
                    .stroke(Color.accentColor.opacity(0.24), lineWidth: 1)
                    .frame(width: orbit * 0.64, height: orbit * 0.64 / 1.48)
                    .rotationEffect(.degrees(-16))
                pin.position(x: size.width * 0.43, y: size.height * 0.16)
                pin.position(x: size.width * 0.79, y: size.height * 0.73)
                Button("Bluetooth status", systemImage: "antenna.radiowaves.left.and.right") { router.sheet = .mesh }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 29))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(Color(.cobalt), in: .circle)
                    .background { Circle().fill(Color(.cobalt).opacity(0.15)).padding(-9) }
                    .shadow(color: Color(.cobalt).opacity(0.27), radius: 8, y: 6)
                    .position(x: size.width / 2, y: size.height / 2)
                ForEach(Array(zip(people, Self.spots)), id: \.0.id) { person, spot in
                    Button { open(person.id) } label: {
                        Avatar(photo: account.photo(of: person.id), size: spot.size)
                            .padding(3)
                            .background(Color(.cloud), in: .circle)
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                    }
                        .accessibilityLabel(person.name)
                        .position(x: size.width * spot.x, y: size.height * spot.y)
                }
            }
            .buttonStyle(.plain)
        }
        .frame(height: 235)
        .padding(.bottom, 8)
    }

    private var pin: some View {
        Circle().fill(Color(.satellite)).frame(width: 9, height: 9)
            .background { Circle().fill(Color(.satellite).opacity(0.15)).padding(-5) }
            .accessibilityHidden(true)
    }
}
