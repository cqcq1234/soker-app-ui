# Soker 原生 iOS

用 Xcode 打开 [Soker.xcodeproj](Soker.xcodeproj)，选择 **Soker** scheme 和 iPhone 模拟器运行。最低部署版本为 iOS 17。工程已生成，可直接打开。修改 `project.yml` 后可在此目录执行 `xcodegen generate` 重新生成。

首次安装默认进入「养客」，从「你好，我是 Soker。」开始连接微信。顶部进入账号、Soker 动态与连接、客户本，底部切换获客、养客、任务。工程中的账号、联系人、线索、二维码和送达回执来自本地样例。界面沿用封板的纯白外观与系统状态栏。

## 工程结构

| 路径 | 内容 |
| --- | --- |
| [../AGENTS.md](../AGENTS.md) | 从生产包逐字收录的 3+3、视觉 Token、十条硬禁令、动效及文案规范 |
| [Sources/Design](Sources/Design) | 统一 Token、浮层控件、8 种头像神态和 5 套等待态 |
| [Sources/Views](Sources/Views) | 原生壳、消息流、微信白底模块、账号及 Soker 弹层、客户本、任务列表与编辑器 |
| [Sources/Domain](Sources/Domain) | 绑定和恢复、对话意图、草稿确认、日报规则、客户流转、任务与本地状态 |
| [Sources/Services](Sources/Services) | 通道接口、本地数据和回执、设备端中文听写 |
| [Sources/Resources](Sources/Resources) | 三张官方原图与 App Icon |
| [Tests](Tests) | 业务状态与 iPhone 界面的回归测试 |
| [QA.md](QA.md) | 封板 24 项逐条核对和运行环境 |

## 对话引擎与本机配置

普通对话、三句草稿、改写和有正文的长文解读优先使用兼容 Chat Completions 的模型。模型收到当前页、最近十轮对话、客户记忆、进行中任务和口吻。咨询问题直接发送给模型。已配置模型的请求失败时，对话提示重试。正在整理早报时，也可以插话提问。点赞、发送、建任务和线索流转使用本地确认、固定对象和业务回执，模型生成的文本没有动作权限。

真实模型使用 HTTPS 直接从手机连接。Debug 模拟器运行会读取本目录的本地配置。可用 [Secrets.example.plist](Secrets.example.plist) 创建 `Secrets.plist` 并填写 `APIKey`、`BaseURL`、`Model`。该文件已加入 Git 忽略，只有 Debug 模拟器构建会复制它。用 Xcode 为本机运行时也可通过环境变量配置 `OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL`、`DEEPSEEK_API_KEY / DEEPSEEK_BASE_URL / DEEPSEEK_MODEL` 或 `LLM_API_KEY / LLM_BASE_URL / LLM_MODEL`。

真机首次配置或换 Key 时，解锁手机，在本工程目录运行下面的命令。

    python3 Scripts/configure-device-model.py

脚本会读取本地 `Secrets.plist` 的 `APIKey`、`BaseURL`、`Model`，启动已安装的 Soker。App 将配置写入当前手机的系统钥匙串。以后从主屏幕打开，联网即可自由提问。连接多部手机时，可以把设备名加在命令末尾。Xcode 的 Run 环境变量也可更新同一份设备配置。销售账号退出会清空客户和聊天状态，本机联调用的模型配置保留。

普通启动自动选用已配置的模型。使用 `--soker-start=default` 等测试场景时，追加 `--soker-remote` 可对场景样例启用本机真实模型。自动化的真实模型验证方式见 [QA.md](QA.md)。

## 待接入的真实服务

| 模块 | 本地行为 | 接入点 |
| --- | --- | --- |
| Soker 账号 | 样例账号、登录／退出状态、设备本地工作数据 | App 会话、账号资料与按账号存储 |
| 抖音 | 连接授权、按意向筛样例、原话及主页证据、忽略权重 | `authorizeDouyin`、`findLeads`，以及授权回调与线索来源查询 |
| 微信连接 | 可分享的测试码、本地扫码与确认回调、复用、同步失败及重连分支 | `issueChallenge`、`checkChallenge`、`syncContacts`、连接健康事件。测试码只用于本地流程验收 |
| 微信内容与分析 | 本地朋友圈、文章节选、图片观察字段、四种早报及脉冲提醒 | `moments`，接入授权数据、正文提取和图片理解 |
| 点赞、评论、私信 | 固定目标确认、可见性校验、幂等回执、72 小时回复关注 | `send` 与回复事件流。生产端负责幂等、存活复核及平台配额 |
| 客户本及动态 | 微信号/备注匹配、待关联自动补绑、共享记忆、活动日志 | 通讯录更新事件、客户与活动记录持久化 |
| 提醒和推送 | 前台、重新打开时检查早报和定时任务。微信提醒由本地回执模拟 | 后台调度与任务执行、推送助手、通知与送达状态 |

## 本地复验

在 Debug scheme 的启动参数可使用以下场景。参数用于测试，界面只呈现当前业务状态。

- `--soker-start=first` 从首次绑定开始，追加 `--soker-sync-fails-once` 可验证失败仅重试同步。
- `--soker-start=reuse` 核对曾用微信，`--soker-start=offline` 测试掉线。追加 `--soker-fast-restore-fails` 可验证扫码兜底。
- `--soker-start=push` 直接进入 2 分钟推送码。追加 `--soker-code-offset=-118` 两秒后进入过期状态。
- `--soker-start=quiet`、`--soker-start=dayFour`、`--soker-start=vip` 查看不同养客消息。
- `--soker-start=no-douyin` 进入抖音未连接状态。回「连接抖音」后开始找线索。
- 测试通讯录中 `wxid_chen_sz_precision` 对应陈厂长。老李的 `li_autoparts` 可先记下，追加 `--soker-new-wechat-friend` 后回「同步通讯录」验证自动补绑。
- `--soker-width=396` 将主页面内容宽度限定为 396pt，可与 HTML 视口对照。

| 操作 | 对话输入 |
| --- | --- |
| 打开长文分析 | 读一下周明那篇长文 |
| 点赞后拟稿、发送、定时 | 给他们点个赞 → 给周明拟评论 → 发第1句 → 中午12点提醒我回周明 |
| 改写三句私信 | 给赵景明拟私信 → 再随意点 → 发1 |
| 聊天里转客户 | 在获客说「陈厂长已加微信」 |
| 新建定时任务 | 中午12点提醒我回周明 |
| 跨 Tab 等待接棒 | 在获客说「找找在看七座家用车的人」，等待时切到任务 |

## v3.4 体验顺序

1. 打开「养客」连接微信。准备登录码时，Soker 和右侧扫码取景框同时出现。整理联系人时，标签卡交替归拢。
2. 在关注客户抽屉确认推荐标签，接着按标签筛选重要客户。设定早报时间，可单击「其他时间（自己输入）」直接键入时间。绑定或跳过微信推送都能进入见面早报。
3. 在早报中点开顶端筛查过程，逐张阅读客户原话、判断和建议。点蓝色文章标题在 App 内读微信原文，点右侧「要点」看存档摘录。周明的《东南亚建厂隐性成本复盘》内置了一份标明“模拟原文”的样稿，离线也能打开。其他缺少分享地址的转发保留已读要点。
4. 点早报下方的短句会直接发问。也可以输入「给他们点个赞」「给周明拟评论」「发第1句」「中午12点提醒我回周明」，然后到「任务」查看提醒。

测试版可以直接输入「许明刚发了条朋友圈：第一批样品到店了」，再说「给这条点个赞」或「给他拟评论」。这条动态会跟随本机聊天记录保存。第一次打开也可试用样例客户的互动，微信引导仍可接着完成。点赞与明确选句后的发送会播放动效并记入本机回执。查看真实微信是否送达需另接授权服务。

四个设计页签及原始尺寸见[《Soker v3.4 视觉基准》](../soker-final-production-pack/reference/soker-codex-visual-spec-v34.html)。

## 连上 iPhone，从头体验

1. 用数据线连接并解锁 iPhone，确认信任 Mac。打开 `Soker.xcodeproj`，在 Soker target 的 Signing & Capabilities 选择自己的 Team，开启自动签名。如果 Bundle Identifier 已被占用，改为自己团队的标识。按 iPhone 提示开启开发者模式。
2. 在 Xcode 选择你的 iPhone，点 Run。首次安装进入「养客」，直接从「你好，我是 Soker」开始。默认是本地演示。码下方的「已扫码」和「已在微信确认」推进模拟回执。
3. 在关注客户抽屉勾选标签，再按标签筛选重要客户。在早报时间里选早上 08:00、晚上 20:00，或点「其他时间」直接输入。绑定或暂不绑定 Clawbot 后，先看到异步翻看的收尾，第一份早报稍后进入对话。本地演示可以在 App 保持打开时验证这一步。
4. 重来时，点左上角「=」→「退出登录」→「登录 Soker」。也可以在 Edit Scheme → Run → Arguments 添加 `--soker-reset` 后再次运行，体验完请移除该参数。删除 App 后重装也会清除本地记录。
5. 真机自由聊天从当前手机的钥匙串读取模型配置。按上面的「对话引擎与本机配置」运行一次配置脚本，或用 Xcode 的 Run 环境变量启动一次即可。可以再从主屏幕打开，输入「客户订了 37 件又加 28 件，一共多少件？」核对冷启动连接。

### 真实通道联调

在上述环境变量界面设置 `SOKER_GATEWAY_URL` 和 `SOKER_GATEWAY_TOKEN`，同时在启动参数中加入 `--soker-live`。移除此参数可回到本地演示。真实通道会等待提供方扫码与确认事件。后台调度进程见 [Backend/gateway.py](Backend/gateway.py)。

网关以 HTTPS 反向代理提供服务，内部通过 `SOKER_PROVIDER_URL`、`SOKER_PROVIDER_TOKEN` 调用已授权通道。提供方要实现登录及推送码、挑战状态、通讯录、动态、抖音授权、互动和收件回执。Clawbot 的消息通道与微信通讯录和朋友圈访问属于不同的授权能力。本机当前没有符合此合同的已授权提供方。网关编排可用模拟服务复跑，真实扫码和 Clawbot 送达仍待联调。

后端配置了 `SOKER_LLM_URL`、`SOKER_LLM_KEY`、`SOKER_LLM_MODEL` 时，后台早报使用同一份 03 规则，并按提纲检查结构和数字。模型配置与网关令牌都填在运行环境中。
