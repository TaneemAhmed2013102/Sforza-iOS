//
//  SettingsView.swift
//  Sforza
//
//  The menu behind Sforza's portrait: account, appearance, AI, the MCP connector and where the app comes from.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppearanceSettings.self) private var appearance
    @Environment(\.theme) private var theme
    @AppStorage(AccountKeys.username) private var username = ""
    @Environment(\.openAI) private var openAI

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    HStack(spacing: 14) {
                        ThemeLogo(size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sforza").font(.title2.weight(.semibold))
                            Text("Resume, cover letter and match scoring").font(.subheadline).foregroundStyle(theme.mutedForeground)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    NavigationLink {
                        AccountView()
                    } label: {
                        LabeledContent {
                            Text(Keychain.string(AccountKeys.session) == nil ? "Not signed in" : username)
                        } label: {
                            Label("Account", systemImage: "person.crop.circle")
                        }
                    }
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        LabeledContent {
                            Text(appearance.look.label)
                        } label: {
                            Label("Appearance", systemImage: "paintpalette")
                        }
                    }
                    Button {
                        dismiss()
                        openAI()
                    } label: {
                        LabeledContent {
                            Text("Claude · ChatGPT · Gemini")
                        } label: {
                            Label("My AI", systemImage: "sparkles")
                        }
                    }
                    .foregroundStyle(theme.foreground)
                    NavigationLink {
                        MCPView()
                    } label: {
                        Label("MCP connector", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                }
                Section {
                    Link(destination: URL(string: "https://github.com/oussenn/sforza")!) {
                        Label("Source of the original web app", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    NavigationLink {
                        ScrollView {
                            Text(Self.license)
                                .font(.footnote.monospaced())
                                .padding()
                        }
                        .navigationTitle("Licence")
                    } label: {
                        Label("Licence", systemImage: "doc.plaintext")
                    }
                } footer: {
                    Text("The portraits, sakura art and theme sounds come from Sforza by oussenn, under the MIT licence.")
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

    static let license = """
    MIT License

    Copyright (c) 2026 oussenn

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated \
    documentation files (the "Software"), to deal in the Software without restriction, including without limitation the \
    rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit \
    persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the \
    Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE \
    WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR \
    COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR \
    OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

/// The top-bar buttons of every page: Sforza's portrait (the menu) and the light/dark switch.
struct AppToolbar: ToolbarContent {
    @Environment(\.openSettings) private var openSettings

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: openSettings) {
                ThemeLogo(size: 30)
            }
            .accessibilityLabel("Settings")
        }
        ToolbarItem(placement: .topBarLeading) {
            ThemeToggleButton()
        }
        ToolbarItem(placement: .topBarLeading) {
            AgentButton()
        }
    }
}

/// Opens the user's own AI (Claude, ChatGPT or Gemini).
private struct AgentButton: View {
    @Environment(\.openAI) private var openAI

    var body: some View {
        Button(action: openAI) {
            Image(systemName: "sparkles")
        }
        .accessibilityLabel("My AI")
    }
}

extension EnvironmentValues {
    /// Opens the settings sheet.
    @Entry var openSettings: () -> Void = {}
    /// Opens the AI page (the user's Claude, ChatGPT or Gemini).
    @Entry var openAI: () -> Void = {}
}
