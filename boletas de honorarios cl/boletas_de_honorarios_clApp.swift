//
//  boletas_de_honorarios_clApp.swift
//  boletas de honorarios cl
//
//  Created by Francisco Barra on 12-12-26.
//

import SwiftUI
import SwiftData

@main
struct boletas_de_honorarios_clApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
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
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
