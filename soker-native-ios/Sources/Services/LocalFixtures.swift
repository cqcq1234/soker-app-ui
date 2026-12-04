import Foundation

enum LocalFixtures {
    static let account = Account(name: "张航", mobile: "138****6219", weChatID: "wxid_zhanghang_hz")
    static let directory: [Contact] = [
        .init(id: "zhou", handle: "zhouming_sz", name: "周明", remark: "周明", tags: ["manufacturing"], role: "制造业负责人"),
        .init(id: "chen", handle: "chen_yutong", name: "陈雨桐", remark: "陈雨桐", tags: ["interest"], role: "自驾出行客户"),
        .init(id: "wang", handle: "wang_precision", name: "王总", remark: "王总（精密部件）", tags: ["manufacturing"], role: "精密部件负责人"),
        .init(id: "zhao", handle: "zhao_jingming", name: "赵景明", remark: "赵景明", tags: ["interest"], role: "车间负责人"),
        .init(id: "lin", handle: "lin_shuying", name: "林疏影", remark: "林疏影", tags: ["existing"], role: "已成交老客"),
        .init(id: "wang-other", handle: "li_auto", name: "李总", remark: "李总（汽配）", tags: ["manufacturing"]),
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

    static let readingPoints = [
        "智力第一次成了资本要素。工具人人能用，分发机会和收入却没均分，头部更强，腰部更难。",
        "AI 的本领来自一代代人的积累。作者主张，让它带来的超额财富以分红形式回到每个人手里。",
        "“人不是生产的手段，人只能是生产的目的。”衡量技术的价值，也要看人能否因此过得更好。"
    ]
    static let article = ArticleEvidence(
        title: "后AI时代最重要的问题", caption: "一口气看完 8000 字，越往后看越清醒。",
        body: "人不是生产的手段，人只能是生产的目的",
        findings: "工具人人能用，被看见和赚到钱的机会却不一样。周明可能在想，往后什么更值钱。",
        icebreaker: "不用刻意追问。下次见面，顺嘴聊聊老品牌的口碑，或客户为什么愿意等靠谱的交付。",
        publisher: "冯骥Yocar", originalURL: "https://mp.weixin.qq.com/s/Cx4glqRTxpIbUv6MiAA-9w",
        readingPoints: readingPoints
    )

    static let moments: [Moment] = [
        .init(id: "zhou-yocar", contactID: "zhou", name: "周明", signal: .link, shortAction: "转发冯骥长文",
              copy: article.caption, hoursAgo: 2, article: article,
              headline: "读完冯骥的 8000 字长文", situation: article.findings),
        .init(id: "zhao-night", contactID: "zhao", name: "赵景明", signal: .image, shortAction: "车间夜班",
              copy: "年底这波交期全挤在一起了，连着盯了三天现场，真得把供应链再理一遍。", hoursAgo: 4,
              imageObservation: "夜班车间的现场照片。",
              openingAdvice: "先点个赞，留一句辛苦。下周等这波交期过去，再聊怎么稳住交付。",
              headline: "年底赶交期，连盯三天车间", situation: "他正忙着把货交出去。眼下推方案，只会再添一件要回的事。",
              photoLabels: ["车间夜班", "产线排期表"], photoAssets: ["MomentWorkshop", "MomentSchedule"]),
        .init(id: "lin-maples", contactID: "lin", name: "林疏影", signal: .image, shortAction: "老客回暖 · 45 天未联",
              copy: "难得手机静音半天，山里空气真好。", hoursAgo: 7,
              imageObservation: "周末带孩子进山看红叶。",
              openingAdvice: "顺手点个赞，夸句山里的红叶真好看就够了。",
              headline: "周末带娃进山看红叶", situation: "你们有 45 天没联系了。这张照片刚好让你自然地打个招呼。",
              photoLabels: ["山间红叶", "林间步道"], photoAssets: ["MomentMaples", "MomentTrail"]),
        .init(id: "wang-fish", contactID: "wang", name: "王总", signal: .everyday, shortAction: "又去海钓",
              copy: "海钓又空军了，今天真是风太大。", hoursAgo: 11,
              openingAdvice: "顺着风大的玩笑接一句就好。"),
        .init(id: "chen-photo", contactID: "chen", name: "陈雨桐", signal: .image, shortAction: "周末带娃去露营",
              copy: "周六准备带娃去安吉露营。先把停车点和回程补电的位置圈上，山里手机没信号也不用慌。", hoursAgo: 30,
              imageObservation: "她把停车点、营地和回程补电位置标在一张图上。",
              openingAdvice: "点个赞，留一句「路线选得真好，这周末就出发吗？」",
              headline: "周六带娃去安吉露营", situation: "她还在做出行准备，聊路线比聊车型自然。等她回来说体验，再问回程补电方便不方便。",
              photoLabels: ["安吉露营路线图"], photoAssets: ["MomentCampMap"]),
        .init(id: "lin-serious", contactID: "lin", name: "林疏影", signal: .everyday, shortAction: "家人最近生病",
              copy: "这阵子在照顾家人，消息可能回得慢。", hoursAgo: 38, sensitive: true),
        .init(id: "zhao-gone", contactID: "zhao", name: "赵景明", signal: .everyday, shortAction: "刚发的照片",
              copy: "试驾随手拍", hoursAgo: 0.5, visible: false),
        .init(id: "wang-auto-old", contactID: "wang-other", name: "李总（汽配）", signal: .everyday, shortAction: "晒了新工具",
              copy: "打算周末整理仓库。", hoursAgo: 81)
    ] + (1...5).map {
        .init(id: "ad-\($0)", contactID: "zhou", name: "周明", signal: .advertising,
              shortAction: "", copy: "", hoursAgo: Double(8 + $0))
    }

    static let editorialSamples: [Moment] = [
        .init(id: "editorial-shen-share", contactID: "editorial-shen", name: "沈总", signal: .link,
              shortAction: "转发冯骥长文", copy: "工具买得到，交付时肯站在客户这边的人不好找。", hoursAgo: 2,
              article: sharedArticle("工具买得到，交付时肯站在客户这边的人不好找。", angle: "见面可以聊聊客户为什么愿意等可靠的交付。")),
        .init(id: "editorial-he-share", contactID: "editorial-he", name: "何总", signal: .link,
              shortAction: "转发冯骥长文", copy: "看到讲人的那段，想起我们车间老师傅带徒弟。", hoursAgo: 3,
              article: sharedArticle("看到讲人的那段，想起我们车间老师傅带徒弟。", angle: "顺嘴聊聊师傅手上的经验，哪些最难教给新人。")),
        .init(id: "editorial-hospital", contactID: "editorial-hospital", name: "陈总（医疗）", signal: .everyday,
              shortAction: "在医院陪家人", copy: "今晚在医院陪床，有事明天再回。", hoursAgo: 4, sensitive: true,
              situation: "他今晚在医院陪家人，眼下更需要安静。"),
        .init(id: "editorial-lin-echo", contactID: "lin", name: "林疏影", signal: .like,
              shortAction: "回了一个赞", copy: "", hoursAgo: 8, interactionID: "lin-maples"),
        .init(id: "editorial-shen", contactID: "editorial-shen", name: "沈总", signal: .question,
              shortAction: "华东项目", copy: "华东这个仓下月要换一批货架，还在比较承重和交期。", hoursAgo: 3,
              openingAdvice: "先记下他关心承重和交期。", headline: "下月要换一批货架", situation: "采购还在比参数，交付时间和选型一样重要。"),
        .init(id: "editorial-xu", contactID: "editorial-xu", name: "许工", signal: .question,
              shortAction: "研发试样", copy: "第二版样件到了，接好探头准备再跑一轮温差测试。第一版冷下来有点卡，看看这次改了间隙能不能顺一点。", hoursAgo: 6,
              openingAdvice: "等他测完，问一句「低温那段现在顺了吗？」", headline: "第二版样件开始测试",
              situation: "他在验证间隙调整，对测试结论比对新报价更关注。下次跟进可以从低温工况聊起。",
              photoLabels: ["样件温差测试"], photoAssets: ["MomentPrototype"]),
        .init(id: "editorial-he", contactID: "editorial-he", name: "何总", signal: .question,
              shortAction: "盘点备货", copy: "清完这轮库存，明年备货想拆成两批，先看一季度订单。", hoursAgo: 9,
              openingAdvice: "先记下分批备货这个方向。", headline: "明年想分批备货", situation: "他想跟着订单走，后续可以聊小批交付的可行性。"),
        .init(id: "editorial-liu", contactID: "editorial-liu", name: "刘总", signal: .everyday,
              shortAction: "接小猫回家", copy: "新来的小家伙第一晚就把纸箱当窝了。", hoursAgo: 10,
              situation: "新养小猫，是个轻松的话头。"),
        .init(id: "editorial-su", contactID: "editorial-su", name: "苏总监", signal: .everyday,
              shortAction: "晨跑打卡", copy: "今天终于跑完十公里，最后两公里靠早餐撑住。", hoursAgo: 11,
              situation: "晨跑十公里，顺手给个鼓励。")
    ]

    private static func sharedArticle(_ caption: String, angle: String) -> ArticleEvidence {
        .init(title: article.title, caption: caption, body: article.body, findings: article.findings,
              icebreaker: angle, publisher: article.publisher, originalURL: article.originalURL,
              readingPoints: article.readingPoints)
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
              nextStep: "读完周明转的冯骥长文，留了三个要点。", cadence: "有动态实时提醒",
              context: "工具普及后，分发机会仍有差别。下次见面可以从口碑与交付聊起。", instruction: "特别盯紧周明朋友圈与转发文章，有动态实时提醒", customerID: "zhou"),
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
        let focuses = ["转发冯骥谈 AI 与人的价值的文章",
                       "下周带娃自驾往北，想知道高速沿途补电点",
                       "周末又去海钓，说没钓上来全因为风大",
                       "年底交期集中，连盯三天夜班",
                       "周末带孩子进山看红叶"]
        let touches = ["今天早报读过他转的长文", "昨晚发了带娃自驾动态", "昨晚聊到海钓",
                       "分享了车间夜班照片", "上次联系在 45 天前"]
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
            .init(date: now.addingTimeInterval(-5_700), category: "微信养客 · 早报", summary: "读了周明分享的冯骥长文，看过赵景明的夜班照片，顺手跳过 5 条硬广。"),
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
        case "zhou-yocar":
            lines = ["工具越来越顺手，做出来的东西被谁看见，还是另一回事。", "尤其喜欢最后那段把人的价值放回中心的话，看完还想再读一遍。", "大家都能用上好工具以后，靠谱和口碑反而更难得。"]
        case "zhao-night":
            lines = ["年底赶交期真不容易，连着盯了三天现场，辛苦了。", "这几天车间够忙的，忙完这波记得好好歇一歇。", "看得出这波交付挺紧，祝这几天出货都顺顺当当。"]
        case "lin-maples":
            lines = ["这片红叶真漂亮，隔着照片都觉得山里空气好。", "周末能陪孩子进山走走，光看照片就很放松。", "这半天静音太值得了，山里的颜色刚刚好。"]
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
