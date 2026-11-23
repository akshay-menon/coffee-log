import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""
    @State private var savedKey = APIKeyStore.current
    @State private var saveFailed = false
    @AppStorage(BrewingGear.grinderKey) private var grinder = BrewingGear.defaultGrinder

    private var trimmedInput: String { keyInput.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let savedKey {
                        LabeledContent("API key", value: "•••• " + String(savedKey.suffix(4)))
                        Button("Remove key", role: .destructive) {
                            APIKeyStore.remove()
                            self.savedKey = nil
                        }
                    } else {
                        SecureField("Paste your key (sk-ant-…)", text: $keyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save key") {
                            if APIKeyStore.save(trimmedInput) {
                                savedKey = APIKeyStore.current
                                keyInput = ""
                                saveFailed = false
                            } else {
                                saveFailed = true
                            }
                        }
                        .disabled(trimmedInput.isEmpty)
                        if saveFailed {
                            Text("Couldn't save the key to the Keychain. Try again.")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                } header: {
                    Text("Claude")
                } footer: {
                    Text("""
                        Used to write a summary and brewing guide for each coffee, about 1¢ per coffee. \
                        Create a key at console.anthropic.com. It's stored in this iPhone's Keychain and only \
                        sent to Anthropic when a guide is written.
                        """)
                }

                Section {
                    LabeledContent("Grinder") {
                        TextField(BrewingGear.defaultGrinder, text: $grinder)
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                    }
                } header: {
                    Text("Your gear")
                } footer: {
                    Text("Guides give grind sizes as settings on this grinder. Regenerate a guide after changing it.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    SettingsView()
}
