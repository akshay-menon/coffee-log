import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""
    @State private var keySuffix: String?
    @State private var checkingKey = true
    @State private var saveFailed = false
    @AppStorage(BrewResearch.preference) private var webResearch = true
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
                        Claude writes guides, plans brews and coaches tastings. For your coffee profile, \
                        Insights sends Anthropic counts of cups, coffees, origins, roasts, processes and \
                        flavor notes grouped by preference. For Origins you enjoy, it sends \
                        cup counts, rated cup counts and average ratings by origin. Each summary stays \
                        on this iPhone until its numbers change.

                        Create a key at console.anthropic.com. It's stored in this iPhone's Keychain.
                        """)
                }

                Section {
                    NavigationLink("AeroPress library") { BrewLibraryView() }
                    Toggle("Research new bags online", isOn: $webResearch)
                } header: {
                    PrintHeading("Brew recommendations")
                } footer: {
                    Text("With your API key, Claude can run up to four paid searches per bag (two for roasters and two for community advice) and read one product page. Searches use the name, roaster, origin, region, producer, variety, process and roast. Search excludes photos and personal cup notes. Results stay on this iPhone and are reused until the bag details change. If search is off or unavailable, Claude can still use the library and your past cups.")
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
