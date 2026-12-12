import SwiftUI

struct RootView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(\.scenePhase) private var scenePhase

    private enum AppTab: Hashable {
        case summary, invoices, calculator, settings
    }

    @State private var selectedTab: AppTab = .summary

    var body: some View {
        ZStack {
            switch session.state {
            case .signedOut:
                LoginView()
            case .locked:
                lockedView
            case .signedIn:
                mainTabView
            }

            if scenePhase != .active && session.state != .signedOut {
                privacyOverlay
            }
        }
        .task {
            await session.restoreSavedSessionIfAvailable()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                session.lockIfNeeded()
            }
        }
    }

    private var mainTabView: some View {
        TabView(selection: $selectedTab) {
            Tab("Resumen", systemImage: "chart.bar.xaxis", value: .summary) {
                NavigationStack {
                    SummaryView { month in
                        reports.selectedMonth = month
                        selectedTab = .invoices
                    }
                }
            }

            Tab("Boletas", systemImage: "doc.text", value: .invoices) {
                InvoicesView()
            }

            Tab("Calculadora", systemImage: "function", value: .calculator) {
                NavigationStack {
                    CalculatorView()
                }
            }

            Tab("Ajustes", systemImage: "gearshape", value: .settings) {
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }

    private var lockedView: some View {
        VStack(spacing: 20) {
            Image(systemName: BiometricGate.biometrySymbol)
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text("Boletas de Honorarios")
                .font(.title2.bold())

            Text("Desbloquea con \(BiometricGate.biometryName) para continuar.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                Task { await session.unlockWithBiometrics() }
            } label: {
                Label("Desbloquear", systemImage: BiometricGate.biometrySymbol)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .task {
            await session.unlockWithBiometrics()
        }
    }

    private var privacyOverlay: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("Boletas de Honorarios")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
