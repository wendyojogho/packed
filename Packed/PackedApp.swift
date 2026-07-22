//
//  PackedApp.swift
//  Packed
//
//  Created by Wendy Ojogho on 7/7/26.
//

import AppIntents
import SwiftUI

@main
struct PackedApp: App {
    init() {
        PackedShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
