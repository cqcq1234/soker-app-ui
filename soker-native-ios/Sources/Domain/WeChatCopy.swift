import Foundation

// Authorization copy is deterministic on both channel implementations.
enum WeChatCopy {
    static func text(_ phase: WeChatPhase, account: String, reportTime: String) -> String {
        switch phase {
        case .unbound:
            return """
            你好，我是 **Soker**。连上微信后，每天早上我会帮你看一遍客户的朋友圈。

            - 谁回了你、谁转了行业长文，有值得接的话我会告诉你。
            - 广告直接跳过，重点客户有新动静会早点叫你。
            """
        case .preparingLogin: return "正在准备微信登录码。"
        case .verifyingLogin: return "收到你的确认啦，正在接通微信。"
        case .loginSucceeded: return "**已经登上了！** 接下来我帮你整理联系人和微信标签。"
        case .preparingPush: return "正在准备微信 Clawbot 绑定码。"
        case .loginCode:
            return "把下面的登录码 **发给身边的同事或家人**，也可以发到电脑。然后拿手机微信对着那块屏幕扫一扫，**3 分钟内有效**。"
        case .loginExpired:
            return  "这张登录码过期了，取一张新的就能接着扫。"
        case .phoneConfirmation:
            return "扫到了。接下来到手机微信点 **「确认登录」** 就好。"
        case .reviewAccount:
            return "看一眼，是你要用来留意客户的那个微信吗？"
        case .syncing:
            return "账号对上了，我先把好友和分组整理一下。"
        case .syncFailed:
            return "这次名单没读完，微信已经连上。再试一次就好。"
        case .scope:
            return "先选几组平时要留意的客户。同一个人就算在多个组里，我也只算一次。"
        case .priority:
            return "有没有几位要多留意的？他们有值得看的新动态，我会尽早告诉你。也可以先跳过。"
        case .time:
            return "每天早报想几点收到？在对话里说「早上 8 点半」这样的时间就行。"
        case .pushCode:
            return "好，每天 **\(reportTime)** 见。想在微信里也收早报和重点提醒，扫一下微信 Clawbot 绑定码。**2 分钟内有效**。"
        case .pushExpired:
            return "微信推送码过期了。可以换一张，也可以先在这里看早报。"
        case .offline:
            return "微信 **「\(account)」** 掉线了。好友、重点名单和 **\(reportTime)** 早报都留着，点一下确认就能接着来。"
        case .fastConfirm:
            return "确认发到手机微信了。去微信点一下 **「确认登录」**，回来就能接着用。"
        case .fastFailed:
            return "刚才没收到微信的确认。再试一次，或者换扫码连回去。"
        case .active:
            return ""
        }
    }
}
