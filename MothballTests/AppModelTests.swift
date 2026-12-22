import Foundation
import Observability
import Testing

@testable import Mothball

/// Hands out whichever vault iCloud's current state calls for.
private actor VaultSwitch {
  private(set) var current: FakeVault

  init(_ vault: FakeVault) {
    current = vault
  }

  func change(to vault: FakeVault) {
    current = vault
  }
}

@MainActor
@Suite("AppModel")
struct AppModelTests {
  private let log = CallLog()
  private let suiteName = "AppModelTests-\(UUID().uuidString)"

  private func makeModel(_ vaults: VaultSwitch, contacts: [ContactSummary] = []) throws -> AppModel
  {
    AppModel(
      phone: FakePhone(contacts: contacts, log: log),
      makeVault: { await vaults.current },
      observer: recordingObserver("AppModel"),
      diagnostics: SpikeRunner(observer: recordingObserver("SpikeRunner")),
      defaults: try #require(UserDefaults(suiteName: suiteName)))
  }

  private func removeDefaults() {
    UserDefaults.standard.removePersistentDomain(forName: suiteName)
  }

  @Test("reloading follows the vault when iCloud turns on")
  func followsVault() async throws {
    defer { removeDefaults() }
    let vaults = VaultSwitch(FakeVault(log: log, location: .local))
    let model = try makeModel(vaults)
    await model.load()
    #expect(model.vaultLocation == .local)
    #expect(!model.hasEntriesInICloud)

    let cloud = FakeVault(log: log)
    let entry = await cloud.seed(summary("alex"))
    await vaults.change(to: cloud)
    await model.load()

    #expect(model.vaultLocation == .iCloud)
    #expect(model.vaultEntries.map(\.id) == [entry.id])
  }

  @Test("turning iCloud off says the vault is there, even after a relaunch")
  func remembersICloudEntries() async throws {
    defer { removeDefaults() }
    let cloud = FakeVault(log: log)
    _ = await cloud.seed(summary("alex"))
    let vaults = VaultSwitch(cloud)
    let model = try makeModel(vaults)
    await model.load()
    #expect(!model.hasEntriesInICloud)

    await vaults.change(to: FakeVault(log: log, location: .local))
    await model.load()
    #expect(model.hasEntriesInICloud)

    let relaunched = try makeModel(vaults)
    await relaunched.load()
    #expect(relaunched.hasEntriesInICloud)
  }

  @Test("applying changes nothing if iCloud turned off since the review")
  func refusesChangedVault() async throws {
    defer { removeDefaults() }
    let vaults = VaultSwitch(FakeVault(log: log))
    let model = try makeModel(vaults, contacts: [summary("alex")])
    await model.load()
    model.togglePendingArchive("alex")

    await vaults.change(to: FakeVault(log: log, location: .local))
    let results = await model.apply(resolutions: [:])

    #expect(results.map(\.id) == ["vault"])
    #expect(await log.calls.isEmpty)
    #expect(model.pendingArchive == ["alex"])
    #expect(model.vaultLocation == .local)
  }
}
