import SwiftUI

struct ContentView: View {
    @State private var appState = AppState()
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var layoutReady = false

    var body: some View {
        @Bindable var appState = appState

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(appState: appState)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
        } detail: {
            if layoutReady {
                detailView
                    .id(appState.selectedSection)
                    .background(.windowBackground)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.windowBackground)
            }
        }
        .navigationSplitViewStyle(.prominentDetail)
        .task(id: "startup") {
            try? await Task.sleep(for: .milliseconds(200))
            layoutReady = true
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
                    Label { LocalizedText("toolbar.refresh") } icon: { Image(systemName: "arrow.clockwise") }
                }

                if appState.selectedSection == .containers {
                    Button {
                        appState.showRunContainer = true
                    } label: {
                        Label { LocalizedText("toolbar.run_container") } icon: { Image(systemName: "play") }
                    }

                    Button {
                        appState.showCreateContainer = true
                    } label: {
                        Label { LocalizedText("toolbar.create_container") } icon: { Image(systemName: "plus") }
                    }
                }

                if appState.selectedSection == .images {
                    Button {
                        appState.showPullImage = true
                    } label: {
                        Label { LocalizedText("toolbar.pull_image") } icon: { Image(systemName: "arrow.down.circle") }
                    }
                }

                if appState.selectedSection == .networks {
                    Button {
                        appState.showCreateNetwork = true
                    } label: {
                        Label { LocalizedText("toolbar.create_network") } icon: { Image(systemName: "plus") }
                    }
                }

                if appState.selectedSection == .volumes {
                    Button {
                        appState.showCreateVolume = true
                    } label: {
                        Label { LocalizedText("toolbar.create_volume") } icon: { Image(systemName: "plus") }
                    }
                }

                if appState.selectedSection == .machines {
                    Button {
                        appState.showCreateMachine = true
                    } label: {
                        Label { LocalizedText("toolbar.create_machine") } icon: { Image(systemName: "plus") }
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
        .overlay(alignment: .top) {
            ToastView(appState: appState)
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
            Label { LocalizedText(section.displayName) } icon: { Image(systemName: section.iconName) }
                .tag(section)
        }
        .listStyle(.sidebar)
        .overlay(alignment: .bottom) {
            if appState.servicesRunning {
                HStack {
                    Circle()
                        .fill(.green)
                        .frame(width: 8, height: 8)
                    LocalizedText("status.services_running")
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

            LocalizedText("services.not_running")
                .font(.title2.bold())

            if let msg = appState.errorMessage {
                Text(msg)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            LocalizedText("services.start_hint")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button { Task { @MainActor in
                try? await runSystemStart()
                try? await Task.sleep(for: .seconds(3))
                await appState.refresh()
            }} label: {
                LocalizedText("services.try_start")
            }
            .buttonStyle(.borderedProminent)

            Button { Task { @MainActor in
                await appState.refresh()
            }} label: {
                LocalizedText("toolbar.refresh")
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

struct ToastView: View {
    @Bindable var appState: AppState

    var body: some View {
        if let toast = appState.toast {
            HStack(spacing: 8) {
                Image(systemName: toast.icon)
                    .foregroundStyle(toast.color == .success ? .green : .red)
                Text(toast.text)
                    .font(.callout)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(radius: 4, y: 2)
            .padding(.top, 12)
            .transition(.move(edge: .top).combined(with: .opacity))
            .id(toast.id)
            .task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { appState.toast = nil }
            }
        }
    }
}
