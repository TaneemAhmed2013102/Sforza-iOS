<div align="center">

<img src="Sforza/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="120" alt="Sforza app icon">

# Sforza for iOS

**A native SwiftUI job-application tracker: board, CVs, cover letters, knowledge base and job search, synced with your Sforza account.**

![Platform](https://img.shields.io/badge/platform-iOS%2018%2B-black?logo=apple)
![Devices](https://img.shields.io/badge/iPhone-13%20and%20newer-blue?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![SwiftData](https://img.shields.io/badge/storage-SwiftData-34C759)

<img src="Sforza/Assets.xcassets/Theme/logo-standard.imageset/logo-standard.png" width="56" alt="Standard logo">
<img src="Sforza/Assets.xcassets/Theme/logo-sakura.imageset/logo-sakura.png" width="56" alt="Sakura logo">
<img src="Sforza/Assets.xcassets/Theme/logo-terminal.imageset/logo-terminal.png" width="56" alt="Terminal logo">
<img src="Sforza/Assets.xcassets/Theme/logo-space.imageset/logo-space.png" width="56" alt="Space logo">

</div>

---

Sforza for iOS is a native rebuild of the [Sforza](https://github.com/oussenn/sforza) web app. Everything is stored on the
device with SwiftData, so the app works offline. When you sign in to a Sforza server
(by default [sforza.oussenn.com](https://sforza.oussenn.com)), it syncs both ways with your account.

## Contents

- [Screenshots](#screenshots)
- [Features](#features)
- [App map](#app-map)
- [Architecture](#architecture)
- [Data model](#data-model)
- [How sync works](#how-sync-works)
- [My AI: your own AI accounts in the app](#my-ai-your-own-ai-accounts-in-the-app)
- [Project structure](#project-structure)
- [Getting started](#getting-started)
- [Privacy and security](#privacy-and-security)
- [Credits and license](#credits-and-license)

## Screenshots

All screenshots use the app's built-in sample data (the fictional applicant Alex Morgan) on a fresh install.

### Board and applications

| Startup | Board | Application | Letters & fit |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/01-splash.png" width="200" alt="Startup animation"> | <img src="docs/screenshots/02-board.png" width="200" alt="Board"> | <img src="docs/screenshots/03-application.png" width="200" alt="Application detail"> | <img src="docs/screenshots/04-application-more.png" width="200" alt="Cover letters and fit score"> |

### CVs, letters and live preview

| New application | My CVs | CV live preview | Letters |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/05-new-application.png" width="200" alt="New application"> | <img src="docs/screenshots/06-cvs.png" width="200" alt="My CVs"> | <img src="docs/screenshots/07-cv-preview.png" width="200" alt="CV editor with live preview"> | <img src="docs/screenshots/08-letters.png" width="200" alt="Cover letters"> |

### Knowledge, job search and My AI

| Letter live preview | Knowledge | Job search | My AI |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/09-letter-preview.png" width="200" alt="Letter editor with live preview"> | <img src="docs/screenshots/10-knowledge.png" width="200" alt="Knowledge base"> | <img src="docs/screenshots/11-job-search.png" width="200" alt="Job search"> | <img src="docs/screenshots/12-my-ai.png" width="200" alt="My AI with Claude, ChatGPT and Gemini"> |

### Themes

| Appearance | Sakura | Space (dark) | Terminal |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/13-appearance.png" width="200" alt="Appearance settings"> | <img src="docs/screenshots/14-theme-sakura.png" width="200" alt="Sakura theme"> | <img src="docs/screenshots/15-theme-space-dark.png" width="200" alt="Space theme, dark"> | <img src="docs/screenshots/16-theme-terminal.png" width="200" alt="Terminal theme"> |

## Features

| Area | What it does |
|---|---|
| 🗂️ **Board** | A Kanban board with the columns Saved, Draft, Applied, Interview, Offer and Rejected. Drag cards between columns, add, rename or delete columns, and search; the columns with results come first. |
| ➕ **New application** | Paste a posting link and tap **Read**. Title, company, place, description and logo are filled in for you, and the card shows on the board at once. |
| 📄 **My CVs** | A master CV plus tailored copies, in English, French and German. Ten templates (Signature, Atlantic, Mercury, Steady, Serif, Leaves, Executive, LaTeX, Scholar, Classic) with your own colour, size, photo and icons. PDF export. |
| ✉️ **Letters** | One cover letter per language for each application. Six layouts (DIN 5008, Modern, Classic, Banner, Sidebar, Signed), with your own logo and signature upload. The app keeps the version you sent. |
| 👀 **Live preview** | A drawer slides up from the bottom while you edit a CV or letter and shows the page as you type. |
| 📚 **Knowledge** | Projects, skills, experience, certifications and notes that the writers can quote, with a score for how complete your profile is. |
| 🔎 **Job search** | Your search profile: roles, places, radius, work modes, job types, German level, salary, sites to use and avoid, and CV rules. |
| 🤖 **My AI** | Use Claude, ChatGPT or Gemini with your own account inside the app. Ready-made prompts, and answers saved straight into the app. |
| 🔌 **MCP** | Your account's MCP connector link, to connect an AI agent to your Sforza data. |
| 🎨 **Look** | The themes Standard, Sakura, Terminal, Space and Your colours, each with animated scenery and its own logo. An animated light/dark switch and a startup animation. |
| 🔄 **Sync** | Imports when the app opens and every 10 minutes. Sends when the app closes, and sends a new card right away. |

## App map

```mermaid
flowchart LR
    Splash([Startup animation]) --> Tabs

    subgraph Tabs[Tab bar]
        Board[🗂️ Board]
        CVs[📄 My CVs]
        Letters[✉️ Letters]
        Knowledge[📚 Knowledge]
        Search[🔎 Job search]
    end

    Board --> Add[New application<br/>+ Read link]
    Board --> Detail[Application detail]
    Detail --> LetterEditor[Letter editor<br/>+ live preview]
    Detail --> AskAI[Ask my AI…]
    CVs --> CVEditor[CV editor<br/>+ live preview<br/>+ PDF]
    Letters --> LetterEditor

    Tabs -. toolbar .-> MyAI[🤖 My AI<br/>Claude · ChatGPT · Gemini]
    Tabs -. toolbar .-> Settings[⚙️ Settings]
    AskAI --> MyAI
    Settings --> Account[Account & sync]
    Settings --> Appearance[Themes & appearance]
    Settings --> MCP[MCP connector]
```

## Architecture

```mermaid
flowchart TB
    subgraph UI[SwiftUI views]
        V1[Board · CVs · Letters<br/>Knowledge · Job search]
        V2[My AI browser]
        V3[Settings · Account · MCP]
    end

    subgraph Data[SwiftData · on device]
        M[(JobApplication · CoverLetter<br/>ResumeDocument · BoardColumn<br/>KnowledgeBase · SearchProfile)]
    end

    subgraph Services
        Sync[SforzaSync<br/>timing & queue]
        Imp[SforzaImporter<br/>server → app]
        Exp[SforzaExport<br/>app → server]
        API[SforzaAPI<br/>URLSession client]
        Bridge[AIBridge<br/>prompts & saving]
        Reader[PostingReader<br/>Read link]
        KC[Keychain<br/>session cookie]
    end

    Server[(Sforza server<br/>REST API)]
    AI[Claude · ChatGPT · Gemini<br/>in WKWebView]

    V1 <--> M
    V3 --> Sync
    Sync --> Exp & Imp
    Exp --> API
    Imp --> API
    API <--> Server
    API -.-> KC
    Imp --> M
    Exp --> M
    V2 <--> AI
    V2 --> Bridge --> M
    V1 --> Reader --> API
```

## Data model

```mermaid
erDiagram
    JobApplication ||--o{ CoverLetter : "letters (one per language)"
    ResumeDocument |o--o{ JobApplication : "CV sent"
    ResumeDocument |o--o{ ResumeDocument : "tailored from master"
    BoardColumn ||--o{ JobApplication : "stage key"

    JobApplication {
        UUID id
        String remoteID
        String stage
        Double order
        String title
        String company
        Data logo
        String url
        Int fitScore
        Date appliedOn
        Date deadline
    }
    CoverLetter {
        String lang
        String subject
        String recipient
        String body
        Date sentAt
    }
    ResumeDocument {
        UUID id
        String remoteID
        String name
        String kind
        String template
        Data contentData
        Data photo
    }
    BoardColumn {
        String key
        String label
        Int position
    }
    KnowledgeBase {
        Data libraryData
        String notes
    }
    SearchProfile {
        String roles
        String locations
        Data signature
    }
```

Every synced item keeps the server's last JSON (`remoteJSON`) and a fingerprint of what was last synced (`syncDigest`).
The app writes its edits over that JSON, so fields the app doesn't edit are kept, and only items that really changed are sent.

## How sync works

```mermaid
sequenceDiagram
    autonumber
    participant U as You
    participant App as Sforza app
    participant DB as SwiftData
    participant S as Sforza server

    U->>App: Open the app
    App->>S: Send local changes (only edited items)
    App->>S: Download account (CVs, cards, board, library, profile)
    App->>DB: Apply in one step, keep unsent edits
    loop Every 10 minutes while open
        App->>S: Send changes, then import
    end
    U->>App: Add a card
    App->>DB: Save at once (shows on the board)
    App->>S: POST card right away
    U->>App: Close the app
    App->>S: Send what's left (background time)
```

- **Edits are never lost.** An import skips any item with changes not sent yet, so the next sync sends it.
- **Deletions** go both ways: a card deleted on the website disappears in the app, and the other way round.
- **Pictures** (logos, CV photos, signatures) are uploaded once and reused.
- **Sample data** stays on the device and is never sent to your account.

## My AI: your own AI accounts in the app

There are no API keys. You sign in to Claude, ChatGPT or Gemini in an in-app browser, and the app talks to the page.

```mermaid
flowchart LR
    A[Tap a prompt<br/>Share my profile · Find jobs<br/>Ask my AI for the fit…] --> B[App writes the request<br/>into the chat box]
    B --> C[You check it and send]
    C --> D[AI answers with a<br/>small sforza JSON block]
    D --> E{App spots the block}
    E -->|jobs| F[Cards in Saved]
    E -->|cv| G[My CVs]
    E -->|letter| H[The application's letter]
    E -->|fit| I[Fit score on the card]
    C -.-> X[Clear erases an unsent prompt]
```

If an answer isn't picked up, copy it and tap **Paste** at the bottom of My AI.

## Project structure

```
Sforza/
├── SforzaApp.swift            App entry, SwiftData container
├── ContentView.swift          Tabs, splash, sync on open/close
├── Helpers.swift              PDF rendering, keyboard dismissal, layouts
├── Models/                    SwiftData models and enums
├── Services/
│   ├── SforzaAPI.swift        Server client (session cookie, JSON, uploads)
│   ├── SforzaImporter.swift   Server → app
│   ├── SforzaExport.swift     App → server, sync fingerprints
│   ├── SforzaSync.swift       When to sync, queue, background time
│   ├── AIBridge.swift         Ready-made prompts and saving AI answers
│   ├── PostingReader.swift    Reads a posting from its link
│   └── Keychain.swift
├── Theme/                     Themes, animated scenes, splash, light/dark reveal
└── Views/
    ├── Board/                 Board, new application, detail
    ├── CVs/                   CV list and editor
    ├── Letters/               Letter list and editor
    ├── Documents/             CV/letter page rendering, preview drawer
    ├── Knowledge/             Knowledge base, job search
    ├── AI/                    My AI browser, site picker
    └── Settings/              Settings, account, MCP
```

## Getting started

**Requirements:** Xcode with the iOS 18 SDK or newer, and an iPhone 13 or newer (or a simulator) running iOS 18 or later.

```bash
git clone https://github.com/TaneemAhmed2013102/Sforza-iOS.git
cd Sforza-iOS
open Sforza.xcodeproj
```

1. Select the **Sforza** scheme and an iPhone simulator or device.
2. Set your own team under *Signing & Capabilities* if you run it on a device.
3. Build and run (⌘R).
4. On first launch, choose one of these:
   - **Sign in to Sforza** to import your account.
   - **Load sample data** to look around with a fictional applicant.
   - **Start empty**.

## Privacy and security

- Your data is stored on the device with SwiftData.
- Your password is sent once to sign in and is never stored. Only the session cookie is kept, in the Keychain.
- The AI sites run in the system web view with your own sign-in. The app sends nothing to an AI unless you tap a prompt and send it yourself.

## Credits and license

- Based on [**Sforza**](https://github.com/oussenn/sforza) by **oussenn** (MIT License). The theme artwork, sounds and app icon come from that project; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- iOS app by **Taneem Ahmed**.
