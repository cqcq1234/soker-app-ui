export const expressions = {
  normal: { css: 'watching', label: '日常微笑', icon: '😊', status: '一切安稳', hint: '日常巡航与待机' },
  magnifier: { css: 'magnifier', label: '举放大镜', icon: '🔍', status: '举着放大镜查资料…', hint: '查资料、读长文、巡逻' },
  laugh: { css: 'laugh', label: '哈哈大笑', icon: '😆', status: '哈哈哈太逗了！', hint: '哈哈、逗一下' },
  facepalm: { css: 'facepalm', label: '捂脸害羞', icon: '🙈', status: '哎呀，我来救场', hint: '尴尬、同步中断' },
  starry: { css: 'alert', label: '星星眼', icon: '🤩', status: '哇塞，有大机会！', hint: '拿下、重点提醒' },
  celebrate: { css: 'celebrate', label: '眯眼庆祝', icon: '✨', status: '搞定啦 ✓', hint: '完成点赞、发送或目标' },
  curious: { css: 'curious', label: '歪头疑惑', icon: '🤔', status: '让我想想这个问题…', hint: '为什么、怎么回事' },
  sweat: { css: 'sweat', label: '擦汗安慰', icon: '😅', status: '辛苦啦，琐事交给我', hint: '太累、头疼、焦虑' }
} as const;

export type Mood = keyof typeof expressions;

export function moodFor(text: string): Mood | undefined {
  if (/哈哈|笑死|好玩|逗一下|开玩笑/.test(text)) return 'laugh';
  if (/尴尬|太尬|搞砸|捂脸|丢人/.test(text)) return 'facepalm';
  if (/拿下|成交了|约到了|太棒/.test(text)) return 'starry';
  if (/好累|太累|太忙|头疼|难搞|焦虑/.test(text)) return 'sweat';
  if (/为什么|怎么回事|[？?]/.test(text)) return 'curious';
  if (/查资料|分析|看看|扫一圈/.test(text)) return 'magnifier';
}
