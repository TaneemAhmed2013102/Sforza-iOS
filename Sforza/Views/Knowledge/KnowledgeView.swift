//
//  KnowledgeView.swift
//  Sforza
//
//  The knowledge base (material tailoring picks from) with its score, and the job-search profile.
//

import SwiftData
import SwiftUI

struct KnowledgeView: View {
    @Query private var bases: [KnowledgeBase]
    @Query(filter: #Predicate<ResumeDocument> { $0.isMain }) private var mainCVs: [ResumeDocument]
    @Query private var profiles: [SearchProfile]

    var body: some View {
        NavigationStack {
            Group {
                if let base = bases.first {
                    KnowledgeBaseForm(base: base, master: mainCVs.first, profile: profiles.first)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Knowledge base")
            .toolbar { AppToolbar() }
        }
    }
}

private struct KnowledgeBaseForm: View {
    @Bindable var base: KnowledgeBase
    let master: ResumeDocument?
    let profile: SearchProfile?

    @State private var library = Library()
    @State private var loaded = false

    private var score: KnowledgeScore {
        KnowledgeScore(content: master.map { $0.bestContent(for: $0.sourceLang) }, library: library, notes: base.notes)
    }

    var body: some View {
        ThemedForm {
            Section {
                ScoreCard(score: score)
            } footer: {
                Text("Counts your main master CV and this knowledge base together. Below 60, tailored CVs and letters have little to choose from.")
            }
            ItemListSection(type: .projects, items: $library.projects, title: "Projects")
            ItemListSection(type: .experience, items: $library.experience, title: "Work experience")
            ItemListSection(type: .skills, items: $library.skills, title: "Skills")
            ItemListSection(type: .certifications, items: $library.certifications, title: "Certificates and courses")
            Section {
                TextEditor(text: $base.notes)
                    .frame(minHeight: 160)
            } header: {
                Text("Notes")
            } footer: {
                Text("Free-form facts: results with numbers, side work, awards, tools, context a CV line cannot hold.")
            }
        }
        .onAppear {
            if !loaded {
                library = base.library
                loaded = true
            }
        }
        .onChange(of: library) {
            if loaded { base.library = library }
        }
        .onChange(of: base.notes) { base.updatedAt = .now }
    }
}

/// The knowledge score: its level, each part's progress and the next steps that add the most.
struct ScoreCard: View {
    let score: KnowledgeScore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ScoreRing(value: score.score, size: 64, lineWidth: 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(score.level.label).font(.title3.weight(.semibold))
                    Text(score.level.says).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 10) {
                ForEach(score.parts) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(part.label).font(.subheadline)
                            Spacer()
                            Text("\(Int(part.have.rounded())) / \(Int(part.target)) \(part.unit)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: part.ratio)
                            .tint(KnowledgeScore.color(for: Int(part.ratio * 100)))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !score.next.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next steps").font(.subheadline.weight(.semibold))
                    ForEach(score.next.prefix(3)) { step in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("+\(step.gain)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.green)
                                .frame(width: 30, alignment: .leading)
                            Text(step.text).font(.subheadline)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

/// What the user is looking for, with an optional block on top.
struct SearchProfileForm<Header: View>: View {
    @Bindable var profile: SearchProfile
    @ViewBuilder var header: Header

    var body: some View {
        ThemedForm {
            header
            Section("What") {
                TitledField("Target roles", text: $profile.roles, prompt: "iOS developer, data analyst, working student…", multiline: true)
                ForEach(JobType.allCases) { type in
                    Toggle(type.label, isOn: Binding(
                        get: { profile.jobTypesRaw.contains(type.rawValue) },
                        set: { on in
                            profile.jobTypesRaw.removeAll { $0 == type.rawValue }
                            if on { profile.jobTypesRaw.append(type.rawValue) }
                        }
                    ))
                }
            }
            Section("Where") {
                TitledField("Country", text: $profile.country, prompt: "Empty means Germany")
                TitledField("Cities and regions", text: $profile.locations, prompt: "Dortmund, Bochum, remote in Germany…", multiline: true)
                Stepper("Radius: \(profile.radiusKm) km", value: $profile.radiusKm, in: 0...300, step: 5)
                ForEach([("onsite", "On-site"), ("hybrid", "Hybrid"), ("remote", "Remote")], id: \.0) { mode in
                    Toggle(mode.1, isOn: Binding(
                        get: { profile.workModes.contains(mode.0) },
                        set: { on in
                            profile.workModes.removeAll { $0 == mode.0 }
                            if on { profile.workModes.append(mode.0) }
                        }
                    ))
                }
            }
            Section("German") {
                TitledField("Your German level", text: $profile.germanLevel, prompt: "A1, B2, fluent…")
                Picker("Highest requirement worth applying to", selection: Binding(get: { profile.germanLimit }, set: { profile.germanLimit = $0 })) {
                    ForEach(GermanLimit.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
            }
            Section("Availability") {
                TitledField("Availability", text: $profile.availability, prompt: "20 h/week in the semester, full-time in the holidays…", multiline: true)
                TitledField("Earliest start", text: $profile.start, prompt: "Immediately, 1 March…")
                TitledField("Salary", text: $profile.salary, prompt: "€15/h, 45k…")
                TitledField("Residence and work permit", text: $profile.workPermit, prompt: "Student visa, 20 h/week during the semester…", multiline: true)
            }
            Section("Targets") {
                TitledField("Preferred industries and companies", text: $profile.targets, prompt: "Tech, mobility, research institutes…", multiline: true)
                TitledField("Job sites to search first", text: $profile.sites, prompt: "One per line: name, link, what for", multiline: true)
                    .lineLimit(2...8)
                TitledField("Deal-breakers", text: $profile.avoid, prompt: "Industries, companies or tasks to skip", multiline: true)
            }
            Section("Documents") {
                Picker("Languages", selection: Binding(get: { profile.docLangs }, set: { profile.docLangs = $0 })) {
                    ForEach(DocLangs.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
                Stepper("Highest AI-detector score: \(profile.maxAIPercent)%", value: $profile.maxAIPercent, in: 0...100, step: 5)
                Stepper("Drafts per search: \(profile.perRun)", value: $profile.perRun, in: 1...20)
                Stepper("Lowest fit worth a draft: \(profile.minFit)", value: $profile.minFit, in: 0...100, step: 5)
                TitledField("Your rules for CVs and letters", text: $profile.cvRules, prompt: "Always one page, British English…", multiline: true)
                    .lineLimit(2...8)
            }
            Section {
                ForEach(ContactType.allCases) { type in
                    Toggle(type.label, isOn: Binding(
                        get: { !profile.letterHideContactsRaw.contains(type.rawValue) },
                        set: { shown in
                            profile.letterHideContactsRaw.removeAll { $0 == type.rawValue }
                            if !shown { profile.letterHideContactsRaw.append(type.rawValue) }
                        }
                    ))
                }
            } header: {
                Text("Contacts on letters")
            } footer: {
                Text("Contact lines the letters leave out. The CVs keep them.")
            }
            Section("Notes") {
                TitledField("Notes", text: $profile.notes, prompt: "Anything else worth knowing", multiline: true)
                    .lineLimit(3...10)
            }
        }
        .onDisappear { profile.updatedAt = .now }
    }
}

#Preview {
    KnowledgeView()
        .previewEnvironment()
        .modelContainer(Store.preview())
}
