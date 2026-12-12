import SwiftData
import SwiftUI

@main
struct boletas_de_honorarios_clApp: App {
    @State private var sessionStore = SessionStore()
    @State private var reportsStore = ReportsStore()
    @State private var pdfStore = PDFStore()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            CachedAnnualReport.self,
            CachedMonthlyReport.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(sessionStore)
                .environment(reportsStore)
                .environment(pdfStore)
        }
        .modelContainer(sharedModelContainer)
    }
}
