//
//  Store.swift
//  Sforza
//
//  The SwiftData schema, first-launch setup and the sample data.
//

import Foundation
import SwiftData

enum Store {
    /// Every model kept on disk.
    static let models: [any PersistentModel.Type] = [
        ResumeDocument.self,
        JobApplication.self,
        CoverLetter.self,
        BoardColumn.self,
        KnowledgeBase.self,
        SearchProfile.self,
    ]

    /// A container in memory for previews, filled with the sample data.
    @MainActor
    static func preview() -> ModelContainer {
        do {
            let container = try ModelContainer(
                for: Schema(models),
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            loadSample(into: container.mainContext)
            return container
        } catch {
            fatalError("Could not create the preview container: \(error)")
        }
    }

    /// What a new install starts with: the six stages, an empty master CV, an empty knowledge base and search profile.
    /// Runs on every launch and only adds what is missing.
    @MainActor
    static func prepare(_ context: ModelContext) {
        if (try? context.fetchCount(FetchDescriptor<BoardColumn>())) == 0 {
            for (index, stage) in BuiltinStage.allCases.enumerated() {
                context.insert(BoardColumn(key: stage.rawValue, label: stage.label, position: index))
            }
        }
        if (try? context.fetchCount(FetchDescriptor<ResumeDocument>())) == 0 {
            context.insert(ResumeDocument(name: "Master CV", isMain: true))
        }
        if (try? context.fetchCount(FetchDescriptor<KnowledgeBase>())) == 0 {
            context.insert(KnowledgeBase())
        }
        if (try? context.fetchCount(FetchDescriptor<SearchProfile>())) == 0 {
            context.insert(SearchProfile())
        }
        try? context.save()
    }

    /// Adds the fictional applicant of the demo: a master CV, a knowledge base and a few cards.
    @MainActor
    static func loadSample(into context: ModelContext) {
        prepare(context)

        let cv = ResumeDocument(name: "Alex Morgan – Master", isMain: true, content: Sample.master)
        // The empty master CV of a new install makes way for the sample one.
        for existing in (try? context.fetch(FetchDescriptor<ResumeDocument>())) ?? [] {
            let content = existing.bestContent(for: nil)
            let untouched = content.personal.name.isEmpty && content.sections.allSatisfy { $0.text.isEmpty && $0.items.isEmpty }
            if untouched, existing.applications.isEmpty {
                context.delete(existing)
            } else {
                existing.isMain = false
            }
        }
        context.insert(cv)

        if let kb = try? context.fetch(FetchDescriptor<KnowledgeBase>()).first {
            kb.library = Sample.library
            kb.notes = Sample.notes
        }

        let northwind = JobApplication(title: "Working Student Data Analytics", company: "Northwind Traders", stage: BuiltinStage.applied.rawValue, order: 0)
        northwind.location = "Essen"
        northwind.workMode = "Hybrid"
        northwind.employment = "Working student · 20 h/week"
        northwind.source = "LinkedIn"
        northwind.fitScore = 82
        northwind.fitSummary = "SQL, Power BI and Python match the posting; no dbt experience yet."
        northwind.nextStep = "Call with HR"
        northwind.nextDate = Calendar.current.date(byAdding: .day, value: 3, to: .now)
        northwind.resume = cv
        northwind.lang = .en
        let letter = CoverLetter(
            lang: .en,
            subject: "Application for the Working Student Data Analytics position",
            recipient: "Northwind Traders GmbH\nHR Team\nHauptstraße 1\n45127 Essen",
            body: "Dear Sir or Madam,\n\nI am applying for the Working Student Data Analytics position. At Northwind Traders I already build Power BI sales reports for 12 regional managers on a SQL data model, and I would like to bring that experience to your team.\n\nIn my M.Sc. Business Analytics I work with Python, SQL and statistics every week. I can work 20 hours a week during the semester.\n\nKind regards,"
        )
        northwind.letters.append(letter)
        northwind.history = [
            StageEvent(stage: BuiltinStage.saved.rawValue, at: .now.addingTimeInterval(-6 * 86_400)),
            StageEvent(stage: BuiltinStage.applied.rawValue, at: .now.addingTimeInterval(-2 * 86_400)),
        ]
        northwind.appliedOn = .now.addingTimeInterval(-2 * 86_400)
        letter.markSent(at: .now.addingTimeInterval(-2 * 86_400))

        let contoso = JobApplication(title: "Data Analyst Intern", company: "Contoso Logistics", stage: BuiltinStage.saved.rawValue, order: 0)
        contoso.location = "Dortmund"
        contoso.fitScore = 64
        contoso.deadline = Calendar.current.date(byAdding: .day, value: 10, to: .now)

        let fabrikam = JobApplication(title: "Junior BI Developer", company: "Fabrikam", stage: BuiltinStage.interview.rawValue, order: 0)
        fabrikam.location = "Remote"
        fabrikam.fitScore = 75
        fabrikam.appliedOn = .now.addingTimeInterval(-12 * 86_400)

        let tailspin = JobApplication(title: "Werkstudent Datenanalyse", company: "Tailspin Toys", stage: BuiltinStage.draft.rawValue, order: 0)
        tailspin.location = "Düsseldorf"
        tailspin.letters.append(CoverLetter(lang: .de, subject: "Bewerbung als Werkstudent Datenanalyse"))

        // The fictional applicant stays in the app; it never goes to a Sforza account.
        cv.localOnly = true
        for card in [northwind, contoso, fabrikam, tailspin] {
            card.localOnly = true
            context.insert(card)
        }
        try? context.save()
    }
}

/// The fictional applicant of the demo.
enum Sample {
    private static func item(_ title: String, _ subtitle: String = "", location: String = "", start: String = "", end: String = "",
                             current: Bool = false, details: String = "", description: String = "", level: Int = 0) -> SectionItem {
        SectionItem(title: title, subtitle: subtitle, location: location, start: start, end: end, current: current,
                    details: details, description: description, level: level)
    }

    static var master: ResumeContent {
        var summary = CVSection(type: .summary, lang: .en)
        summary.text = "M.Sc. Business Analytics student with two years of part-time work in sales and logistics analytics. Builds SQL data models, Power BI reports and Python analyses on messy business data. English native, German and Spanish at B1."

        var experience = CVSection(type: .experience, lang: .en)
        experience.items = [
            item("Working Student, Sales Analytics", "Northwind Traders", location: "Hybrid", start: "2025/04", current: true,
                 description: "- Built **Power BI** sales reports for 12 regional managers on a **SQL** data model refreshed every night.\n- Cleaned and matched **80k+ customer records** from two CRM systems before a migration.\n- Automated a weekly margin analysis in **Python (pandas)** that used to take a day in Excel."),
            item("Data Analyst Intern", "Contoso Logistics", location: "On-site", start: "2024/07", end: "2024/12",
                 description: "- Analysed delivery times for 300 routes in **SQL** and flagged the slowest depots in a **Tableau** dashboard.\n- Wrote data quality checks for shipment data and documented the fixes with the IT team."),
            item("Research Assistant, Survey Lab", "Example University", location: "Hybrid", start: "2023/10", end: "2024/06",
                 description: "- Prepared survey data for four studies in **R** and wrote the descriptive statistics.\n- Kept the lab's data dictionary and codebooks up to date."),
            item("Customer Service Assistant", "Fabrikam Coffee", location: "Part-time", start: "2021/09", end: "2023/06",
                 description: "- Handled orders and complaints in English and German, and trained three new colleagues."),
        ]

        var education = CVSection(type: .education, lang: .en)
        education.items = [
            item("M.Sc. Business Analytics", "Example Technical University", location: "Germany", start: "2024/10", end: "Expected 2026"),
            item("B.Sc. Economics", "Example University", start: "2020/10", end: "2024/09",
                 description: "**_Relevant Coursework_:** Econometrics, Statistics, Databases, Marketing Analytics."),
        ]

        var projects = CVSection(type: .projects, lang: .en)
        projects.items = [
            item("Retail Demand Forecast", description: "Weekly demand forecast for 40 stores from two years of sales in Python (scikit-learn); 18% lower error than the naive baseline."),
            item("Customer Churn Dashboard", description: "Power BI report that tracks churn by cohort and region, built on a star schema in PostgreSQL."),
            item("Survey Text Classifier", description: "Sorted 5,000 open survey answers into topics with a small text classifier in Python."),
        ]

        var languages = CVSection(type: .languages, lang: .en)
        languages.items = [
            item("English", "Native", level: 5),
            item("German", "B1", level: 3),
            item("Spanish", "B1", level: 3),
        ]

        var skills = CVSection(type: .skills, lang: .en)
        skills.items = [
            item("Data & Analytics", details: "SQL, Python (pandas, NumPy), R, Power BI (DAX, Power Query), Tableau, KPI reporting."),
            item("Data Engineering", details: "PostgreSQL, ETL pipelines, data modeling, data cleaning, Git."),
            item("Statistics", details: "Regression, forecasting, A/B testing, survey analysis."),
            item("Office", details: "Advanced Excel, PowerPoint, Jira."),
        ]

        var certifications = CVSection(type: .certifications, lang: .en)
        certifications.items = [
            item("Power BI Data Analyst (PL-300)", "Microsoft"),
            item("Google Data Analytics Certificate", "Google"),
        ]

        return ResumeContent(
            personal: Personal(
                name: "Alex Morgan",
                headline: "M.Sc. Business Analytics Student · Data Analysis & Reporting",
                contacts: [
                    Contact(type: .email, value: "alex.morgan@example.com"),
                    Contact(type: .phone, value: "+49 170 0000000"),
                    Contact(type: .location, value: "Essen, Germany"),
                    Contact(type: .linkedin, value: "linkedin.com/in/example"),
                    Contact(type: .github, value: "github.com/example"),
                ]
            ),
            sections: [summary, experience, education, projects, languages, skills, certifications]
        )
    }

    static var library: Library {
        Library(
            projects: [
                item("Inventory Reporting Pipeline", description: "Loaded nightly inventory exports into PostgreSQL and built stock-level dashboards; reconciled the counts with the warehouse team."),
            ],
            skills: [
                item("BI & Visualization", details: "Power BI (DAX, Power Query), Tableau, matplotlib, plotly"),
                item("Data Management", details: "PostgreSQL, ETL pipelines, data modeling, data cleaning"),
                item("Programming", details: "Python (pandas, NumPy, scikit-learn), R, SQL, Git"),
                item("Office", details: "Advanced Excel, PowerPoint"),
            ]
        )
    }

    static let notes = "Sample notes: results with numbers per job, courses, tools used. The writers may quote these on CVs and letters."
}
