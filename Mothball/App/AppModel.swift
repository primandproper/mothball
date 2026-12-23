import Foundation
import Observation

// Selective import: Observability also exports `struct Observation` (a recording test double),
// which shadows the Observation module that the @Observable macro expands against.
import protocol Observability.Observer

@MainActor
@Observable
final class AppModel {
  enum Phase {
    case loading
    case needsAccess(ContactAccess)
    case ready
    case failed(String)
  }

  private(set) var phase: Phase = .loading
  private(set) var contacts: [ContactSummary] = []
  private(set) var vaultEntries: [VaultEntry] = []
  private(set) var unreadableEntries: [String] = []
  private(set) var scopeName = ""
  private(set) var vaultLocation: VaultLocation?
  /// Local entries that couldn't be moved into the iCloud vault.
  private(set) var unmovedEntries: [String] = []
  /// iCloud is unavailable now, but had mothballed contacts when it was last seen.
  private(set) var hasEntriesInICloud = false
  var errorMessage: String?

  var pendingArchive: Set<ContactSummary.ID> = []
  var pendingRestore: Set<VaultEntry.ID> = []

  let diagnostics: SpikeRunner

  private let phone: any PhoneContactStore
  private let makeVault: @Sendable () async throws -> any VaultStore
  private let observer: any Observer
  private let defaults: UserDefaults
  private var vault: (any VaultStore)?
  private var opening: Task<any VaultStore, any Error>?
  private var isApplying = false

  private static let iCloudHasEntriesKey = "iCloudVaultHasEntries"

  init(
    phone: any PhoneContactStore,
    makeVault: @escaping @Sendable () async throws -> any VaultStore,
    observer: any Observer,
    diagnostics: SpikeRunner,
    defaults: UserDefaults = .standard
  ) {
    self.phone = phone
    self.makeVault = makeVault
    self.observer = observer
    self.diagnostics = diagnostics
    self.defaults = defaults
  }

  var pendingCount: Int { pendingArchive.count + pendingRestore.count }

  var plan: ChangePlan {
    ChangePlan(
      archive: contacts.filter { pendingArchive.contains($0.id) },
      restore: vaultEntries.filter { pendingRestore.contains($0.id) })
  }

  func load() async {
    let access = await phone.access()
    guard access == .full else {
      phase = .needsAccess(access)
      return
    }

    do {
      let vault = try await openVault()
      contacts = try await phone.summaries().sorted {
        $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
      }
      scopeName = try await phone.scopeName()
      let listing = try await vault.entries()
      vaultEntries = listing.entries.sorted {
        $0.summary.displayName.localizedStandardCompare($1.summary.displayName)
          == .orderedAscending
      }
      unreadableEntries = listing.unreadable
      vaultLocation = vault.location
      if vault.location == .iCloud {
        defaults.set(
          !listing.entries.isEmpty || !listing.unreadable.isEmpty, forKey: Self.iCloudHasEntriesKey)
      }
      hasEntriesInICloud =
        vault.location == .local && defaults.bool(forKey: Self.iCloudHasEntriesKey)

      pendingArchive.formIntersection(contacts.map(\.id))
      pendingRestore.formIntersection(vaultEntries.map(\.id))
      phase = .ready
    } catch {
      observer.logger.error("loading contacts and vault", error)
      phase = .failed(error.localizedDescription)
    }
  }

  func requestAccess() async {
    do {
      _ = try await phone.requestAccess()
    } catch {
      observer.logger.error("requesting contacts access", error)
      errorMessage = error.localizedDescription
    }
    await load()
  }

  func preflight() async throws -> Preflight {
    try await Applier(phone: phone, vault: currentVault(), observer: observer).preflight(plan)
  }

  func apply(resolutions: [String: ConflictResolution]) async -> [ApplyResult] {
    let vault: any VaultStore
    do {
      vault = try await openVault()
    } catch {
      observer.logger.error("opening the vault to apply", error)
      return [ApplyResult(id: "vault", name: "Vault", outcome: .failed(error.localizedDescription))]
    }
    // What was reviewed, including consent to a local vault, only holds for the vault it was
    // reviewed against.
    guard vault.location == vaultLocation else {
      await load()
      return [
        ApplyResult(
          id: "vault", name: "Vault",
          outcome: .failed(
            "iCloud Drive was turned on or off since you reviewed, so nothing changed. "
              + "Review your changes again."))
      ]
    }
    isApplying = true
    let results = await Applier(phone: phone, vault: vault, observer: observer)
      .apply(plan, resolutions: resolutions)
    isApplying = false
    pendingArchive = []
    pendingRestore = []
    await load()
    return results
  }

  func saveNote(_ note: String, for entry: VaultEntry) async {
    do {
      let updated = try await currentVault().updateNote(note, for: entry)
      if let index = vaultEntries.firstIndex(where: { $0.id == entry.id }) {
        vaultEntries[index] = updated
      }
    } catch {
      observer.logger.error("saving note for vault entry \(entry.id)", error)
      errorMessage = "Couldn't save the note: \(error.localizedDescription)"
    }
  }

  func togglePendingArchive(_ id: ContactSummary.ID) {
    if pendingArchive.remove(id) == nil {
      pendingArchive.insert(id)
    }
  }

  func togglePendingRestore(_ id: VaultEntry.ID) {
    if pendingRestore.remove(id) == nil {
      pendingRestore.insert(id)
    }
  }

  private func currentVault() async throws -> any VaultStore {
    if let vault {
      return vault
    }
    return try await openVault()
  }

  /// Resolves the vault afresh, since iCloud can be turned on or off while the app is in the
  /// background. Callers share one attempt so entries are never adopted twice at once, and the vault
  /// stays put while changes are being applied to it.
  private func openVault() async throws -> any VaultStore {
    if isApplying, let vault {
      return vault
    }
    if let opening {
      return try await opening.value
    }
    let task = Task<any VaultStore, any Error> {
      let opened = try await makeVault()
      unmovedEntries = await opened.adoptLocalEntries()
      vault = opened
      return opened
    }
    opening = task
    defer { opening = nil }
    return try await task.value
  }
}
