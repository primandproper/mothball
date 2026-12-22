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
    _model = State(
      initialValue: AppModel(
        phone: LivePhoneContactStore(observer: makeObserver("PhoneContactStore", pillars)),
        makeVault: { try await FileVault.resolve(observer: vaultObserver) },
        observer: makeObserver("AppModel", pillars)))
    #if DEBUG
      diagnostics = SpikeRunner(observer: makeObserver("SpikeRunner", pillars))
    #endif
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
