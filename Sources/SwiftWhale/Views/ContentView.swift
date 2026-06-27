import SwiftUI

struct ContentView: View {
    @State private var appState = AppState()

    var body: some View {
        @Bindable var appState = appState

        NavigationSplitView {
            SidebarView(appState: appState)
        } detail: {
            detailView
        }
        .navigationSplitViewStyle(.balanced)
        .task(id: "startup") {
            await appState.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { @MainActor in
                await appState.refresh()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await appState.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }

                if appState.selectedSection == .containers {
                    Button {
                        appState.showRunContainer = true
                    } label: {
                        Label("Run Container", systemImage: "play")
                    }

                    Button {
                        appState.showCreateContainer = true
                    } label: {
                        Label("Create Container", systemImage: "plus")
                    }
                }

                if appState.selectedSection == .images {
                    Button {
                        appState.showPullImage = true
                    } label: {
                        Label("Pull Image", systemImage: "arrow.down.circle")
                    }
                }

                if appState.selectedSection == .networks {
                    Button {
                        appState.showCreateNetwork = true
                    } label: {
                        Label("Create Network", systemImage: "plus")
                    }
                }

                if appState.selectedSection == .volumes {
                    Button {
                        appState.showCreateVolume = true
                    } label: {
                        Label("Create Volume", systemImage: "plus")
                    }
                }

                if appState.selectedSection == .machines {
                    Button {
                        appState.showCreateMachine = true
                    } label: {
                        Label("Create Machine", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $appState.showRunContainer) {
            RunContainerView(appState: appState)
        }
        .sheet(isPresented: $appState.showCreateContainer) {
            CreateContainerView(appState: appState)
        }
        .sheet(isPresented: $appState.showPullImage) {
            PullImageView(appState: appState)
        }
        .sheet(isPresented: $appState.showCreateNetwork) {
            CreateNetworkView(appState: appState)
        }
        .sheet(isPresented: $appState.showCreateVolume) {
            CreateVolumeView(appState: appState)
        }
        .sheet(isPresented: $appState.showCreateMachine) {
            CreateMachineView(appState: appState)
        }
        .sheet(isPresented: $appState.showExecContainer) {
            if let id = appState.selectedContainerId {
                ExecContainerView(appState: appState, containerId: id)
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if !appState.servicesRunning {
            ServiceNotRunningView(appState: appState)
        } else {
            switch appState.selectedSection {
            case .containers: ContainerListView(appState: appState)
            case .images: ImageListView(appState: appState)
            case .networks: NetworkListView(appState: appState)
            case .volumes: VolumeListView(appState: appState)
            case .machines: MachineListView(appState: appState)
            case .builder: BuilderView(appState: appState)
            case .registry: RegistryView(appState: appState)
            case .system: SystemView(appState: appState)
            }
        }
    }
}

struct SidebarView: View {
    @Bindable var appState: AppState

    var body: some View {
        List(NavigationSection.allCases, selection: $appState.selectedSection) { section in
            Label(section.rawValue, systemImage: section.iconName)
                .tag(section)
        }
        .listStyle(.sidebar)
        .overlay(alignment: .bottom) {
            if appState.servicesRunning {
                HStack {
                    Circle()
                        .fill(.green)
                        .frame(width: 8, height: 8)
                    Text("Services Running")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
            }
        }
    }
}

struct ServiceNotRunningView: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)

            Text("Container Services Not Running")
                .font(.title2.bold())

            if let msg = appState.errorMessage {
                Text(msg)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Text("Run `container system start` in Terminal to start services, or click below.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Try Starting Services") {
                Task { @MainActor in
                    try? await runSystemStart()
                    try? await Task.sleep(for: .seconds(3))
                    await appState.refresh()
                }
            }
            .buttonStyle(.borderedProminent)

            Button("Refresh") {
                Task { @MainActor in
                    await appState.refresh()
                }
            }
            .buttonStyle(.bordered)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func runSystemStart() async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["container", "system", "start"]
        try process.run()
        process.waitUntilExit()
    }
}
