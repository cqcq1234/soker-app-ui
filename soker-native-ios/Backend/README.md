# 授权通道联调

网关以 `SOKER_PROVIDER_URL` 为上游基址。每次调用携带 Bearer `SOKER_PROVIDER_TOKEN` 和 `X-Soker-Installation`。上游按安装标识维护授权状态，微信与抖音的凭据保存在服务端。

| 请求 | 最小响应 |
| --- | --- |
| `POST challenges` | 接受 `kind`，返回 UUID 格式的 `id`、`kind`、二维码 `payload` 和 ISO 8601 的 `expires`。 |
| `GET challenges/{id}` | 返回 `status`，取值为 `pending`、`scanned`、`confirmed`、`expired` 或 `rejected`。 |
| `GET directory` | 返回 `contacts` 和 `groups`。字段与 App 中的 `Contact`、`ScopeTag` 一致。 |
| `GET snapshot` | 返回 `connected`、`moments`，以及可选的 `clawbotBound`、`clawbotMarkdown`、`douyinAuthorized`、`leads`、`proactiveEvents`。调度器按每条朋友圈的 `tags` 匹配关注范围。 |
| `POST douyin` | 授权确认后返回 `status: confirmed`。 |
| `POST interactions` | 依据请求中的 `key` 实现幂等，检查对象和动态当前是否可操作，返回 `delivered`、`duplicate`、`unavailable` 或 `rejected`。 |
| `POST notice` | 接受 `idempotencyKey` 与 `body`，微信确认送达后返回 `status: delivered`。 |

先用测试账号验证登录码和推送码分别确认，然后分别测试绑定、跳过两条路径。绑定分支要在 App 和微信确认同一份早报，跳过分支要在 App 确认早报。如果微信收件端采用纯文本，验证加粗、圆点列表的显示。真机启动步骤见上一级 README。
