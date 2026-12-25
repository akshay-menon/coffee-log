import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""
    @State private var keySuffix: String?
    @State private var checkingKey = true
    @State private var saveFailed = false
    @AppStorage(BrewingGear.grinderKey) private var grinder = BrewingGear.defaultGrinder

    private var trimmedInput: String { keyInput.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            PrintList {
                Section {
                    if checkingKey {
                        ProgressView()
                    } else if let keySuffix {
                        LabeledContent("API key", value: "•••• " + keySuffix)
                        Button("Remove key", role: .destructive) {
                            APIKeyStore.remove()
                            self.keySuffix = nil
                        }
                    } else {
                        SecureField("Paste your key (sk-ant-…)", text: $keyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save key") {
                            if APIKeyStore.save(trimmedInput) {
                                keySuffix = String(trimmedInput.suffix(4))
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
                    PrintHeading("Claude")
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
                    PrintHeading("Your gear")
                } footer: {
                    Text("Guides give grind sizes as settings on this grinder. Regenerate a guide after changing it.")
                }
            }
            .task {
                guard checkingKey else { return }
                keySuffix = await APIKeyStore.load().map { String($0.suffix(4)) }
                checkingKey = false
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
