# TelegraphBlog

English | [简体中文](README.md)

![Swift](https://img.shields.io/badge/Swift-5.0%2B-orange?logo=swift)
![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B-blue)
![Xcode](https://img.shields.io/badge/Xcode-15%2B-147EFB?logo=xcode)
![License](https://img.shields.io/badge/License-Unspecified-lightgrey)

TelegraphBlog is a native macOS writing and publishing app built around the [Telegraph API](https://telegra.ph/api).  
It combines local Markdown editing, Telegraph publishing, folder sync, AI writing assistance, and article encryption in one desktop workflow.

## Features

- Native macOS app (SwiftUI + SwiftData)
- Markdown editor with live preview and formatting toolbar
- One-click publish to Telegraph (create/update pages)
- Pull and sync articles from Telegraph
- Folder management with drag-and-drop ordering
- Remote folder config sync (Push/Pull)
- Image/video upload (Catbox)
- Article encryption (AES-256-GCM, lock/unlock/decrypt)
- AI writing assistant (OpenAI-compatible API, streaming output)
- User config import/export (JSON)
- Bilingual UI (`en` / `zh-Hans`)

## Screenshots

| Main Workspace | Settings | AI Assistant |
| --- | --- | --- |
| ![Main Workspace](docs/screenshots/main-workspace.png) | ![Settings](docs/screenshots/settings.png) | ![AI Assistant](docs/screenshots/ai-assistant.png) |

> Current images are placeholders and can be replaced with real app screenshots.

## Tech Stack

- `Swift 5`
- `SwiftUI`
- `SwiftData`
- `CryptoKit`
- `Security / Keychain`
- `async/await`

## Requirements

- macOS `14.0+`
- Xcode `15+` (latest stable recommended)

## Quick Start

### 1) Clone and open the project

```bash
git clone <your-repo-url>
cd TelegraphBlog
open TelegraphBlog.xcodeproj
```

### 2) Run the app

- Select scheme: `TelegraphBlog`
- Run in Xcode (`⌘R`)

### 3) Command-line build (optional)

```bash
xcodebuild -project TelegraphBlog.xcodeproj -scheme TelegraphBlog -configuration Debug build
```

## First-Time Setup

1. Go to `Settings > Account` and create your Telegraph account.
2. Go to `Settings > AI Models` and add a default model (optional).
3. Create an article and write in Markdown.
4. Upload media if needed and insert links.
5. Click `Publish` to send the page to Telegraph.
6. Use `Sync from Telegraph` in the sidebar when needed.

## Data & Security Notes

- Telegraph access tokens and AI API keys are stored in Keychain.
- Article encryption keys are also stored in Keychain.
- Exported config files include access tokens and API keys; do not share them publicly.
- Build artifacts and user-state files are ignored (e.g. `build/`, `dist/`, `*.xcuserstate`).

## Project Structure

```text
TelegraphBlog/
├── TelegraphBlogApp.swift
├── Models/
│   ├── Article.swift
│   ├── ArticleFolder.swift
│   ├── AIModelConfig.swift
│   └── AppSettings.swift
├── Services/
│   ├── TelegraphService.swift
│   ├── AIService.swift
│   ├── EncryptionService.swift
│   ├── KeychainService.swift
│   ├── ImportExportService.swift
│   ├── FolderSyncCoordinator.swift
│   └── CatboxService.swift
├── ViewModels/
├── Views/
├── Utils/
├── en.lproj/
└── zh-Hans.lproj/
```

## Known Limitations

- Markdown -> Telegraph conversion supports a practical subset of syntax.
- Media upload relies on Catbox availability/network conditions.
- `Duplicate` action exists in UI but is not implemented yet.
- `telegramBotToken` is currently reserved and unused.

## Version Info

- App Version: `1.0`
- Bundle ID: `com.telegraphblog.app`
- Deployment Target: `macOS 14.0`

## License

No LICENSE file is currently included in the repository.  
If you plan to open source the project, add a `LICENSE` file (for example MIT or Apache-2.0).
