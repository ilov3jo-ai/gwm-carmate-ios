import SwiftUI
@main struct HavalCockpitApp: App {
 @StateObject var store=VehicleStore()
 var body: some Scene { WindowGroup { RootView().environmentObject(store) } }
}
