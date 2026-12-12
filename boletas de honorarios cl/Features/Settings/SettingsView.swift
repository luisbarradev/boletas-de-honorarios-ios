import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(PDFStore.self) private var pdfStore
    @Environment(\.modelContext) private var modelContext

    @State private var cacheSizeBytes: Int64 = 0
    @State private var confirmingSignOut = false
    @State private var cacheClearedFeedback = false

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: cacheSizeBytes, countStyle: .file)
    }

    var body: some View {
        @Bindable var session = session

        Form {
            Section("Cuenta SII") {
                if !session.taxpayerName.isEmpty {
                    LabeledContent("Contribuyente", value: session.taxpayerName)
                }
                if case .signedIn(let rut) = session.state {
                    LabeledContent("RUT", value: rut)
                }
            }

            Section("Seguridad y privacidad") {
                Toggle("Bloquear con \(BiometricGate.biometryName)", isOn: $session.biometricLockEnabled)
                Toggle("Ocultar montos", isOn: $session.hideAmounts)
            }

            Section("Almacenamiento local") {
                LabeledContent("PDFs en caché", value: formattedCacheSize)
                Button("Borrar caché local") {
                    clearCache()
                }
            }

            Section {
                Button("Cerrar sesión", role: .destructive) {
                    confirmingSignOut = true
                }
            } footer: {
                Text("Al cerrar sesión se eliminan tus credenciales del Llavero, la caché y los PDFs descargados en este dispositivo.")
            }

            Section("Acerca de") {
                LabeledContent("Versión", value: "1.0")
                Text("Aplicación no oficial, no afiliada al Servicio de Impuestos Internos (SII). Todas las conexiones van directo desde tu dispositivo a sii.cl sin servidores intermedios.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Ajustes")
        .sensoryFeedback(.success, trigger: cacheClearedFeedback)
        .onAppear {
            cacheSizeBytes = pdfStore.cacheSizeBytes()
        }
        .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive) {
                Task {
                    await session.signOut(modelContext: modelContext, pdfStore: pdfStore, reportsStore: reports)
                }
            }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func clearCache() {
        pdfStore.clearCache()
        reports.clearMemory()
        try? modelContext.delete(model: CachedAnnualReport.self)
        try? modelContext.delete(model: CachedMonthlyReport.self)
        try? modelContext.save()
        cacheSizeBytes = pdfStore.cacheSizeBytes()
        cacheClearedFeedback.toggle()
    }
}
