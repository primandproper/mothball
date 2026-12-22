import SwiftUI

struct MothballedView: View {
  @Bindable var model: AppModel

  var body: some View {
    List {
      if model.vaultLocation == .local {
        Section {
          Label(localVaultWarning, systemImage: "exclamationmark.icloud")
            .foregroundStyle(.orange)
        }
      }
      if !model.unmovedEntries.isEmpty {
        Section {
          Label(
            "These couldn't be moved to iCloud Drive and are still only on this phone: "
              + model.unmovedEntries.joined(separator: ", ")
              + ". Mothball tries again each time you open it.",
            systemImage: "exclamationmark.icloud"
          )
          .foregroundStyle(.orange)
        }
      }
      if !model.unreadableEntries.isEmpty {
        Section {
          Label(
            "\(model.unreadableEntries.count) vault entries couldn't be read: "
              + model.unreadableEntries.joined(separator: ", "),
            systemImage: "exclamationmark.triangle"
          )
          .foregroundStyle(.red)
        }
      }
      ForEach(model.vaultEntries) { entry in
        let pending = model.pendingRestore.contains(entry.id)
        NavigationLink(value: entry) {
          HStack {
            VStack(alignment: .leading) {
              Text(entry.summary.displayName)
              Text(entry.archivedAt, format: .dateTime.year().month().day())
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if pending {
              Image(systemName: "arrow.uturn.backward.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel("Will be restored")
            }
          }
        }
        .swipeActions {
          Button(pending ? "Don't Restore" : "Restore") {
            model.togglePendingRestore(entry.id)
          }
          .tint(pending ? .gray : .green)
        }
      }
    }
    .overlay {
      if model.vaultEntries.isEmpty && !model.hasEntriesInICloud {
        ContentUnavailableView(
          "Nothing Mothballed", systemImage: "archivebox",
          description: Text("Contacts you mothball show up here."))
      }
    }
    .navigationTitle("Mothballed")
    .navigationDestination(for: VaultEntry.self) { entry in
      ArchivedContactView(model: model, entry: entry)
    }
  }

  private var localVaultWarning: String {
    if model.hasEntriesInICloud {
      return
        "Your vault is in iCloud Drive, which is off for Mothball. Turn it back on in Settings "
        + "to see the contacts in it. Until then, anything you mothball is only on this phone."
    }
    return "iCloud Drive is off, so the vault is only on this phone. Deleting the app or losing "
      + "the phone loses every mothballed contact."
  }
}
