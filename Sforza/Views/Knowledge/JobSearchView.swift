//
//  JobSearchView.swift
//  Sforza
//
//  The job search page: what the user is looking for, kept in the search profile and read by the AI agent and the
//  MCP prompts.
//

import SwiftData
import SwiftUI

struct JobSearchView: View {
    @Query private var profiles: [SearchProfile]
    @Query private var applications: [JobApplication]
    @Environment(\.askAI) private var askAI
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var showAllRoles = false

    var body: some View {
        NavigationStack {
            Group {
                if let profile = profiles.first {
                    SearchProfileForm(profile: profile) {
                        Section {
                            summary(profile)
                            Button {
                                askAI(AIBridge.findJobsPrompt(in: context))
                            } label: {
                                Label("Find jobs with my AI", systemImage: "sparkles")
                                    .font(.headline)
                            }
                            NavigationLink {
                                MCPView()
                            } label: {
                                Label("Prompts for your own agent (MCP)", systemImage: "point.3.connected.trianglepath.dotted")
                            }
                        } footer: {
                            Text("Your AI (Claude, ChatGPT or Gemini) searches with these details, your master CV and your knowledge base, and saves what it finds to Saved.")
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Job search")
            .toolbar { AppToolbar() }
        }
    }

    private func summary(_ profile: SearchProfile) -> some View {
        let types = profile.jobTypesRaw.compactMap(JobType.init(rawValue:)).map { $0.label.replacing(/\s*\(.*\)$/, with: "") }
        let modes = profile.workModes.map { ["onsite": "On-site", "hybrid": "Hybrid", "remote": "Remote"][$0] ?? $0 }
        let sent = applications.filter { $0.baseStage.isSent || $0.baseStage == .rejected }.count
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                badge("scope", size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOOKING FOR")
                        .font(.caption2.weight(.bold))
                        .kerning(1)
                        .foregroundStyle(theme.mutedForeground)
                    Text(profile.roles.isEmpty ? "Add the roles you are looking for below." : profile.roles)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.foreground)
                        .lineLimit(showAllRoles ? nil : 4)
                    if profile.roles.count > 160 {
                        Button(showAllRoles ? "Show less" : "Show more") {
                            withAnimation(.snappy) { showAllRoles.toggle() }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                        .padding(.top, 2)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                if !types.isEmpty { detail("briefcase.fill", types.joined(separator: " · ")) }
                if !profile.locations.isEmpty {
                    detail("mappin.and.ellipse", profile.locations + (profile.radiusKm > 0 ? "  ·  \(profile.radiusKm) km" : ""))
                }
                if !modes.isEmpty { detail("building.2.fill", modes.joined(separator: " · ")) }
                if !profile.availability.isEmpty { detail("clock.fill", profile.availability) }
            }
            HStack(spacing: 10) {
                stat("tray.full.fill", "\(applications.count)", "on the board")
                stat("paperplane.fill", "\(sent)", "sent")
                stat("gauge.with.needle.fill", "\(profile.minFit)", "lowest fit")
            }
        }
        .padding(.vertical, 6)
    }

    /// An icon on its own tinted tile, apart from the text beside it.
    private func badge(_ symbol: String, size: CGFloat = 26) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(theme.onPrimary)
            .frame(width: size, height: size)
            .background(theme.primary.gradient, in: .rect(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }

    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            badge(symbol)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(theme.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stat(_ symbol: String, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.primary)
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(theme.foreground)
            Text(label)
                .font(.caption)
                .foregroundStyle(theme.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(theme.primary.opacity(0.08), in: .rect(cornerRadius: 12))
    }
}

#Preview {
    JobSearchView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
