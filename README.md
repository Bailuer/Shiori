# 栞（Shiori）

iOS 原生的日语学习 App，SwiftUI + Liquid Glass，需要 iOS 26 及以上。界面是日语。
第一版只做平假名和片假名。

核心理念：不让用户选下一步学什么，由系统根据记忆状态自动出下一道题。打开 App，按「学習を始める」，剩下的交给算法。

## 学习系统

每个假名独立记录掌握程度，不按课程强制推进：

1. **出会い**：第一次认识（字形、发音、联想记忆）
2. **識別**：看假名选读音、看罗马音选假名、听音选假名
3. **想起**：看假名输入罗马音（主动回忆）
4. **読解**：读出由已学假名组成的真实单词（あさひ → 朝日）

答题速度和正误一起决定掌握程度：

| 结果 | 掌握程度 |
|---|---|
| 答错 | 未習得 |
| 答对，但很慢 | うろ覚え |
| 答对，速度一般 | 基本 |
| 答对，很快 | 習熟 |
| 多次快速答对，并通过间隔复习 | 定着 |

- 打字题不把打字时间全算进反应时间：只计首次按键前的停顿，加上超出正常打字速度的部分。
- 答错时（比如把 さ 读成 ki）会记录「さ ⇄ き」这一混淆组，之后自动出混淆专项题。答得又快又对后，这一组会慢慢解除。
- 复习间隔按速度调整：答得越快，间隔拉得越长。
- 「五十音」页是掌握度热力图，颜色越深越熟。

## 首页照片（Unsplash）

首页背景是 Unsplash 上的日本风景照。App 自带 8 张，可以离线使用。如果配置了 Unsplash API，每隔几天会自动换一批新照片：

1. 在 https://unsplash.com/oauth/applications 新建一个应用，复制 Access Key
2. `cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig`
3. 在 `Config/Secrets.xcconfig` 里填入 `UNSPLASH_ACCESS_KEY = 你的key`

`Secrets.xcconfig` 已经写进 `.gitignore`，不会被提交。照片按 Unsplash API 规范标注作者署名，并上报下载次数。

自带照片的作者：ERIC MIYAGI、Nguyen TP Hai、Yucong Cai、Vista Wei、Winged Jedi、Jase Bloor、Yu Kato、David Emrich（详见 `Nihongo/Resources/photos.json`）。

## 装到 iPhone

1. 用 Xcode 打开 `Nihongo.xcodeproj`
2. 选中 Nihongo target → Signing & Capabilities → Team 选你的 Apple ID（免费账号也可以，但每 7 天要重新装一次）
   - 如果提示 Bundle Identifier 被占用，把 `com.shuo.nihongo` 改成别的任意名字
3. 用数据线把 iPhone 连到 Mac，在 iPhone 上打开「设置 → 隐私与安全性 → 开发者模式」
4. 在 Xcode 顶部选择你的 iPhone，按 ⌘R 运行
5. 第一次打开时如果提示「未受信任的开发者」：设置 → 通用 → VPN 与设备管理 → 信任

想让发音更自然：设置 → 辅助功能 → 朗读内容 → 声音 → 日语，下载「Kyoko（增强）」或「O-ren（高级）」。下载后回到 App 会自动换成新语音。

## 结构

- `Nihongo/Resources/kana.json`：假名数据（字源、联想记忆、发音要点、例词、易混假名）
- `Nihongo/Models/StudyStore.swift`：共用的记忆系统，包括阶段、熟练度、间隔复习、混淆组和统计
- `Nihongo/Session/PracticeSession.swift`：出题引擎，决定下一道题
- `Nihongo/Models/PhotoStore.swift`：Unsplash 照片
- `Nihongo/Views/`：界面（首页、五十音热力图、ライブラリ、检索、练习）
- `Config/`：xcconfig 和 Info.plist

## 之后

单词模块会参照不背单词的思路，从字形、读音、含义三个维度记录掌握程度，和假名共用同一套记忆系统。
