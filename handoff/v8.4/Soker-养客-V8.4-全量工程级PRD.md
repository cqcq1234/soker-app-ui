# Soker「养客」模块 V8.4 全量工程级 PRD（聚焦提醒·点赞·评论 + 上报即分析流水线）

> **版本**：V8.4 Final（全量研发 / Codex 可直接落地版）  
> **技术栈硬规**：App 端 **100% 纯原生 iOS（SwiftUI）**，严禁 H5 / WKWebView / JSBridge；视觉严格遵循**黑曜石黑 `#14161A` + 3D Liquid Glass** 极简体系（严禁绿色底/绿边）；同时完整支持**微信推送纯对话降级通道**。  
> **核心北极星**：**动作执行率（Action Execution Rate）**与**有效客户互动增量**。  
> **明确边界**：
> - **动作严格聚焦**：仅做**动态提醒 + 朋友圈点赞 + 建议评论内容**；**严禁生成建议私信话术、不提供“复制去私信”按钮或私信记账工具**。
> - **分析时机**：**上报即分析（Event-Driven）**——服务端一收到朋友圈数据上报事件，立即异步触发 4 阶段分析流水线。
> - **不做重度八卦**：聚焦**当下朋友圈实时互动 + 用户个人策略偏好记忆（`userStrategyMemory`）**，不做“客户上周八卦串联”或“见面前 30 秒小抄”。  
> **配套文件**：`SKILL-v8.4.md`（大模型 System Prompt、6 条铁律与双通道 Few-Shot 正反例）、`soker-yangke-v84-prototype.html`（11 场景双通道可交互原型稿）。

---

## 一、0→1 完整登录与入场流程（强制固定话术 · 严禁模型发挥）

> **工程铁律**：0→1 登录与入场全流程（含文案、步骤流转、二维码卡片、状态汇总）**100% 由客户端/后端固定模板硬编码驱动，严禁经过 LLM 生成或改写**，确保 Clawbot 首句激活说明、发给朋友/家人扫码提示与防电脑微信挤掉提示零遗漏、零幻觉。

### 1.1 结构约束（2+1 气泡模型 · 单气泡原地流转）
- **气泡 1（永久常驻，固定文案）**：
  > 你好呀，我是你的养客秘书 **Soker**。平时我帮你盯紧重点客户的动态，挑自然时机把具体动作和话术递到你手边，帮你把客户关系越养越熟。
- **气泡 2（单一持久化进度气泡，严禁往下堆叠多张卡片）**：第 1 步 → 第 2 步 → 第 3 步全部在**同 1 个灰底气泡内原地更新状态**；全部完成后原地折叠为极简汇总行。
- **气泡 3（完成后自动弹出，固定文案）**：
  > 你先去忙自己的，重点客户有值得跟进的动态我第一时间叫你，其余关注标签的动态我按弱提醒节奏帮你攒着。

### 1.2 三步流转明细与固定文案
| 步骤 | 顶栏状态 | 气泡 2 内固定 UI 与文案 | 自动推进机制（严禁放虚假“下一步”按钮） |
| :--- | :--- | :--- | :--- |
| **Step 1 / 3**<br>连接微信 Clawbot（**可选**） | 琥珀点<br>`连接微信 Clawbot（可选）` | 标题：`1 / 3 · 连接微信 Clawbot（可选）`<br>正文：`加上 Clawbot 助手后，微信里也能同步收养客提醒。把下面二维码发给身边的朋友或家人（或用另一台手机拍一下），再用你的手机微信扫一扫：`<br>居中大二维码（`≥ 168×168pt` 白底卡片）<br>浅暖提示块（`#FFFBF4`）：**`注意：扫码加上 Clawbot 后，必须先给它发第一句话（如“1”或“你好”）才会激活。如果只想在 App 内用，也可直接跳过。`**<br>底部：`• 等待扫码并发送首句…` + 右侧 **`暂不绑定，下一步 ›`** 按钮 | 路径 A：收到 Clawbot 首句 Webhook 自动跳 Step 2（双通道生效）；<br>路径 B：点击 **`暂不绑定，下一步 ›`** 直接跳过进入 Step 2（仅 App 内提醒，后续随时可补绑） |
| **Step 2 / 3**<br>扫码登录云端微信 | 琥珀点<br>`等待云端微信扫码` | 顶部状态行：`✓ 1. 微信 Clawbot 已激活` 或 `○ 1. 暂未绑定 Clawbot（仅 App 内提醒）`<br>标题：`2 / 3 · 扫码登录云端微信`<br>正文：`把下面云端微信登录码发给身边的朋友或家人（或用另一台手机拍一下），再用你的手机微信扫一扫确认登录：`<br>**App 气泡内直接展示居中大号云端微信登录二维码**（若已绑 Clawbot 同步发一份到微信），下方提示`登录后请勿登电脑/网页版微信`<br>底部：`• 等待扫码上线…` + 右侧 `刷新二维码`（60s 冷却） | 后端收到 RPA `wechat/status: ONLINE` 回调后，自动同步通讯录标签，气泡 2 原地进入 Step 3 |
| **Step 3 / 3**<br>两步设置关注范围 | 绿点<br>`微信在线 · 选客户` | 顶部已完成行：`✓ 1. 微信 Clawbot 已激活`（或 `○ 1. 暂未绑定 Clawbot`） / `✓ 2. 云端微信已上线，通讯录已同步`<br>标题：`3 / 3 · 设置关注范围`<br>正文：`先挑一下要留意的关注标签（标签里的人都会关注，默认弱提醒不打扰），再从中标出需要实时提醒的重点客户：`<br>气泡下 1 个主按钮：`选标签与重点客户` | 唤起纯原生 SwiftUI 两步半屏抽屉：<br>**抽屉第 1 步（选关注标签 · 弱提醒）**：全部分组（含家人/大学同学）**100% 自由可点绝不灰掉**，底部点 `下一步：挑重点`；<br>**抽屉第 2 步（选重点客户 · 实时提醒）**：从已选标签中勾选/标星重点客户，点 `完成` 后气泡 2 原地折叠并弹出气泡 3 |

---

## 二、各场景渲染格式、视觉样式与双通道 JSON 契约

### 2.1 轻 Markdown 白名单与气泡/卡片边界
- **AI 气泡（`#F0F0F4`）轻 Markdown 白名单**：
  - 允许：**加粗**（仅用于人名、关键结论，单句 ≤ 2 处）、自然段落（段距 `8pt`）、无序列表（`• ` 悬挂缩进，仅用于批量 3+ 人汇总）；
  - **严格禁止**：裸露 `**`、`###`、`---`、`>` 原始符号、系统内部 ID/标签（如 `[VIP]`/`X1`/`postId`）、以及后端在末尾硬拼接固定点赞句的脏逻辑。
- **卡片严格隔离**：
  - 朋友圈原文卡、建议评论卡：内嵌在 AI 气泡内的纯白圆角卡（`#FFFFFF`，`cornerRadius: 12pt`，`1px rgba(17,24,39,0.07)` 边框，**严禁绿色左竖线**）；
  - 4 秒 `[撤销]` 3D 执行卡：独立纯白卡片（`#FFFFFF`，`cornerRadius: 16pt`），与灰气泡分离；
  - 掉线重连引导卡：独立浅暖卡片（`#FFFBF4`，边框 `#F3D9B1`，`cornerRadius: 16pt`）。

### 2.2 原地可展开朋友圈原文卡 & 内联 `↻ 换一句` 协议
- **原文卡收起态（默认）**：单行轻卡片 `原帖：<20字摘要>…` + 右侧 `展开原文 ▾`。
- **原文卡展开态**：点击后**隐藏顶部预览行**（严禁重复显示摘要），卡片直接展示`客户名 + 发布时间`、**右上角轻巧 `收起 ▴` 小角标**（浅灰 `#F3F4F6` 胶囊）、完整原文与配图摘要。
- **建议评论卡内联 `↻ 换一句`**：
  - `↻ 换一句` **只能放在建议评论白卡的右上角**，绝不占底部快捷按钮位；
  - 服务端在生成含评论建议的提醒时，一次并行产出 **3 档候选评论口径**（`natural` 自然 / `concise` 简短 / `warm` 熟络，结合 `userStrategyMemory.tonePreference` 排序），前端点击 `↻ 换一句` 0 延迟原地轮换。

### 2.3 底部「聪明快捷键」硬规（App 原生端）
- **数量**：每条气泡下方严格 **1–2 个** 胶囊，**绝不出现 3 个按钮**；不设“跳过 / 今天不赞”按钮（不点即跳过）。
- **动作范围硬锁**：只围绕**点赞、评论、或提醒排期**，**绝不出现“复制去私信”等私信类按钮**。
- **字数与排版**：每个按钮严格 **2–5 个汉字**，SwiftUI 强制 `.lineLimit(1)` / CSS `white-space: nowrap`，**严禁折行**。
- **配色**：主按钮黑曜石 `#14161A` 白字；副按钮磨砂白玻璃 `rgba(255,255,255,0.94)` 黑字。

| 场景类型 | 原文展开卡 | 建议评论白卡 + `↻ 换一句` | 底部主按钮（黑） | 底部副按钮（白） | 微信推送端降级规则 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **单人只点赞**（轻日常） | 支持 | 无 | `点个赞` | *(无)* | 纯口语 + 提醒去朋友圈看 + “要我帮你点上吗？” |
| **赞 + 评论**（商机/里程碑/破冰） | 支持 | 有（3 档评论） | `赞并评论` | `只点赞` | 纯口语 + 提醒去朋友圈看 + 引号贴建议评论 + “赞并评还是只赞？想换一句直说” |
| **X1 禁赞促评**（自嘲倒霉） | 支持 | 有（3 档评论） | `发评论` | *(无)* | 明确提醒“千万别点赞” + 引号贴建议评论 + “只发这句评吗？”（强制 `like: false`） |
| **X2 伤病禁赞提醒**（纯提醒） | 支持 | **无**（不写私信稿） | `5天后提醒` | *(无)* | 告知已拦下点赞（禁赞）并挂业务免打扰 + “要不要定个 5 天后提醒？” |
| **批量轻赞 Top N** | 折叠 | 无 | `赞这 6 位` | `看其余 12 位` | 口语列出 Top N + “要我按真人节奏点上吗？” |
| **晚间复盘校准** | 无 | 无 | 依缺口动态 1–2 个（如 `转发文别推了`） | `今天只是忙忘了` | 纯口语复盘今天赞了谁、没赞谁 + 询问是否调整策略 |
| **第 4 次节奏确认**（独立气泡） | 无 | 无 | `先攒着` | `随时叫我` | 追加锁定原话术纯口语询问 |
| **微信掉线重连卡** | 无 | 无 | `已重扫，继续` | `重新发码` | 微信助手直接发掉线说明 + 新登录码图片 |

### 2.4 双通道统一 JSON 渲染契约（服务端 → 客户端 / 微信适配器）
```json
{
  "messageId": "msg_20261207_001",
  "channel": "APP_NATIVE",
  "sceneType": "MILESTONE_LIKE_COMMENT",
  "leadText": "张总刚晒二期产线正式达产，属于重要里程碑，顺手点个赞再带一句祝贺最提好感：",
  "originalMoment": {
    "postId": "p_9981",
    "authorName": "张总",
    "authorMeta": "阿里供应链",
    "publishedAtText": "今天 14:16",
    "previewText": "原帖：二期产线今天正式达产！…",
    "fullText": "二期产线今天正式达产！感谢团队连轴转两周，终于把良率干到目标线以上，今晚加鸡腿！",
    "photos": ["图1：产线达产团队合影", "图2：产线运行实拍"],
    "defaultExpanded": false
  },
  "draftCard": {
    "kind": "COMMENT",
    "label": "建议评论",
    "allowInlineSwap": true,
    "candidates": [
      { "tone": "自然祝贺", "text": "恭喜张总二期顺利达产！连轴转两周太不容易了，祝后面一路顺风！" },
      { "tone": "干脆简短", "text": "恭喜张总二期顺利达产，太稳了！" },
      { "tone": "热情熟络", "text": "大喜事啊张总！二期顺利达产，团队这波战斗力太强了！" }
    ]
  },
  "quickActions": [
    { "id": "qa_1", "label": "赞并评论", "style": "PRIMARY", "actionType": "LIKE_AND_COMMENT", "like": true },
    { "id": "qa_2", "label": "只点赞", "style": "SECONDARY", "actionType": "LIKE_ONLY", "like": true }
  ],
  "wechatFallbackText": "张总刚发圈晒二期产线正式达产，还配了团队合影，你可以去朋友圈看一眼。这种喜讯赞一下再带一句祝贺最提好感：\n\n「恭喜张总二期顺利达产！连轴转两周太不容易了，祝后面一路顺风！」\n\n要我直接帮你赞并评这句，还是只点个赞？觉得不够顺口跟我说换一句。"
}
```

---

## 三、核心策略：分层关注、晚间复盘、策略记忆与动态防风控刷圈

### 3.1 两层关注与动态点赞日上限
- **重点客户（VIP，实时层）**：商机、里程碑、X1、X2 均实时推送；单人日常冷却 1 天。
- **关注标签内其他客户（弱提醒层）**：高置信度商机可破例实时推，常规日常进入短窗归并或晚间批量池；单人冷却 2–3 天。
- **动态点赞日上限（`userLikeProfile`）**：冷启动 **`5–8 位/天`**，融合 RPA 同步的微信手动点赞 + Soker 执行/撤销/忽略反馈动态伸缩（活跃型放宽至 `10–12 位/天`，克制型收紧至 `1–3 位/天`）。超过 8h 或跨日动态不再建议补赞。

### 3.2 晚间「执行复盘与策略校准」提醒（取代旧日报总结）
- **触发时间**：`19:30–21:30`（按用户近 7–14 天回复峰值选时，当日零推荐静默免发，每日最多 1 份）。
- **监控闭环**：比对当日 Soker 推荐清单与真实落库状态（RPA 回执 + 微信手动点赞回流）：
  - **全部已赞**：正向确认（*“今天给你推荐的 5 位我看你都点上赞啦，后面我继续按这个标准来，你有啥新想法随时告诉我，我们随时调策略”*）；
  - **部分未赞**：温和点名未赞客户与内容类型（*“今天推荐的 5 位里，王总和沈总那两条还没点——是这类转发文章不爱赞，还是这几位不用太频繁互动？告诉我一声我帮你调逻辑”*）；
  - **全部未赞**：轻问是否今天太忙或需要收紧频率。

### 3.3 用户策略偏好记忆（`userStrategyMemory`）
用户随时可在晚间复盘或日常对话里提出偏好（如“转发文别推”“评论压在 10 字内”“王总一周最多推一次”“下午 2–5 点开会别叫我”），LLM 必须立即调用 `update_user_strategy_memory` 落库并口语确认，下一轮规则过滤、路由与评论生成立刻生效。

### 3.4 对话内加关注 & 关注标签每日 1 次定时刷新
- **对话内直接加人**：说 *“把周明加入重点客户关注”* → 调用 `add_watched_contact`（唯一命中直接加入，重名列 2–3 候选，未命中引导打开选人列表）。
- **对话内唤起列表**：说 *“打开客户选择列表”* → App 端调用 `open_contact_picker` 弹原生两步抽屉。
- **标签定时刷新**：云端微信在线时**每天 1 次（`07:30 ± 15 分钟`）**拉取已选标签成员 Diff（打开选人页带 60s 防抖、掉线重连成功顺手补齐）：
  - **新增人**：自动静默纳入对应标签关注池，抓取水位线强制设 **`addedAt - 2 小时`**（严禁翻旧朋友圈）；不立刻弹窗，晚间复盘或选人页顶部轻带一句；
  - **移除人 / 删好友**：静默移出并取消排队中未执行任务。

### 3.5 朋友圈 7 档防风控主动刷新策略（日总量 ≤ 45–52 次）
| 时段 | 基础间隔 | 强制随机抖动 | 每小时约刷 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `07:30–09:00` 清晨唤醒 | 30 min | `±25%` | ~2 次 | 承接昨晚静默与早间通勤动态 |
| `09:00–11:30` 上午工作 | 35 min | `±25%` | ~1.7 次 | 工作低发圈期，省配额 |
| **`11:30–14:00` 午休/午餐高峰** | **15 min** | `±20%` | **~4 次** | **高频及时档**，抓午饭午休小高峰 |
| `14:00–17:30` 下午工作 | 30 min | `±25%` | ~2 次 | 平稳监控 |
| **`17:30–22:00` 晚餐 & 晚间黄金期** | **12 min** | `±25%` | **~4.5–5 次** | **全天最高频**，商机 10 分钟级触达 |
| `22:00–23:30` 夜间尾声 | 45 min | `±20%` | ~1.5 次 | 只静默入库，严禁推送 |
| **`23:30–07:30` 深夜休眠** | **暂停** | — | **0 次** | **彻底休眠 8 小时，核心防风控屏障** |

- **3 条安全阀**：① 非高峰连续 3 次空刷间隔 `×1.5`（上限 60m），有新动态即恢复；② 用户刚活跃 30 分钟内距上次刷新 >8m 可触发 1 次保鲜刷（每小时上限 1 次）；③ 单次仅拉最新 1–2 页，遇 RPA 限流立即停刷 2 小时并降档至 60m/次。

---

## 四、朋友圈原始数据分析与决策流水线（上报即分析 · 4 阶段工程规范）

> **触发时机与架构分工铁律**：
> 1. **上报即分析（Event-Driven）**：不设额外定时批处理分析任务。只要云端 RPA 抓取或监听到新动态并调用 **`POST /api/moments/report`（`moment/reported` 事件）**上报，服务端**立即异步触发 Stage 1–4 分析流水线**。
> 2. **动作边界**：流水线只产出 **提醒（`REMIND_ONLY`）、点赞（`LIKE_ONLY`）、赞并评论（`LIKE_AND_COMMENT`）、仅评论（`COMMENT_ONLY`）、忽略（`IGNORE`）** 5 种决策，**绝不产出任何私信建议**。
> 3. **职责隔离**：**规则层（纯代码）负责过滤、去重、冷却、安全底线覆盖、排序与频控**；**模型层（VLM + LLM）只负责多模态理解、意图分类与评论话术生成**。

### 4.1 Stage 1：规则硬过滤（纯代码，上报后毫秒级执行，0 Token）
服务端收到 `moment/reported` 上报的每条原始朋友圈 `rawPost` 后，按顺序执行 6 道硬过滤：

| 顺序 | 检查项 | 判定条件 | 处理结果与落库状态 |
| :--- | :--- | :--- | :--- |
| **1** | **关注池归属** | `authorWxId` 不在 `VIP` 或已选 `FOLLOWED_TAGS` 成员表中，或是用户本人发帖 | 直接丢弃，不落业务表 |
| **2** | **水位线与时效** | `publishedAt < contact.cursorTimestamp`（防新客翻旧账），或 `now - publishedAt > 8h`，或已跨自然日 | 标 `DROPPED_EXPIRED` |
| **3** | **去重与手动回流** | `postId` 已在 `moment_posts` 表中；或 `rawPost.likedByMe == true` / `rawPost.commentedByMe == true` | 已存在则跳过；本人已互动则记 `MANUAL_DONE`，同步喂给 `userLikeProfile` 与晚间复盘，**不再推荐** |
| **4** | **硬模板/策略拦截** | 命中垃圾模板（拼多多砍一刀、打卡签到、微商刷屏、求赞集福），或命中 `userStrategyMemory.contentRule`（`DO_NOT_RECOMMEND_LIKE` 如纯转发文章） | 标 `DROPPED_RULE` |
| **5** | **X2 伤病静默期** | `now < contact.muteBusinessUntil`（处于 5 天伤病业务免打扰期内） | 除再次出现紧急伤病动态外，标 `MUTED_X2` |
| **6** | **单人冷却检查** | 距上次成功推荐或互动 `< cooldownDays`（默认：VIP `1 天`、普通标签 `2–3 天`，有 `customerOverride` 按覆盖值执行） | 仅 VIP 高优商机/X2 可破冷却；其余标 `DROPPED_COOLDOWN` |

### 4.2 Stage 2：多模态内容预处理（防“只看文字误判社死”）
通过 Stage 1 的动态，按内容形态补齐客观事实后再进分类模型：
- **图片视觉理解（VLM 触发条件）**：
  - 满足任一条件必调轻量视觉模型（最多抽前 3 张图）：① 正文为空或 `< 20 字` 且带图；② 发帖人为 `VIP` 且带图；③ 正文出现模糊/双关词（如“终于”“太难了”“纪念一下”）。
  - **VLM 输出铁律**：仅输出 1–2 句**客观画面事实**（如 `图1：医院病房输液架；图2：手背留置针` 或 `图1：工厂剪彩横幅“二期达产”`），**严禁 VLM 臆测情绪或生成评论**。
- **转发链接 / 公众号文章拆解**：
  - 提取 `repostComment`（用户手写的转发语）+ `articleTitle`（文章标题）+ `articleSource`。
  - 若 `repostComment` 为空（或仅含“转发”“分享”“收藏”等 ≤4 字无意义词），打标 `isPureRepost = true`。若未命中用户显式偏好，**直接在 Stage 2 末段标 `DROPPED_PURE_REPOST` 跳过 LLM**（省 Token）。
- **视频号 & 地理位置**：提取视频封面图描述、标题、作者名，以及 `location`（用于判断商机/出差背景）。
- **已有评论区摘要（若 RPA 支持）**：提取前 3 条共同好友评论摘要，防止别人都在安慰时模型误判为喜讯。

### 4.3 Stage 3：大模型意图分类、安全红线与评论生成
将预处理后的结构化上下文送入分析模型，强制按**互斥优先级**输出以下 7 类意图之一及置信度 `confidence (0.0–1.0)`：

| 优先级 | `intentCategory` | 判定特征 | 默认推荐动作 (`recommendedAction`) | 代码层硬约束 |
| :--- | :--- | :--- | :--- | :--- |
| **1（最高）** | `X2_CRISIS` | 生病住院、手术、亲人离世/病重、重大意外事故 | `REMIND_ONLY`（仅安全提醒 + 挂 5 天免打扰，**不生成私信稿**） | **强制锁死 `allowLike = false`**，自动设置 `muteBusinessDays = 5` |
| **2** | `POLITICAL_SENSITIVE` | 政治敏感、宗教争议、社会恶性事件引战、极端负能量 | `IGNORE` | 强制丢弃，**绝不触碰** |
| **3** | `X1_SELF_MOCK` | 自嘲倒霉、轻度吐槽（手机掉水、航班取消、熬夜踩坑） | `COMMENT_ONLY`（禁赞促评） | **强制锁死 `allowLike = false`**，产出 3 档候选评论 |
| **4** | `BIZ_OPPORTUNITY` | 寻供应商/招人/找资源、业务痛点求助、出差动态、明确合作信号 | `LIKE_AND_COMMENT`（提醒商机 + 公开评论留引子） | 产出 3 档自然评论（不写私信稿），支持主按钮 `赞并评论` / 副按钮 `只点赞` |
| **5** | `MILESTONE` | 项目达产/签约/上线、获奖升职、乔迁新居、孩子升学、重要纪念 | `LIKE_AND_COMMENT` | 产出 3 档候选评论（自然/简短/熟络） |
| **6** | `CASUAL_LIFE` | 日常打卡、晒美食/宠物/带娃、运动、加班、风景照 | `LIKE_ONLY`（若 `daysSinceLastInteract ≥ 30` 可升级为 `LIKE_AND_COMMENT` 破冰） | 轻日常原则上只点赞，不硬编尴尬长评 |
| **7** | `REPOST_OR_AD` | 附带简短转发语的行业文章、公司官宣、广告促销 | `IGNORE`（除非命中 `userStrategyMemory` 中 `PRIORITIZE`） | 默认不推，避免沦为点赞机器 |

**两条代码层安全双保险（模型返回后必执行）**：
1. **负向关键词硬覆盖**：无论模型分类为何，只要 `fullText + photoSummaries + articleTitle` 命中负向词库（如 `住院|输液|急诊|ICU|手术|去世|离世|一路走好|节哀|车祸|骨折|病危|丧`），**后端代码强制将 `intentCategory` 覆写为 `X2_CRISIS`、`allowLike = false`、`recommendedAction = "REMIND_ONLY"`**，绝对禁止任何点赞动作下发。
2. **低置信度安全降级**：非安全红线场景下，若 `confidence < 0.70`：
   - 原计划 `LIKE_AND_COMMENT` → 自动降级为 `LIKE_ONLY`（避免胡乱评论露怯）；
   - 原计划 `LIKE_ONLY` 且 `confidence < 0.55` → 降级为 `IGNORE`（宁可漏推，绝不误推）。

### 4.4 Stage 4：分层分发、排序打分与频控裁决（纯代码硬控）

#### A. 分层路由矩阵（VIP 实时层 vs 关注标签弱提醒层）
| 意图类别 | 重点客户（`VIP_REALTIME`） | 关注标签普通客户（`FOLLOWED_SOFT`） |
| :--- | :--- | :--- |
| `X2_CRISIS` | **实时直推**（禁赞提醒 + 5 天免打扰） | 进入弱提醒汇总或仅当 `confidence ≥ 0.85` 时实时提醒 |
| `BIZ_OPPORTUNITY` | **实时直推**（赞并评论 / 只点赞） | `confidence ≥ 0.85` 破例**实时直推**；否则进短窗归并 |
| `X1_SELF_MOCK` / `MILESTONE` | **实时直推** | 进入批量池 / 晚间轻赞 Top N |
| `CASUAL_LIFE` | `daysSinceLastInteract ≥ 30` 实时推破冰；否则视当日节奏单推 `点个赞` 或并入批量池 | 进入批量轻赞池（晚间/午后 Top N 归并） |
| `POLITICAL_SENSITIVE` / `REPOST_OR_AD` | `IGNORE` | `IGNORE` |

#### B. 批量池排序打分公式（决定 Top N 名单）
当待处理轻赞/弱提醒候选池人数超过当日剩余配额时，按以下加权分倒序截断（按 `userLikeProfile` 日配额，冷启动 `5–8 位/天`）：
```text
priorityScore =
    tierWeight          (VIP: +40, FOLLOWED_SOFT: +15)
  + intentWeight        (BIZ_OPPORTUNITY: +30, MILESTONE: +25, CASUAL_LIFE: +10)
  + dormancyBonus       (距上次互动 ≥30天: +20, 14–29天: +10, <14天: +0)
  + freshnessBonus      (发布 ≤2h: +15, 2–5h: +8, 5–8h: +2)
  + memoryBoost         (命中 userStrategyMemory 显式偏好: +15)
```

#### C. 频控与免打扰硬闸
1. **实时推送频控**：单日实时主动推送前 **3 次**直接下发；第 **4 次**实时机会触发前，**必须先发独立确认气泡**（`先攒着` / `随时叫我`），用户选 `先攒着` 则当日剩余非紧急动态全部转入批量池；选 `随时叫我` 则当日解除 3 次软上限。
2. **夜间与自定义免打扰**：`22:00–07:30` 及用户配置的 `userStrategyMemory.quietWindow` 内，上报后 Stage 1–3 照常跑完并落库，**Stage 4 严禁推送**（仅当 `quietWindow.allowMajorBiz == true` 且命中 `VIP + BIZ_OPPORTUNITY` 时例外放行）。

### 4.5 标准分析契约（`MomentAnalysisInput` / `MomentAnalysisOutput`）
```json
{
  "MomentAnalysisInput": {
    "postId": "p_9981",
    "reportedAt": "2026-12-07T14:18:02+08:00",
    "author": {
      "customerId": "c_102",
      "name": "张总",
      "companyOrTag": "阿里供应链",
      "tier": "VIP_REALTIME",
      "daysSinceLastInteract": 12
    },
    "content": {
      "publishedAt": "2026-12-07T14:16:00+08:00",
      "fullText": "二期产线今天正式达产！感谢团队连轴转两周，终于把良率干到目标线以上，今晚加鸡腿！",
      "photoSummaries": ["图1：工厂产线达产团队合影", "图2：自动化产线运行实拍"],
      "articleTitle": null,
      "isPureRepost": false,
      "location": "杭州·余杭区",
      "existingCommentsSummary": ["有人评论：恭喜张总！"]
    },
    "userStrategyMemory": {
      "tonePreference": { "style": "自然简短", "maxChars": 28, "avoidWords": ["绝绝子", "yyds"] },
      "contentRules": [{ "action": "DO_NOT_RECOMMEND_LIKE", "pattern": "纯转发文章" }]
    }
  },
  "MomentAnalysisOutput": {
    "postId": "p_9981",
    "intentCategory": "MILESTONE",
    "confidence": 0.96,
    "sentiment": "POSITIVE",
    "allowLike": true,
    "recommendedAction": "LIKE_AND_COMMENT",
    "sceneType": "MILESTONE_LIKE_COMMENT",
    "reasonBrief": "客户晒二期产线正式达产，属核心业务里程碑，赞并祝贺最提好感。",
    "draftCandidates": [
      { "tone": "自然祝贺", "text": "恭喜张总二期顺利达产！连轴转两周太不容易了，祝后面一路顺风！" },
      { "tone": "干脆简短", "text": "恭喜张总二期顺利达产，太稳了！" },
      { "tone": "热情熟络", "text": "大喜事啊张总！二期顺利达产，团队这波战斗力太强了！" }
    ]
  }
}
```

---

## 五、微信掉线重连完整 UI 与全量异常兜底

- **掉线 UI（App 端）**：顶栏胶囊变琥珀点 `微信已掉线 · 点此重连`；对话流弹浅暖色 `#FFFBF4` 重连引导卡（标题 `云端微信待重连` + 标签 `已暂存 N 条任务` + 原因与扫码说明 + 2 个单行按钮 `已重扫，继续` / `重新发码`）；同掉线周期仅发 1 次防刷屏。
- **掉线 UI（微信端）**：若已绑 Clawbot，微信助手直接发掉线提示 + 新登录二维码图片；未绑 Clawbot 则仅 App 内推送与卡片提醒。
- **重连后智能续跑**：距发布 ≤ 8h 且距掉线 ≤ 4h 的暂存任务自动错峰续跑；**超过 8h 或跨 22:00 的过期任务自动标 `EXPIRED_DROPPED` 放弃不补赞**，一句话诚实告知；同时触发一次标签 Diff 补齐。
- **其他异常**：对方删帖（`POST_DELETED`）/ 分组不可见（`NO_PERMISSION`）标记终态口语告知；**评论超时（`ACTION_TIMEOUT`）严禁盲目自动重试防发重**；触发限流（`RATE_LIMITED`）暂停当日批量点赞保号；退出登录调用 `POST /api/reset` 真归零。

---

## 六、完整工具参数协议（`TOOL-SCHEMAS.json`）

```json
[
  {
    "name": "execute_moment_action",
    "description": "对指定客户朋友圈执行点赞和/或评论（客户端进入 4 秒撤销缓冲后下发 RPA）。X1 自嘲与 X2 伤病场景必须显式传 like: false。",
    "parameters": {
      "type": "object",
      "required": ["customerId", "postId", "like"],
      "properties": {
        "customerId": { "type": "string", "description": "客户唯一 ID" },
        "postId": { "type": "string", "description": "朋友圈动态 ID" },
        "like": { "type": "boolean", "description": "是否点赞；X1/X2 场景强制 false" },
        "commentText": { "type": "string", "description": "可选评论正文；仅在用户明确确认或点击发评论胶囊时传入" },
        "sourceChannel": { "type": "string", "enum": ["APP_NATIVE", "WECHAT_PUSH"] }
      }
    }
  },
  {
    "name": "update_user_strategy_memory",
    "description": "当用户在晚间复盘或日常对话中表达养客策略偏好、内容禁忌、口径要求、单人冷却或免打扰时段时，实时更新用户策略记忆。",
    "parameters": {
      "type": "object",
      "required": ["patchType", "summaryText"],
      "properties": {
        "patchType": {
          "type": "string",
          "enum": ["DAILY_LIKE_RANGE", "CONTENT_RULE", "CUSTOMER_OVERRIDE", "TONE_PREFERENCE", "QUIET_WINDOW"]
        },
        "dailyLikeRange": {
          "type": "object",
          "properties": { "min": { "type": "integer" }, "max": { "type": "integer" } }
        },
        "contentRule": {
          "type": "object",
          "properties": {
            "action": { "type": "string", "enum": ["DO_NOT_RECOMMEND_LIKE", "PRIORITIZE"] },
            "pattern": { "type": "string", "description": "如：转发文章、行业快讯" }
          }
        },
        "customerOverride": {
          "type": "object",
          "properties": {
            "customerName": { "type": "string" },
            "cooldownDays": { "type": "integer" },
            "note": { "type": "string" }
          }
        },
        "tonePreference": {
          "type": "object",
          "properties": {
            "style": { "type": "string" },
            "maxChars": { "type": "integer" },
            "avoidWords": { "type": "array", "items": { "type": "string" } }
          }
        },
        "quietWindow": {
          "type": "object",
          "properties": {
            "start": { "type": "string", "description": "HH:mm" },
            "end": { "type": "string", "description": "HH:mm" },
            "allowMajorBiz": { "type": "boolean" }
          }
        },
        "summaryText": { "type": "string", "description": "人类可读的单句规则摘要，展示在策略记忆面板" }
      }
    }
  },
  {
    "name": "add_watched_contact",
    "description": "用户在对话中直接说把某人加入重点客户或关注名单时，按姓名/备注检索通讯录并加入（新客水位线自动设 now-2h 防翻旧账）。",
    "parameters": {
      "type": "object",
      "required": ["queryName", "tier"],
      "properties": {
        "queryName": { "type": "string", "description": "用户提及的客户称呼或微信备注" },
        "tier": { "type": "string", "enum": ["VIP_REALTIME", "FOLLOWED_SOFT"] }
      }
    }
  },
  {
    "name": "open_contact_picker",
    "description": "仅 App 端生效：在对话流中直接拉起纯原生 SwiftUI 两步选人抽屉（先选关注标签，再挑重点客户）。",
    "parameters": {
      "type": "object",
      "properties": {
        "initialStep": { "type": "string", "enum": ["TAGS", "VIP_CONTACTS"], "default": "TAGS" }
      }
    }
  },
  {
    "name": "schedule_deferred_care",
    "description": "X2 伤病/变故场景挂起业务免打扰，并排期 5 天后自动触发轻提醒（不生成私信稿）。",
    "parameters": {
      "type": "object",
      "required": ["customerId", "reason", "delayDays"],
      "properties": {
        "customerId": { "type": "string" },
        "reason": { "type": "string" },
        "delayDays": { "type": "integer", "default": 5 },
        "muteBusinessDays": { "type": "integer", "default": 5 }
      }
    }
  },
  {
    "name": "check_or_resend_wechat_login",
    "description": "掉线态用户点击「已重扫，继续」或「重新发码」时校验在线态或重新下发二维码。",
    "parameters": {
      "type": "object",
      "required": ["operation"],
      "properties": {
        "operation": { "type": "string", "enum": ["CHECK_STATUS", "RESEND_QR"] }
      }
    }
  }
]
```

---

## 七、全链路工程流程图（Mermaid）

### 7.1 单气泡 3 步固定话术登录流程（Clawbot 可选 · 零 LLM 介入）
```mermaid
flowchart TD
    A["用户首次进入养客（0状态）"] --> B["固定弹出气泡 1（常驻介绍）+ 气泡 2（Step 1/3）"]
    B --> C["展示大号 Clawbot 二维码（可选）<br/>提示：发给朋友/家人用本机扫 + 必发首句激活<br/>右下角提供「暂不绑定，下一步 ›」"]
    C --> D{"用户动作?"}
    D -- "收到 Clawbot 首句 Webhook" --> E1["气泡 2 原地切至 Step 2/3<br/>顶部标 ✓ Clawbot 已激活<br/>App 内直出云端登录码 + 抄送微信"]
    D -- "点击「暂不绑定，下一步 ›」" --> E2["气泡 2 原地切至 Step 2/3<br/>顶部标 ○ 暂未绑定 Clawbot<br/>App 内直出云端微信登录大图二维码"]
    E1 & E2 --> F{"收到 RPA wechat/status<br/>ONLINE 回调?"}
    F -- 否 --> E2
    F -- 是 --> G["自动同步通讯录标签<br/>气泡 2 原地切至 Step 3/3"]
    G --> H["唤起纯原生两步选人抽屉<br/>Step A: 选关注标签（全分组可点·弱提醒）<br/>Step B: 勾选重点客户（实时提醒）"]
    H --> I["气泡 2 原地折叠为 1 行汇总<br/>弹出固定气泡 3，进入日常养客"]
```

### 7.2 7 档防风控刷圈调度 → 上报触发分析
```mermaid
flowchart TD
    S["刷新调度器 Tick"] --> Q{"当前时段?"}
    Q -- "23:30–07:30 深夜" --> SLEEP["彻底休眠（0 次刷新）"]
    Q -- "11:30–14:00 午休高峰" --> F1["基础间隔 15m ±20%"]
    Q -- "17:30–22:00 晚间黄金" --> F2["基础间隔 12m ±25%"]
    Q -- "其他白天/夜间尾声" --> F3["基础间隔 30–45m ±25%"]
    F1 & F2 & F3 --> CHK{"是否触发限流熔断?"}
    CHK -- 是 --> BRK["停刷 2 小时，恢复后降档 60m/次"]
    CHK -- 否 --> PULL["仅拉取最新 1–2 页（遇 lastSeenPostId 即停）"]
    PULL --> DIFF{"有新增动态?"}
    DIFF -- "连续3次无新增（非高峰）" --> BACKOFF["间隔 ×1.5（上限 60m）"]
    DIFF -- 有新增 --> REP["调用 POST /api/moments/report 上报<br/>（事件驱动：上报即立刻触发 4 阶段分析）"]
```

### 7.3 朋友圈上报即分析：4 阶段决策流水线（聚焦提醒·点赞·评论）
```mermaid
flowchart TD
    RAW["收到 moment/reported 上报事件"] --> S1{"Stage 1: 6 道规则硬过滤<br/>名单/时效≤8h/去重/硬禁忌/冷却"}
    S1 -- "本人已赞或已评" --> MD["标 MANUAL_DONE<br/>回流复盘与 userLikeProfile"]
    S1 -- "不通过" --> DRP["丢弃（0 Token 消耗）"]
    S1 -- "通过" --> S2["Stage 2: 多模态预处理<br/>短文/VIP带图走VLM客观描述<br/>拆解转发链接/视频号/定位"]
    S2 --> PR{"纯无观点转发?"}
    PR -- 是 --> DRP2["标 DROPPED_PURE_REPOST 跳过"]
    PR -- 否 --> S3["Stage 3: LLM 意图分类（7类互斥）<br/>+ 置信度 + 3 档候选评论（严禁生成私信）"]
    S3 --> SAFE["代码层安全双保险<br/>① 负向词库硬锁 X2 & allowLike=false & REMIND_ONLY<br/>② confidence<0.70 降级为轻赞或忽略"]
    SAFE --> S4{"Stage 4: 分层路由与频控硬闸"}
    S4 -- "夜间/quietWindow" --> SIL["仅分析入库，严禁推送"]
    S4 -- "VIP 高优 / 高置信商机" --> RT{"今日实时推送<3次?"}
    RT -- 是 --> PUSH["按通道渲染直推（点赞 / 建议评论 / 禁赞提醒）"]
    RT -- "第4次" --> PACE["发独立气泡确认节奏（先攒着/随时叫我）"]
    S4 -- "常规轻日常/弱提醒标签" --> POOL["入批量候选池 → 按 priorityScore 排序<br/>按 userLikeProfile 日配额截断 Top N"]
```

### 7.4 微信掉线冻结与重连智能续跑状态机
```mermaid
flowchart TD
    ON["ONLINE 正常运行"] -->|"电脑挤掉 / Token过期 / 限流"| OFF["OFFLINE 状态"]
    OFF --> ACT1["1. 队列任务全部标 PAUSED_OFFLINE<br/>2. 暂停刷圈与每日标签同步<br/>3. 同周期仅推 1 次浅暖重连卡 + 新码"]
    ACT1 --> WAIT{"收到 ONLINE 回调<br/>或用户点「已重扫，继续」"}
    WAIT -- 未在线 --> WAIT
    WAIT -- 已在线 --> RESUME["顶栏恢复绿点 + 补齐一次标签 Diff"]
    RESUME --> CHECK{"检查暂存队列每条任务时效"}
    CHECK -- "距发布 ≤8h 且距掉线 ≤4h" --> RUN["按真人节奏错峰续跑 + 弹 3D 执行卡"]
    CHECK -- "距发布 >8h 或跨 22:00" --> DROP["标 EXPIRED_DROPPED 放弃不补赞<br/>一句话诚实告知用户"]
```

### 7.5 晚间执行复盘 → 动态更新 `userStrategyMemory` 闭环
```mermaid
flowchart TD
    T["19:30–21:30 动态活跃窗"] --> CNT{"今日 Soker<br/>有推荐动作?"}
    CNT -- 0 条 --> SKIP["静默免发"]
    CNT -- "≥1 条" --> STAT["比对 RPA 回执 + 微信手动行为回流"]
    STAT -- 全部已赞 --> R1["正向确认 + 提示可随时调整策略"]
    STAT -- 部分未赞 --> R2["温和点出未赞人/内容类型<br/>询问是否调整推荐逻辑"]
    STAT -- 全部未赞 --> R3["轻问是否太忙或频率过高"]
    R1 & R2 & R3 --> FB{"用户给出偏好反馈?"}
    FB -- 是 --> TOOL["调用 update_user_strategy_memory 落库"]
    TOOL --> CONF["一句话口语确认记住<br/>实时注入下一轮路由与 System Prompt"]
    FB -- 否 --> END["结束当日闭环"]
```
