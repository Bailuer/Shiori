# 栞（Shiori）

iOS 原生的日语学习 App，SwiftUI + Liquid Glass，需要 iOS 26 及以上。界面是日语。
目前有平假名、片假名，以及 JLPT N5 单词（702 个，中文释义）。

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

## 单词（JLPT N5）

参照不背单词的思路，每个单词分三个维度各自记录，和假名用同一套记忆系统（同样的阶段、熟练度、间隔复习和混淆组）：

| 维度 | 考什么 | 题型 |
|---|---|---|
| 意味 | 看到或听到单词，知道中文意思 | 看词选意思、看意思选词、听音选意思 |
| 読み | 看到汉字，知道怎么读 | 选读音（干扰项是同字的词和看起来像的读法，如 みず／みす）、用罗马音输入读音 |
| 字形 | 知道读音和意思，能认出正确写法 | 从形近汉字（朝／潮、大／太）或片假名变体里选出正确写法 |

- 含汉字的词才考「読み」，含汉字或片假名的词才考「字形」；纯平假名的词只考「意味」。
- 一个词的所有假名都学到「識別」以上，这个词才会开始出现。新词混在同一个队列里自动出，用户不用选；每天新词数量在设置里调（默认 10 个）。
- 同一个词的不同维度，10 分钟内不会连着考，避免刚看过答案马上又考。
- 答错时记录真实的混淆：意思选错 →「朝 ⇄ 昼」；读音打成了同字的另一个词 →「朝 ⇄ 毎朝」；写法选错 →「朝 ⇄ 潮」。之后和假名的混淆组一样自动出专项题。
- 「済」= 不背单词的「斩」：这个词已经会了，三个维度都不再安排复习。
- ライブラリ → 単語帳：每个维度的掌握分布、单词列表（学習中／苦手／未学習），点开单词看每个维度的正确率、平均反应时间、下次复习和混淆对象。

## 首页照片（Unsplash）

首页背景是 Unsplash 上的日本风景照。App 自带 8 张，可以离线使用。如果配置了 Unsplash API，每隔几天会自动换一批新照片：

1. 在 https://unsplash.com/oauth/applications 新建一个应用，复制 Access Key
2. `cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig`
3. 在 `Config/Secrets.xcconfig` 里填入 `UNSPLASH_ACCESS_KEY = 你的key`

全局背景色跟着首页照片走：从当前照片取一组柔和的颜色当所有页面的背景，再取照片里最鲜艳的颜色当强调色（比如鸟居的红、天空的蓝）。在 设定 → テーマ 里选传统色可以关掉。

`Secrets.xcconfig` 已经写进 `.gitignore`，不会被提交。照片按 Unsplash API 规范标注作者署名，并上报下载次数。

自带照片的作者：ERIC MIYAGI、Nguyen TP Hai、Yucong Cai、Vista Wei、Winged Jedi、Jase Bloor、Yu Kato、David Emrich（详见 `Shiori/Resources/photos.json`）。

## 装到 iPhone

1. 用 Xcode 打开 `Shiori.xcodeproj`
2. 选中 Shiori target → Signing & Capabilities → Team 选你的 Apple ID（免费账号也可以，但每 7 天要重新装一次）
   - 如果提示 Bundle Identifier 被占用，把 `com.shuo.shiori` 改成别的任意名字
3. 用数据线把 iPhone 连到 Mac，在 iPhone 上打开「设置 → 隐私与安全性 → 开发者模式」
4. 在 Xcode 顶部选择你的 iPhone，按 ⌘R 运行
5. 第一次打开时如果提示「未受信任的开发者」：设置 → 通用 → VPN 与设备管理 → 信任

发音不依赖手机上装了什么声音：所有假名、例词和单词都已经用 Kyoko（增强）预先录好，打包在 App 里。

## 结构

- `Shiori/Resources/kana.json`：假名数据（字源、联想记忆、发音要点、例词、易混假名）
- `Shiori/Resources/vocab_n5.json`：N5 单词（写法、读音、中文释义、词性）和形近汉字表
- `Shiori/Models/StudyStore.swift`：共用的记忆系统，包括阶段、熟练度、间隔复习、混淆组和统计
- `Shiori/Models/VocabData.swift`、`StudyStore+Vocab.swift`：单词数据和单词的记忆记录（键是 `wf:` 字形／`wr:` 読み／`wm:` 意味 + 单词 id，和假名的 `h:`／`k:` 放在同一张表里）
- `Shiori/Session/PracticeSession.swift`：出题引擎，决定下一道题（假名和单词混在一起）
- `Shiori/Session/VocabExercises.swift`：单词题的选项和干扰项
- `Shiori/Models/PhotoStore.swift`：Unsplash 照片
- `Shiori/Resources/Speech/`：预录的发音（`speech.json` 是文字到音频文件的对照表）。改了 kana.json 或单词表后，在 Mac 上装好日语增强语音（系统设置 → 辅助功能 → 朗读内容 → 系统声音 → 管理声音），运行 `python3 tools/make_speech_audio.py` 重新生成。没录到的文字会退回手机自带的语音。这些音频用苹果系统声音生成，只适合个人使用；要上架 App Store 需要换成可商用的声音
- `Shiori/Models/Speaker.swift`：播放发音，可以调速
- `Shiori/Views/`：界面（首页、五十音热力图、ライブラリ、単語帳、检索、练习）
- `Config/`：xcconfig 和 Info.plist

## 之后

- 单词例句
- N4 及以上的单词书
