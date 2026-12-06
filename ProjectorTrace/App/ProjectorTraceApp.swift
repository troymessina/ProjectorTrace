import SwiftUI

@main
struct ProjectorTraceApp: App {
    @StateObject private var session = TraceSession()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(session)
        }
    }
}
