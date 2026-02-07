# TelegraphBlog

[English](README.en.md) | 简体中文

![Swift](https://img.shields.io/badge/Swift-5.0%2B-orange?logo=swift)
![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B-blue)
![Xcode](https://img.shields.io/badge/Xcode-15%2B-147EFB?logo=xcode)
![License](https://img.shields.io/badge/License-Unspecified-lightgrey)

TelegraphBlog 是一个原生 macOS 写作与发布工具，面向 [Telegraph API](https://telegra.ph/api) 进行内容管理。  
它将本地 Markdown 编辑、Telegraph 发布、文件夹同步、AI 写作辅助和文章加密整合在一个桌面应用中。

## 功能特性

- 原生 macOS 应用（SwiftUI + SwiftData）
- Markdown 编辑与实时预览（含常用格式工具栏）
- 一键发布到 Telegraph（新建/更新页面）
- 从 Telegraph 拉取并同步文章列表
- 文章分组与文件夹管理（支持拖拽排序）
- 文件夹配置页远端同步（Push/Pull）
- 图片/视频上传（Catbox）
- 文章加密（AES-256-GCM，支持锁定/解锁/解密）
- AI 写作助手（OpenAI 兼容接口，支持流式输出）
- 配置导入/导出（JSON）
- 中英文界面（`en` / `zh-Hans`）

## 界面截图

| 主工作区 | 设置页 | AI 助手 |
| --- | --- | --- |
| ![主工作区](docs/screenshots/main-workspace.png) | ![设置页](docs/screenshots/settings.png) | ![AI 助手](docs/screenshots/ai-assistant.png) |

> 当前截图为占位图，后续可替换为真实应用截图。

## 技术栈

- `Swift 5`
- `SwiftUI`
- `SwiftData`
- `CryptoKit`
- `Security / Keychain`
- `async/await`

## 环境要求

- macOS `14.0+`
- Xcode `15+`（建议使用最新稳定版）

## 快速开始

### 1) 克隆并打开项目

```bash
git clone <your-repo-url>
cd TelegraphBlog
open TelegraphBlog.xcodeproj
```

### 2) 运行应用

- 在 Xcode 中选择 Scheme: `TelegraphBlog`
- 直接 `Run`（`⌘R`）

### 3) 命令行构建（可选）

```bash
xcodebuild -project TelegraphBlog.xcodeproj -scheme TelegraphBlog -configuration Debug build
```

## 首次使用流程

1. 打开 `Settings > Account`，创建 Telegraph 账号（或填入已有信息）。
2. 打开 `Settings > AI Models`，添加默认模型（可选）。
3. 创建文章，使用 Markdown 编写内容。
4. 如需媒体，使用上传按钮插入图片/视频链接。
5. 点击 `Publish` 发布到 Telegraph。
6. 需要时可在侧边栏执行 `Sync from Telegraph` 同步远端文章。

## 数据与安全说明

- Telegraph Access Token 与 AI API Key 会写入 Keychain。
- 文章加密密钥也存储在 Keychain 中。
- 配置导出文件包含访问令牌和 API Key，请妥善保管，不要公开上传。
- 仓库已忽略构建产物与用户态文件（如 `build/`、`dist/`、`*.xcuserstate`）。

## 项目结构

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

## 已知限制

- Markdown 转换为 Telegraph Node 时仅支持常见语法子集。
- 媒体上传依赖第三方服务 Catbox，可用性受网络与服务状态影响。
- 侧边栏中 `Duplicate` 功能尚未实现。
- `telegramBotToken` 字段当前未启用（预留）。

## 版本信息

- App Version: `1.0`
- Bundle ID: `com.telegraphblog.app`
- Deployment Target: `macOS 14.0`

## License

当前仓库未附带 License 文件。  
若计划开源，建议补充 `LICENSE`（如 MIT/Apache-2.0）并在提交前确认版权声明。
