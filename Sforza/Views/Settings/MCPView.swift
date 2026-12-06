//
//  MCPView.swift
//  Sforza
//
//  The MCP connector of the Sforza account: the address an agent such as Claude connects to, to find jobs and
//  prepare drafts on the board, and ready-made prompts built from the job-search profile.
//

import SwiftData
import SwiftUI

struct MCPView: View {
    @Query private var profiles: [SearchProfile]
    @Environment(\.theme) private var theme

    @State private var connector = Keychain.string(AccountKeys.connector)
    @State private var revealed = false
    @State private var copied: String?
    @State private var jobLink = ""
    @State private var focus = ""

    var body: some View {
        ThemedForm {
            Section {
                if let connector {
                    if revealed {
                        Text(connector)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                        HStack {
                            Button("Copy", systemImage: "doc.on.doc") { copy(connector, as: "connector") }
                            Spacer()
                            ShareLink(item: connector) { Label("Share", systemImage: "square.and.arrow.up") }
                        }
                        .buttonStyle(.borderless)
                    } else {
                        Button("Show my connector address", systemImage: "eye") { revealed = true }
                    }
                } else {
                    Label("Sign in to your Sforza account (Settings › Account) to get your connector address.", systemImage: "person.crop.circle.badge.exclamationmark")
                        .foregroundStyle(theme.mutedForeground)
                }
            } header: {
                Text("Connector")
            } footer: {
                Text("It is yours alone and works in this account only. Keep it private: it gives full access to your CVs and board.")
            }

            Section("Connect your agent") {
                step(1, "Once: add a custom MCP connector in your agent. In Claude: Settings › Connectors › Add custom connector, and paste your connector address.")
                step(2, "Turn on the connector. If your agent has a browser, sign in there once to LinkedIn, Indeed, StepStone, GPTZero and Pangram.")
                step(3, "Start a prompt below from the + menu of Claude (the connector lists them), or copy it here and paste it.")
                step(4, "Import again under Account to bring the drafts your agent prepared into the app.")
            }

            if let profile = profiles.first {
                Section {
                    TextField("Optional focus, e.g. “data engineering only”", text: $focus)
                    promptButton("Find jobs and prepare drafts", "Searches the job boards, picks the best matches and leaves a tailored CV and letter for each in Draft.",
                                 MCPPrompts.jobHunt(profile, focus: focus))
                    TextField("Job link", text: $jobLink)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                    promptButton("Draft one application", "Tailored CV, motivation letter, AI check and a complete Draft card for one job link.",
                                 MCPPrompts.draft(jobLink))
                        .disabled(jobLink.isEmpty)
                    promptButton("Review my drafts", "Checks every Draft card for missing pieces, closed postings and deadlines.", MCPPrompts.review)
                    promptButton("Plan follow-ups and interviews", "Follow-up e-mails for applications without an answer and interview prep.", MCPPrompts.followUp)
                    promptButton("Add my projects and knowledge", "Reads your GitHub and asks questions to fill the knowledge base.", MCPPrompts.knowledge)
                } header: {
                    Text("Prompts")
                } footer: {
                    Text("Built from your job-search profile (the Job search tab).")
                }
            }
        }
        .navigationTitle("MCP connector")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: copied)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .frame(width: 22, height: 22)
                .background(theme.primary, in: .circle)
                .foregroundStyle(theme.onPrimary)
            Text(text).font(.subheadline)
        }
    }

    private func promptButton(_ title: String, _ summary: String, _ prompt: String) -> some View {
        Button {
            copy(prompt, as: title)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(theme.foreground)
                    Text(summary).font(.caption).foregroundStyle(theme.mutedForeground)
                }
                Spacer()
                Image(systemName: copied == title ? "checkmark" : "doc.on.doc")
            }
        }
    }

    private func copy(_ text: String, as label: String) {
        UIPasteboard.general.string = text
        copied = label
    }
}

/// The agent prompts of the web app, shortened: the connector serves the full versions in Claude's + menu.
enum MCPPrompts {
    static func wishes(_ p: SearchProfile, focus: String = "") -> String {
        let germany = p.country.trimmingCharacters(in: .whitespaces).isEmpty || p.country.lowercased().contains("german")
        let types = p.jobTypesRaw.compactMap(JobType.init(rawValue:)).map(\.label)
        let modes = p.workModes.map { ["onsite": "on-site", "hybrid": "hybrid", "remote": "remote"][$0] ?? $0 }
        var lines = ["What I am looking for:", "- Roles: \(p.roles.isEmpty ? "roles that fit my CV and knowledge base" : p.roles)"]
        if !types.isEmpty { lines.append("- Job types: \(types.joined(separator: ", "))") }
        lines.append("- Country: \(germany ? "Germany" : p.country)")
        lines.append("- Where: \(p.locations.isEmpty ? "near the city on my CV" : p.locations)\(p.radiusKm > 0 ? " (radius about \(p.radiusKm) km)" : "")")
        if !modes.isEmpty { lines.append("- Work mode: \(modes.joined(separator: ", "))") }
        if germany { lines.append("- German: my level is \(p.germanLevel.isEmpty ? "the one on my CV" : p.germanLevel). Apply only where the requirement is: \(p.germanLimit.label).") }
        for (label, value) in [("Availability", p.availability), ("Earliest start", p.start), ("Salary", p.salary), ("Work permit", p.workPermit),
                               ("Prefer", p.targets), ("Avoid", p.avoid), ("Also", p.notes), ("Focus of this run", focus)] where !value.isEmpty {
            lines.append("- \(label): \(value)")
        }
        return lines.joined(separator: "\n")
    }

    static func jobHunt(_ p: SearchProfile, focus: String) -> String {
        """
        Use the Sforza connector. Read get_profile first. Find up to \(p.perRun) jobs that fit, then for each one with a fit of at least \(p.minFit): \
        save it, tailor a CV, write the motivation letter in \(p.docLangs.label.lowercased()), check the documents with an AI-text detector \
        (keep them at or under \(p.maxAIPercent)% AI) and leave a complete card in Draft.

        \(wishes(p, focus: focus))
        \(p.sites.isEmpty ? "" : "\nSearch these sites first:\n\(p.sites)")
        """
    }

    static func draft(_ url: String) -> String {
        "Use the Sforza connector. Read get_profile, then prepare one application for this job: \(url)\nSave the card, tailor a CV, write the motivation letter, run the AI check and leave a complete card in Draft."
    }

    static let review = "Use the Sforza connector. Go through every card in Draft: find missing CVs, letters or form answers, postings that closed and deadlines that are close. Fix what you can and tell me which to send first."
    static let followUp = "Use the Sforza connector. For applications without an answer for over a week, draft a short follow-up e-mail in the card notes; for upcoming interviews, write interview prep into the notes."
    static let knowledge = "Use the Sforza connector. Read get_profile and my GitHub, then ask me questions one at a time to fill the knowledge base with my projects, results with numbers, skills and context. Save what you learn with the knowledge base tools."
}
