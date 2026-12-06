//
//  KnowledgeScore.swift
//  Sforza
//
//  How well stocked the knowledge is: the master CV and the knowledge base together, since a tailored CV or letter
//  can only pick from those two. Each part has a minimum for good tailoring; the score is the weighted share of
//  those minimums reached, 0 to 100, and the next steps say what adds the most.
//

import SwiftUI

nonisolated struct KnowledgeScore: Sendable {
    enum PartID: String, Sendable {
        case experience, projects, skills, results, education, notes
    }

    struct Part: Identifiable, Sendable {
        let id: PartID
        let label: String
        /// How much of the minimum is there, in the part's unit.
        let have: Double
        let target: Double
        let unit: String
        /// 0…1 of the minimum reached.
        let ratio: Double
        let weight: Double
        let rule: String
        var points: Double { (weight * ratio * 10).rounded() / 10 }
    }

    struct Step: Identifiable, Sendable {
        let part: PartID
        let text: String
        let gain: Int
        var id: String { part.rawValue }
    }

    struct Level: Sendable {
        let label: String
        let says: String
    }

    let score: Int
    let parts: [Part]
    let next: [Step]

    var level: Level { Self.level(of: score) }

    static func level(of score: Int) -> Level {
        switch score {
        case 90...: Level(label: "Excellent", says: "Every job finds what it needs here.")
        case 75...: Level(label: "Strong", says: "Tailoring has plenty to choose from.")
        case 50...: Level(label: "Good", says: "Good for most jobs; some will find gaps.")
        case 25...: Level(label: "Taking shape", says: "Tailored CVs repeat the same few points.")
        default: Level(label: "Just started", says: "Tailoring has little to work with yet.")
        }
    }

    /// Red at 0, through orange and yellow, to green at 100.
    static func color(for score: Int) -> Color {
        let clamped = Double(max(0, min(100, score)))
        return Color(hue: (5 + clamped * 1.15) / 360, saturation: 0.75, brightness: 0.85)
    }

    // MARK: Counting

    /// The points of a description: its non-empty lines, bullet marks and markdown left out.
    static func points(_ description: String) -> [String] {
        description.split(separator: "\n").map { line in
            String(line)
                .replacing(/^\s*(?:[-*•·]|\d+[.)])\s*/, with: "")
                .replacing(/[*_`]/, with: "")
                .trimmingCharacters(in: .whitespaces)
        }
        .filter { $0.count > 2 }
    }

    /// A point with a figure in it (12 dashboards, 30 %, 2x faster); years and dates alone do not count.
    static func hasFigure(_ line: String) -> Bool {
        line
            .replacing(/\b\d{1,2}[.\/-]\d{1,2}[.\/-]\d{2,4}\b|\b\d{1,2}[.\/]\d{4}\b/, with: "")
            .replacing(/\b(19|20)\d{2}\b/, with: "")
            .contains(where: \.isNumber)
    }

    /// Distinct skills: a skill item with details is a group ("Languages: Python, SQL"), its details the skills.
    static func skillNames(_ items: [SectionItem]) -> Set<String> {
        var out = Set<String>()
        for item in items {
            let parts: [String] = item.details.trimmingCharacters(in: .whitespaces).isEmpty
                ? [item.title]
                : item.details.split(separator: /[,;·•|\n]|\s\/\s|\band\b|\bund\b/).map(String.init)
            for part in parts {
                let name = part
                    .replacing(/[*_`]/, with: "")
                    .replacing(/\(.*?\)/, with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                    .lowercased()
                if (1...40).contains(name.count) { out.insert(name) }
            }
        }
        return out
    }

    static func wordCount(_ text: String) -> Int {
        text.matches(of: /[\p{L}\p{N}]{2,}/).count
    }

    private static func key(_ parts: String...) -> String {
        parts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.joined(separator: "|")
    }

    /// Entries once each; the fuller version of a duplicate counts.
    private static func merge(_ list: [SectionItem], key: (SectionItem) -> String, size: (SectionItem) -> Int) -> [SectionItem] {
        var byKey: [String: SectionItem] = [:]
        var order: [String] = []
        for item in list {
            let k = key(item)
            guard k != "|", !k.isEmpty else { continue }
            if let was = byKey[k] {
                if size(item) > size(was) { byKey[k] = item }
            } else {
                byKey[k] = item
                order.append(k)
            }
        }
        return order.compactMap { byKey[$0] }
    }

    private static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) \(n == 1 ? one : (many ?? one + "s"))"
    }

    // MARK: Score

    init(content: ResumeContent?, library: Library, notes: String) {
        let roles = Self.merge(
            ((content?.items(of: .experience) ?? []) + library.experience).filter { !$0.hidden },
            key: { Self.key($0.title, $0.subtitle) },
            size: { Self.points($0.description).count }
        )
        let projects = Self.merge(
            ((content?.items(of: .projects) ?? []) + library.projects).filter { !$0.hidden },
            key: { Self.key($0.title) },
            size: { $0.description.count }
        )
        let skills = Self.skillNames((content?.items(of: .skills) ?? []) + library.skills)
        let measured = (roles + projects).flatMap { Self.points($0.description) }.filter(Self.hasFigure).count
        let degrees = (content?.items(of: .education) ?? []).filter { !($0.title + $0.subtitle).trimmingCharacters(in: .whitespaces).isEmpty }.count
        let certificates = Set(((content?.items(of: .certifications) ?? []) + library.certifications).map { Self.key($0.title) }.filter { !$0.isEmpty }).count
        let languages = (content?.items(of: .languages) ?? []).filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let noteWords = Self.wordCount(notes)

        // A role counts fully with 3 points, a project with 2 points or a paragraph; less counts in part.
        let roleValue = roles.reduce(0.0) { $0 + min(1, Double(Self.points($1.description).count) / 3) }
        let projectValue = projects.reduce(0.0) { sum, project in
            let n = Self.points(project.description).count
            return sum + (n >= 2 || project.description.count >= 120 ? 1 : n == 1 ? 0.6 : 0.3)
        }
        let educationValue = Double(min(degrees, 1) + min(certificates, 2) + min(languages, 2))

        func part(_ id: PartID, _ label: String, value: Double, have: Double, target: Double, weight: Double, unit: String, rule: String) -> Part {
            Part(id: id, label: label, have: have, target: target, unit: unit, ratio: max(0, min(1, value / target)), weight: weight, rule: rule)
        }
        let parts = [
            part(.experience, "Work experience", value: roleValue, have: Double(roles.filter { Self.points($0.description).count >= 3 }.count),
                 target: 3, weight: 25, unit: "roles", rule: "Roles with at least 3 points each"),
            part(.projects, "Projects", value: projectValue,
                 have: Double(projects.filter { Self.points($0.description).count >= 2 || $0.description.count >= 120 }.count),
                 target: 6, weight: 25, unit: "projects", rule: "Projects with what you built and how"),
            part(.skills, "Skills", value: Double(skills.count), have: Double(skills.count), target: 20, weight: 15,
                 unit: "skills", rule: "Tools, languages and methods, counted once each"),
            part(.results, "Results with numbers", value: Double(measured), have: Double(measured), target: 8, weight: 15,
                 unit: "results", rule: "Points with a figure: time saved, users, accuracy, scale"),
            part(.education, "Education, certificates, languages", value: educationValue, have: educationValue, target: 5, weight: 10,
                 unit: "items", rule: "A degree, 2 certificates or courses, 2 languages"),
            part(.notes, "Notes and context", value: Double(noteWords), have: Double(noteWords), target: 150, weight: 10,
                 unit: "words", rule: "Context a CV line cannot hold: side work, awards, details"),
        ]
        score = Int(parts.reduce(0) { $0 + $1.weight * $1.ratio }.rounded())
        self.parts = parts

        func tip(_ p: Part) -> String {
            let missing = max(0, Int(p.target - p.have))
            switch p.id {
            case .experience:
                return roles.count >= Int(p.target)
                    ? "Give your roles at least 3 points each: what you did, with what, and the result"
                    : "Describe \(Self.plural(max(1, missing), "more role")) with at least 3 points each (jobs, working student posts, internships)"
            case .projects:
                return "Add \(Self.plural(max(1, missing), "more project")): what you built, the tools, and what came out of it"
            case .skills:
                return "Add \(Self.plural(missing, "more skill")): tools, programming languages, methods"
            case .results:
                return "Put a figure on \(Self.plural(missing, "more result")): time saved, users, accuracy, money, scale"
            case .education:
                if degrees < 1 { return "Add your degree to your master CV" }
                if certificates < 2 {
                    let n = 2 - certificates
                    return "Add \(Self.plural(n, "certificate")) or course\(n == 1 ? "" : "s")"
                }
                return "List your languages with their level in your master CV"
            case .notes:
                return "Write about \(max(20, Int((Double(missing) / 10).rounded(.up)) * 10)) more words of notes: context, side work, awards, details"
            }
        }
        next = parts
            .filter { $0.ratio < 1 }
            .map { Step(part: $0.id, text: tip($0), gain: Int(($0.weight * (1 - $0.ratio)).rounded())) }
            .sorted { $0.gain > $1.gain }
    }
}
