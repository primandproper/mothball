import Foundation

/// Made-up contacts for the App Store screenshots, held in memory in place of the real contact
/// store and vault when the app launches with `-screenshotSeed YES`.
enum ScreenshotSeed {
  static var isOn: Bool {
    UserDefaults.standard.bool(forKey: "screenshotSeed")
  }

  static func phone() -> any PhoneContactStore {
    SeededPhone(contacts: [
      contact("Amara", "Okafor", phone: "(312) 555-0142"),
      contact("Amy", "Softball Team", phone: "(503) 555-0121"),
      contact("Ben", "Whitlock", phone: "(312) 555-0117"),
      contact("Carla", "Subletter", email: "carla@example.com"),
      contact("Dale", "Old Landlord", phone: "(503) 555-0163"),
      contact("Devon", "Pierce", phone: "(312) 555-0188"),
      contact("Elena", "Petrova", phone: "(312) 555-0109"),
      contact("Hannah", "Lindqvist", email: "hannah@example.com"),
      contact("Isaac", "Romero", phone: "(312) 555-0150"),
      contact("Mom", "", phone: "(312) 555-0101"),
      contact("Priya", "Raman", phone: "(312) 555-0176"),
      contact("Theo", "Nakamura", phone: "(312) 555-0134"),
    ])
  }

  static func vault() -> any VaultStore {
    SeededVault(entries: [
      entry(
        contact(
          "Marcus", "Bell", phone: "(503) 555-0172", email: "marcus.bell@example.com",
          organization: "Bell & Sons Plumbing"),
        daysAgo: 12, note: "Fixed the water heater in the Portland house. Worth calling again."),
      entry(contact("Janet", "Carpool", phone: "(503) 555-0139"), daysAgo: 12, note: ""),
      entry(contact("Oscar", "Feld", email: "oscar.feld@example.com"), daysAgo: 40, note: ""),
      entry(contact("Riley", "Kickball", phone: "(503) 555-0104"), daysAgo: 40, note: ""),
      entry(contact("Sofia", "Realtor", phone: "(503) 555-0195"), daysAgo: 95, note: ""),
      entry(contact("Wes", "From the Hostel", phone: "(415) 555-0128"), daysAgo: 95, note: ""),
    ])
  }

  private static func contact(
    _ given: String, _ family: String, phone: String? = nil, email: String? = nil,
    organization: String = ""
  ) -> ContactSummary {
    ContactSummary(
      id: "\(given) \(family)", givenName: given, familyName: family,
      organizationName: organization, phoneNumbers: phone.map { [$0] } ?? [],
      emailAddresses: email.map { [$0] } ?? [])
  }

  private static func entry(_ contact: ContactSummary, daysAgo: Int, note: String) -> VaultEntry {
    VaultEntry(
      schemaVersion: VaultEntry.currentSchemaVersion, id: contact.id,
      archivedAt: Date.now.addingTimeInterval(TimeInterval(-daysAgo * 24 * 60 * 60)),
      originalIdentifier: contact.id, containerIdentifier: nil, summary: contact, note: note)
  }
}

private actor SeededPhone: PhoneContactStore {
  private var contacts: [ContactSummary]

  init(contacts: [ContactSummary]) {
    self.contacts = contacts
  }

  func access() -> ContactAccess { .full }
  func requestAccess() -> ContactAccess { .full }
  func scopeName() -> String { "iCloud" }
  func summaries() -> [ContactSummary] { contacts }

  func archive(_ id: String) throws -> ContactArchive {
    guard let contact = contacts.first(where: { $0.id == id }) else {
      throw PhoneContactStoreError.notFound(id)
    }
    return ContactArchive(
      summary: contact, containerIdentifier: nil, keyedArchive: Data(), vCard: Data())
  }

  func delete(_ id: String) {
    contacts.removeAll { $0.id == id }
  }

  func restore(_ archive: ContactArchive) -> RestoreOutcome {
    contacts.append(archive.summary)
    return RestoreOutcome(identifier: archive.summary.id, differences: [])
  }
}

private actor SeededVault: VaultStore {
  nonisolated let location = VaultLocation.iCloud
  private var mothballed: [VaultEntry]

  init(entries: [VaultEntry]) {
    mothballed = entries
  }

  func adoptLocalEntries() -> [String] { [] }

  func entries() -> VaultListing {
    VaultListing(entries: mothballed, unreadable: [])
  }

  func save(_ archive: ContactArchive, note: String, to shelf: VaultShelf) -> VaultEntry {
    let entry = VaultEntry(
      schemaVersion: VaultEntry.currentSchemaVersion, id: archive.summary.id, archivedAt: .now,
      originalIdentifier: archive.summary.id, containerIdentifier: nil, summary: archive.summary,
      note: note)
    if shelf == .mothballed {
      mothballed.append(entry)
    }
    return entry
  }

  func archive(for entry: VaultEntry) -> ContactArchive {
    ContactArchive(
      summary: entry.summary, containerIdentifier: nil, keyedArchive: Data(), vCard: Data())
  }

  func markRestored(_ entry: VaultEntry) {
    mothballed.removeAll { $0.id == entry.id }
  }

  func discard(_ entry: VaultEntry) {
    mothballed.removeAll { $0.id == entry.id }
  }

  func updateNote(_ note: String, for entry: VaultEntry) -> VaultEntry {
    var updated = entry
    updated.note = note
    if let index = mothballed.firstIndex(where: { $0.id == entry.id }) {
      mothballed[index] = updated
    }
    return updated
  }
}
