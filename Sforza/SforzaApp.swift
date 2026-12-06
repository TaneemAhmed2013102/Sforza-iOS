//
//  SforzaApp.swift
//  Sforza
//
//  Created by Taneem Ahmed on 04.12.26.
//

import SwiftData
import SwiftUI

@main
struct SforzaApp: App {
    @State private var appearance = AppearanceSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                // The theme reads the settings, so it goes inside them.
                .themed()
                .environment(appearance)
        }
        // Everything is stored on the device with SwiftData and is there again the next time the app opens.
        .modelContainer(for: Store.models)
    }
}
