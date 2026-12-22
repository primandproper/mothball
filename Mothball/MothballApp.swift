import Observability
import SwiftUI

@main
struct MothballApp: App {
  @State private var model: AppModel
  #if DEBUG
    private let diagnostics: SpikeRunner
    private let runSpike = ProcessInfo.processInfo.arguments.contains("-runSpike")
  #endif

  init() {
    let pillars = ObservabilityConfig(serviceName: "mothball").bootstrap()
    let vaultObserver = makeObserver("FileVault", pillars)
    var phone: any PhoneContactStore = LivePhoneContactStore(
      observer: makeObserver("PhoneContactStore", pillars))
    var makeVault: @Sendable () async throws -> any VaultStore = {
      try await FileVault.resolve(observer: vaultObserver)
    }
    #if DEBUG
      diagnostics = SpikeRunner(observer: makeObserver("SpikeRunner", pillars))
      if ScreenshotSeed.isOn {
        phone = ScreenshotSeed.phone()
        let vault = ScreenshotSeed.vault()
        makeVault = { vault }
      }
    #endif
    _model = State(
      initialValue: AppModel(
        phone: phone, makeVault: makeVault, observer: makeObserver("AppModel", pillars)))
  }

  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if runSpike {
          SpikeView(runner: diagnostics, autorun: true)
        } else {
          RootView(model: model)
            .environment(\.diagnostics, diagnostics)
        }
      #else
        RootView(model: model)
      #endif
    }
  }
}
