import Foundation

enum LocalFixtures {
    static let account = Account(name: "张航", mobile: "138****6219", weChatID: "wxid_zhanghang_hz")
    static let directory: [Contact] = [
        .init(id: "zhou", handle: "zhouming_sz", name: "周明", remark: "周明", tags: ["manufacturing"]),
        .init(id: "chen", handle: "chen_yutong", name: "陈雨桐", remark: "陈雨桐", tags: ["interest"]),
        .init(id: "wang", handle: "wang_precision", name: "王总", remark: "王总（精密部件）", tags: ["manufacturing"]),
        .init(id: "zhao", handle: "zhao_jingming", name: "赵景明", remark: "赵景明", tags: ["interest"]),
        .init(id: "lin", handle: "lin_shuying", name: "林疏影", remark: "林疏影", tags: ["existing"]),
        .init(id: "wang-other", handle: "wang_auto", name: "王总", remark: "王总（汽配）", tags: ["manufacturing"]),
        .init(id: "lead-chen-wx", handle: "wxid_chen_sz_precision", name: "陈厂长", remark: "陈厂长-苏州精密", tags: ["new"]),
        .init(id: "lead-dapeng-wx", handle: "dapeng_family", name: "大鹏", remark: "大鹏带俩娃", tags: ["new"])
    ]

    static let tags: [ScopeTag] = [
        .init(id: "manufacturing", name: "制造大客户", memberIDs: ["zhou", "wang", "wang-other"], recommended: true),
        .init(id: "interest", name: "意向客户", memberIDs: ["chen", "zhao", "zhou"], recommended: true),
        .init(id: "existing", name: "已成交老客", memberIDs: ["lin", "wang"], recommended: true),
        .init(id: "new", name: "新加好友", memberIDs: ["lead-chen-wx", "lead-dapeng-wx"], recommended: false)
    ]

    static let leads: [Lead] = [
        .init(id: "lead-chen", name: "@陈厂长-苏州精密", level: "高意向",
              quote: "明年打算搬两条线去越南，税务审计谁懂？",
              evidence: "主页有苏州厂房实拍，几条视频都在讲精密加工生产线。",
              topic: "manufacturing", suggestion: "顺着他问的搬线成本聊，先问最难算的是哪一段。"),
        .init(id: "lead-dapeng", name: "@大鹏带俩娃", level: "高意向",
              quote: "二排装俩安全座椅，后备箱还能塞露营车不？",
              evidence: "主页有同城带娃出游记录，近期连续关注七座车型。",
              topic: "family", suggestion: "先问露营车的折叠尺寸，方便和后备箱开口一起核对。"),
        .init(id: "lead-li", name: "@老李做汽配", level: "中意向",
              quote: "测算表方便给我看看吗？我们也在算明年的成本。",
              evidence: "主页标注汽配工厂，近期在几条降本视频下问过测算表。",
              topic: "manufacturing", suggestion: "先问想算的是电费还是物流，避免发一份用不上的表。")
    ]

    static let sampleArticleBody = """
    做明年的建厂预算时，土地和人工通常会先列进去。有两项容易迟到的开支：开机以后每度电到底花多少钱，以及对账时要把多少张票据重新理一遍。

    在这次复盘的样本里，越南工业电价上涨了 18%。把去年的总电费整行抄进明年预算，会漏掉这部分变化。不妨先列出每个班次的用电量，再按峰谷时段分别算一次。

    另一笔账藏在本地税务审计里。采购发票、跨境物料记录和 ERP 里的生产记录要能彼此对上。月底抽一笔订单，从入库追到开票，能更早发现缺哪张单据、该找谁补。

    两项都算过，再讨论厂房和设备的报价。这样预算会上要问的，就从“究竟贵了多少”变成了“哪笔开支还值得再核一次”。
    """

    static let article = ArticleEvidence(
        title: "东南亚建厂隐性成本复盘", caption: "明年预算要重算了",
        body: sampleArticleBody,
        findings: "**越南电价涨 18%** 和 **本地税务审计**",
        icebreaker: "先问他是电费还是审计的账最难算。如果卡在电费，可以一起把峰谷用电量列出来，再看明年要多留多少预算。",
        publisher: "制造出海观察"
    )

    static let moments: [Moment] = [
        .init(id: "zhao-reply", contactID: "zhao", name: "赵景明", signal: .reply, shortAction: "回了你",
              copy: "周日在城里，想亲手量量七座的后车门开口，正好约个时间。", hoursAgo: 2,
              openingAdvice: "问他周日上午十点和下午三点哪个方便，再确认要量的尺寸。提前备好卷尺，到店就能一起量。",
              situation: "他主动给了周日这个时间，还点名要量后车门。眼下影响决定的是实际开口够不够，光发一张配置表很难替他确认。"),
        .init(id: "zhou-article", contactID: "zhou", name: "周明", signal: .link, shortAction: "转了出海长文",
              copy: "明年预算要重算了", hoursAgo: 3, article: article,
              situation: "正文提到样本工厂的工业电价涨了 18%，本地税务审计还要补齐票据。他转发时提到预算，这两笔账都值得单独问问。"),
        .init(id: "chen-charge", contactID: "chen", name: "陈雨桐", signal: .question, shortAction: "问补电",
              copy: "下周带娃往北自驾，想找沿途下高速方便补电的站。", hoursAgo: 6,
              openingAdvice: "先问她从哪段上高速，再挑两个少绕路、带洗手间的快充站，把位置一起发给她。",
              situation: "她正在安排行程，最在意的是带娃时充电方不方便。沿途能停哪里，比泛泛聊续航更能帮上忙。"),
        .init(id: "wang-fish", contactID: "wang", name: "王总（精密部件）", signal: .everyday, shortAction: "又去海钓",
              copy: "今天鱼口不错，就是风太大。", hoursAgo: 11,
              openingAdvice: "老朋友之间可以顺着风大聊两句，问问下次还去哪片水面。"),
        .init(id: "lin-private-article", contactID: "lin", name: "林疏影", signal: .link, shortAction: "转了长文",
              copy: "看完想给他多一点时间", hoursAgo: 26,
              article: .init(title: "和孩子一起度过升学季", caption: "看完想给他多一点时间",
                             body: nil, findings: "", icebreaker: "")),
        .init(id: "chen-photo", contactID: "chen", name: "陈雨桐", signal: .image, shortAction: "发了张图",
              copy: "", hoursAgo: 30, imageObservation: "晒出了带娃露营的路线图和出发日期。"),
        .init(id: "lin-serious", contactID: "lin", name: "林疏影", signal: .everyday, shortAction: "家人最近生病",
              copy: "这阵子在照顾家人，消息可能回得慢。", hoursAgo: 38, sensitive: true),
        .init(id: "zhao-visit", contactID: "zhao", name: "赵景明", signal: .everyday, shortAction: "晒了周末行程",
              copy: "周末在城里看看车，顺便带家人出去逛逛。", hoursAgo: 14),
        .init(id: "zhao-gone", contactID: "zhao", name: "赵景明", signal: .everyday, shortAction: "刚发的照片",
              copy: "试驾随手拍", hoursAgo: 0.5, visible: false),
        .init(id: "wang-auto-old", contactID: "wang-other", name: "王总（汽配）", signal: .everyday, shortAction: "晒了新工具",
              copy: "打算周末整理仓库。", hoursAgo: 81)
    ] + (1...5).map {
        .init(id: "ad-\($0)", contactID: "zhou", name: "周明", signal: .advertising,
              shortAction: "", copy: "", hoursAgo: Double(8 + $0))
    }

    static let recommendations: [RecommendedTask] = [
        .init(id: "watch", kind: .vip, title: "盯紧重要客户动态",
              context: "锁定你最在意的客户，发朋友圈或转行业长文时告诉你，顺手备一句自然的接话。",
              instruction: "特别盯紧周明，只要他发朋友圈或转发文章就提醒我，顺手帮我备好接话思路",
              cadence: "有动态实时提醒", customerID: "zhou"),
        .init(id: "topics", kind: .news, title: "每日客户谈资热点",
              context: "每天挑一条轻松、好聊的时事热点，见客户时有一句自然的开场白。",
              instruction: "每天早报顺带挑 1 条适合跟客户聊的时事热点，帮我准备一句自然开场白",
              cadence: "每天早报附带"),
        .init(id: "industry", kind: .industry, title: "行业新闻 · 帮我写朋友圈",
              context: "帮你留意本行业的实在新闻，写一段可以发朋友圈的配文。正文和数字放在一起，方便你先看一眼。",
              instruction: "每周二、五挑 2 条制造出海或新能源行业新闻，顺手帮我写一条不像广告的朋友圈配文",
              cadence: "每周二、五 09:00"),
        .init(id: "weather", kind: .weather, title: "天气提醒与轻松一刻",
              context: "早上出门前说说当地天气和穿衣，再来一句轻松的话。",
              instruction: "每天早上出门前顺口说一下本地天气和穿衣，顺带讲两句轻松的",
              cadence: "每天 08:00")
    ]

    static let tasks: [SalesTask] = [
        .init(id: "watch-zhou", kind: .vip, title: "特别盯紧周明朋友圈与转发文章",
              nextStep: "刚读完他转发的《东南亚建厂隐性成本复盘》，记下越南电价涨 18% 与税务审计。",
              cadence: "有动态实时提醒", context: """
              周明最新动态是转发《东南亚建厂隐性成本复盘》，配文愁明年预算。

              可以从两件具体的事聊起。越南电价上涨 18%，本地税务审计也要理清过去的票据。你可以直接去养客拟 3 句评论，也可以在下方修改想关注的内容。
              """, instruction: "特别盯紧周明朋友圈与转发文章，有动态实时提醒", customerID: "zhou"),
        .init(id: "daily-topic", kind: .news, title: "每天早报顺带 1 条客户谈资热点",
              nextStep: "备了冷空气降温和制造业出海成本两条好聊的开场白。",
              cadence: "每天 08:30 随早报送达", context: """
              跟老客户见面，可以顺口聊聊本地降温。碰到做制造的客户，再问问今年电费和供应商报价有没有一起涨。

              想换成育儿、新能源或其他领域，直接改下面这句话。
              """, instruction: "每天早报顺带 1 条客户谈资热点，08:30 随早报送达"),
        .init(id: "industry-note", kind: .industry, title: "每周帮我挑 2 条行业新闻写朋友圈",
              nextStep: "下期配文已备好，聊出海时容易漏算的一笔账。",
              cadence: "每周二、五 09:00", context: """
              「最近跟几个做精密加工的朋友聊天，发现明年出海容易算漏的是电价和本地税务审计。提前把这两笔账摸清楚，做预算的时候会踏实不少。」

              想把草稿改短或者改得更随意，直接在下方说。
              """, instruction: "每周帮我挑 2 条行业新闻写朋友圈，每周二、五 09:00")
    ]

    static func initial(now: Date) -> SokerData {
        let focuses = ["最近在算东南亚建厂成本，尤其在意电价和本地税务审计",
                       "下周带娃自驾往北，想知道高速沿途补电点",
                       "周末又去海钓，说没钓上来全因为风大",
                       "周日在城里，想亲手量一下七座的后车门开口",
                       "近期未见可见动态"]
        let touches = ["今天早报读过他转的长文", "昨晚发了带娃自驾动态", "昨晚聊到海钓",
                       "今天刚回复了你的私信", "上次联系在 45 天前"]
        let people = directory.prefix(5).enumerated().map { index, contact in
            CustomerMemory(contact: contact, focused: ["zhou", "zhao"].contains(contact.id), focus: focuses[index], lastTouch: touches[index])
        }
        var data = SokerData(account: account, people: people, directory: directory, leads: leads, tasks: tasks)
        data.weChat.scope = ["manufacturing", "interest", "existing"]
        let report = NurturePolicy.report(.rich, moments: moments, scopeCount: 6, tone: .playful, quietStreak: 0, now: now, focusedIDs: Set(people.filter(\.focused).map(\.id)))
        data.chats[.nurture] = [.time("今天 08:30"), report.entry]
        data.reportTargets = report.targets
        data.chats[.acquisition] = [.time("今天 10:05"), leadBrief(leads)]
        data.lastReportAt = now
        data.activity = [
            .init(date: now, category: "抖音获客", summary: "看过三位线索的原评论和主页，已把找到的依据和原话留在获客。"),
            .init(date: now.addingTimeInterval(-5_700), category: "微信养客 · 早报", summary: "把赵景明的回复放在最前，读完周明转发的长文，顺手跳过 5 条硬广。"),
            .init(date: now.addingTimeInterval(-86_400), category: "任务 · 行业写朋友圈", summary: "已写好一段关于制造业出海成本的配文，放在任务里等你过目。")
        ]
        return data
    }

    static func leadBrief(_ leads: [Lead]) -> ChatEntry {
        guard !leads.isEmpty else {
            return .assistant("这次没找到值得继续聊的人。换个地区或说个更具体的需求，我再帮你找一轮。")
        }
        let bullets = leads.map { "- **\($0.name)**（抖音评论）：留言「\($0.quote)」\($0.evidence)" }.joined(separator: "\n")
        return .assistant("""
        刚在抖音评论区转了一圈，这 \(leads.count) 条线索有原话，也有主页可以对照。

        \(bullets)

        想先跟谁聊？报个名字，我先拟 3 句给你看。加上微信后，可以在客户本里转去养客。
        """, trace: .init(summary: "核对原评论 · 看过 \(leads.count) 位主页",
                          steps: ["挑出评论里说清需求的人", "用主页里能看到的内容核对原话"]))
    }

    static func draftOptions(target: InteractionTarget, kind: ActionKind) -> [DraftOption] {
        let lines: [String]
        switch target.id {
        case "zhou-article":
            lines = ["电价和当地审计这两笔账确实容易漏算，周总这篇挑得准。",
                     "看完也觉得明年预算得多留一点，尤其是电价这块。",
                     "周总，你们现在最想先算电费，还是先看看审计的账？"]
        case "zhao-reply":
            lines = ["赵总，周日下午你方便吗？正好可以一起量一下后车门开口。",
                     "你周日在城里呀？顺路看一下后车门实物，十分钟就够。",
                     "赵总，你周日定好时间跟我说一声，后车门我们当场量。"]
        case "chen-charge":
            lines = ["带娃走北线，补电点可以提前挑有休息区的，路上会从容些。",
                     "北线路上最怕带娃等充电，你打算从哪一段上高速呀？",
                     "你把大概路线发我，我可以帮你一起找几个顺路的补电点。"]
        case "wang-fish":
            lines = ["风大还出去钓，光是这份耐心我就得跟你学学。",
                     "这风一吹，鱼也知道今天该躲家里不上班了。",
                     "鱼护轻一点，回家的路也算省点力，改天再战。"]
        case "lead-chen":
            lines = ["看见你在算越南搬线，电费和税务现在是哪一块更难定？",
                     "搬两条线要算不少账，你这会儿最头疼的是哪一笔？",
                     "也在看越南建厂的账，有空想听听你们先卡在哪一段。"]
        case "lead-dapeng":
            lines = ["要看露营车折起来多大，量一下后备箱开口会比较准。",
                     "带俩娃出门确实满满当当，你那台露营车折起来多宽？",
                     "你把折叠尺寸发我呗，咱们对一下二排和后备箱。"]
        case "lead-li":
            lines = ["你更想看电费还是运费怎么算？把那一项单拉出来比较清楚。",
                     "看到你也在算明年成本，最头疼的是哪一笔呀？",
                     "做汽配的项目差异挺大，你们想先对一下哪块成本？"]
        default:
            lines = ["看到了你刚说的近况，这件事如果方便，可以再聊两句。",
                     "刚好想到你了，这阵子过得怎么样，有空聊聊近况呀。",
                     "等你哪天手头空一点，想找个时间听听你最近在忙什么。"]
        }
        let names = target.id == "wang-fish" ? ["会心一笑", "顺坡下驴", "轻轻一提"] :
            (kind == .directMessage ? ["直接聊事", "轻松开场", "顺势约聊"] : ["专业共鸣", "轻松递话", "顺势接话"])
        return zip(names, lines).map { DraftOption(style: $0, text: $1) }
    }
}
