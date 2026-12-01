import Foundation

// These are trusted, fixed onboarding instructions. Model replies use the semantic Markdown subset.
enum WeChatCopy {
    @MainActor static func text(_ phase: WeChatPhase, store: SokerStore) -> String {
        let time = store.data.reportTime.label
        switch phase {
        case .unbound:
            return """
            你好，我是 Soker。

            我每天帮你看客户朋友圈和转发文章。谁回了你、谁遇到难题，我会挑值得跟进的告诉你，硬广直接跳过。

            先花 **2 分钟** 连上微信，我们就可以开始了。
            """
        case .preparingLogin: return "正在准备微信登录码。\n\n等码出来，发给身边的同事或家人，再用自己的微信扫对方的屏幕。"
        case .preparingRestore: return "正在给手机微信发确认，点一下就能接着用。"
        case .verifyingLogin: return "收到你的确认啦，正在接通微信。"
        case .loginSucceeded: return "**已经登上了！**\n\n接下来帮你整理 **联系人和微信标签**。"
        case .preparingPush: return "正在准备微信 Clawbot 推送码。\n\n等码出来，同样用自己的微信扫对方的屏幕。"
        case .loginCode: return scan(push: false, time: time)
        case .pushCode: return scan(push: true, time: time)
        case .loginExpired: return "这张登录码超过 3 分钟，已经失效了。取一张新的就能接着扫。"
        case .phoneConfirmation: return "扫到了！去手机微信点一下 **「确认登录」** 就好。"
        case .reviewAccount: return "看一眼，是你要用来留意客户的那个微信吗？"
        case .syncing: return "正在整理 **联系人和微信标签**。在好几个标签里的人，也只算一位。"
        case .syncFailed: return "微信已经连上了。刚才名单没读完，**重试同步** 就能接着来。"
        case .scope:
            return "**同步好啦！** 整理出 \(store.groups.count) 个微信标签、\(store.data.directory.count) 位好友。\n\n选出 **想让我留意的客户分组**。没选的亲友和同事，我不会看。"
        case .priority:
            return "关注名单圈好了，共 **\(store.scopeCount) 位客户**。\n\n还想特别留意哪几位？**重要客户** 有值得跟进的动态，我会单独叫你。"
        case .time:
            let selected = store.watchedPeople.filter(\.focused).map(\.contact.displayName)
            let names = selected.joined(separator: "、")
            let status: String
            if selected.isEmpty { status = "重要客户可以以后再选。" }
            else if selected.count <= 2 && names.count <= 10 { status = "好，**\(names)** 已经记成重要客户了。" }
            else { status = "已记好 **\(selected.count) 位重要客户**。" }
            return status + "\n\n每天的 **客户动态日报**，你习惯什么时候收？"
        case .pushExpired: return "这张推送码超过 2 分钟，已经失效了。可以换一张，也可以先在这里看早报。"
        case .offline: return "微信 **「\(store.data.account.name)」** 掉线了。\n\n好友、重点名单和每天 **\(time)** 的早报都留着。"
        case .fastConfirm: return "确认发到手机微信了。去微信点一下 **「确认登录」**，回来就能接着用。"
        case .fastFailed: return "刚才没收到微信的确认。再试一次，或者换扫码连回去。"
        case .active: return ""
        }
    }

    private static func scan(push: Bool, time: String) -> String {
        let intro = push ? "早报定在每天 **\(time)**。最后一步，把早报和重要提醒接到微信 Clawbot。" : "我们先连接你的微信，按下面 3 步操作。"
        let code = push ? "推送码" : "二维码"
        let confirmation = push ? "点一下确认，绑定微信推送" : "在微信里点一下「确认登录」"
        return """
        \(intro)

        1. 把下面的\(code)发给身边的同事或家人
        2. 用你自己的微信，扫对方手机上的码
        3. \(confirmation)

        > 注意：不能保存到相册用本机自己扫（\(push ? "推送码 2" : "登录码 3") 分钟内有效）。
        """
    }

    @MainActor static func handoff(store: SokerStore) -> String {
        let names = store.watchedPeople.filter(\.focused).map(\.contact.displayName)
        let vip = names.isEmpty ? "暂未设置" : names.joined(separator: "、")
        let channel = store.data.weChat.pushBound ? "已绑定，早报也会发到微信" : "暂未绑定，在 App 内第一时间通知"
        return """
        **全部安排妥当啦！**

        **关注客户**　\(store.scopeCount) 位，每日 \(store.data.reportTime.label) 发早报
        **重要客户**　\(vip)
        **微信 Clawbot 推送**　\(channel)

        我已经开始在后台翻看大家最近的朋友圈和转发文章，第一份早报整理好就发到这里。

        **你先去忙，有值得跟进的消息，我第一时间叫你。**
        """
    }
}
