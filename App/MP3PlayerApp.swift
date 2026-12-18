import SwiftUI

@main struct MP3PlayerApp: App {
    @StateObject var lib = Library()
    @StateObject var player = Player()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(lib).environmentObject(player).tint(.primary) }
    }
}
