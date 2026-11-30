import type { AiTextMessage, ConfirmedSend } from './contract';
import { customers, initialGoals, initialTags, leads, tags } from './data';
import type { Customer, Goal, Lead } from './data';

export type ReportScene = 'rich' | 'quiet' | 'day4' | 'vip';
export interface Preferences {
  wxConnected: boolean;
  pushBound: boolean;
  douyinAuthed: boolean;
  reportTime: string;
  monitoringPaused: boolean;
  tagIds: string[];
  customers: Customer[];
  goals: Goal[];
  persona: string;
  liked: string[];
  sent: (ConfirmedSend & { deliveredAt: number; liked: boolean })[];
}

const storageKey = 'soker-muse-preview-v1';

export function loadPreferences(): Preferences {
  const defaults: Preferences = {
    wxConnected: true, pushBound: true, douyinAuthed: true, reportTime: '08:30', monitoringPaused: false,
    tagIds: [...initialTags], customers: structuredClone(customers), goals: structuredClone(initialGoals),
    persona: '江浙沪制造业老板 · 出海/电价/ERP · 七座车家用', liked: [], sent: []
  };
  try {
    const saved = localStorage.getItem(storageKey);
    if (saved) return { ...defaults, ...JSON.parse(saved) };
  } catch {
    // Some browsers disable storage for local files. The current session still works.
  }
  return defaults;
}

export function savePreferences(preferences: Preferences) {
  try {
    localStorage.setItem(storageKey, JSON.stringify(preferences));
  } catch {
    // Keep the current session usable when the browser does not offer persistent storage.
  }
}

export function scopeCount(preferences: Preferences, tagIds = preferences.tagIds) {
  const tagged = new Set(tags.filter(tag => tagIds.includes(tag.id)).flatMap(tag => tag.members));
  return tagged.size + preferences.customers.filter(customer => customer.transferred).length;
}

function priority(preferences: Preferences, phrases: string[], persona = false) {
  const active = preferences.goals.filter(goal => goal.status === 'active');
  const matched = active.filter(goal => phrases.some(phrase => goal.keywords.some(keyword => keyword.includes(phrase))));
  const explicit = matched.filter(goal => !initialGoals.some(initial => initial.id === goal.id));
  const profile = persona ? phrases.filter(phrase => preferences.persona.includes(phrase)).length : 0;
  return explicit.length * 12 + matched.length + profile;
}

export function rankedLeads(preferences: Preferences): Lead[] {
  return [...leads].sort((left, right) => priority(preferences, right.keywords, true) - priority(preferences, left.keywords, true));
}

export function acquisitionCopy(preferences: Preferences, firstRun = false) {
  const ranked = rankedLeads(preferences);
  const hits = ranked.filter(lead => lead.keywords.some(keyword => preferences.persona.includes(keyword)));
  const explicit = ranked.filter(lead => priority(preferences, lead.keywords) >= 12);
  const shown = hits.length || explicit.length ? ranked.filter(lead => hits.includes(lead) || explicit.includes(lead)) : ranked;
  const starter = firstRun ? '连上啦！' : '';
  const profileContext = hits.length || explicit.length ? '' : '这轮样例里没有符合新画像的线索。先把已有样例放这儿，方便你参考。\n\n';
  return {
    text: `${starter}${profileContext}刚在抖音评论区替你转了一圈，捞出 **${shown.length} 条活线索**（顺手把 19 条同行引流和凑热闹的刷掉了）：

${shown.map(lead => `- **${lead.handle}**（${lead.intent}）${lead.evidence}`).join('\n')}

要我先给 **${shown[0].handle}** 拟句话破冰吗？**先发你过目，你点头我才发**。加上微信了也告诉我一声，我帮你转去「养客」里盯着。`,
    trace: {
      summary: `已扫评论区 · 跳过 19 条引流 · 留下 ${shown.length} 条线索`,
      steps: ['按找客画像和活跃目标筛选相关评论', '跳过同行引流与低意向围观', '按当前目标和原话中的需求强度排序']
    }
  };
}

const richItems = [
  { keywords: ['周明', '东南亚', '越南', '出海', '制造'], text: '**周明转了出海长文**：配文愁明年东南亚建厂隐性账，我替你把正文啃完了，核心卡在 **越南电价涨 18%** 和 **本地 ERP 税务审计**' },
  { keywords: ['陈雨桐', '自驾', '汽车', '补电', '七座'], text: '**陈雨桐问补电**：下周带娃自驾往北，问哪段下高速好补电。这时候递个定位正合适' }
];

export function reportCopy(scene: ReportScene, preferences: Preferences): Pick<AiTextMessage, 'text' | 'trace'> {
  const count = scopeCount(preferences);
  if (scene === 'quiet') {
    return { text: `早，昨晚关注的 **${count} 位** 客户里没啥正经商机（4 条硬广我直接跳过了），不过挑出两个挺有意思的小彩蛋：

- **王总又去海钓“空军”了**：配文嘴硬说「今天鱼口不错，就是风太大」，放大看他桶里干干净净的。老客之间开句这种玩笑，比发十条节日群发管用
- **今早冷空气刷屏**：圈里已经有 **3 位客户** 在转降温段子和吐槽早起难，今天跟人搭话顺嘴聊两句天气，比直接问「最近忙不忙」自然多了

今天不用绷着刷朋友圈。要不要我给王总点个赞，或者先拟三句玩笑话你看看？` };
  }
  if (scene === 'day4') {
    const items = [
      { keywords: ['周明', '电价', '制造', '出海'], text: '**制造大客户 · 周明**：连着 3 天点赞东南亚电价和税务审计的视频号，可以用现成的越南成本测算表开场' },
      { keywords: ['林疏影', '老客', '期末'], text: '**已成交老客 · 林疏影**：45 天没联系，昨晚发了句娃期末升学的感叹。顺着孩子的近况轻巧夸一句就能暖场' }
    ].sort((a, b) => priority(preferences, b.keywords) - priority(preferences, a.keywords));
    return {
      text: `连着 3 天大伙儿朋友圈都静悄悄的，像约好了一起潜水一样。我把这 4 天大家 **暗戳戳在关注的事** 拢了一下：

${items.map(item => '- ' + item.text).join('\n')}

背景和切入点都备好了，今天先去跟哪一位搭话？`,
      trace: { summary: '对照 4 天动态 · 按客户分组提取 2 个切入点', steps: ['核对连续 3 天没有即时商机', '合并重复的互动信号', '找每组能自然接上的话题'] }
    };
  }
  if (scene === 'vip') {
    const goal = preferences.goals.find(item => item.status === 'active' && item.keywords.some(keyword => keyword.includes('周明')));
    const relevant = goal ? `这正好撞在你「${goal.title}」的目标上` : '这两笔成本正好是我们擅长帮忙拆的';
    return { text: `叮，重点客户 **周明** 刚发朋友圈了，转了篇《东南亚建厂隐性成本复盘》，配文一句「明年预算要重算了」。

我把正文速读完了，真正卡他的就是 **越南电价涨 18%** 和 **本地 ERP 税务审计**。

${relevant}，要我先拟三条评论给你看吗？` };
  }

  const ranked = [...richItems].sort((a, b) => priority(preferences, b.keywords) - priority(preferences, a.keywords));
  const latest = preferences.sent.at(-1)?.target;
  const followup = latest ? `\n\n上次聊过的 **${latest}** 我也记着，等有了新回复再告诉你。` : '';
  return {
    trace: {
      summary: `已扫完 ${count} 位客户动态 · 啃完 1 篇长文 · 跳过 5 条硬广`,
      steps: [
        `扫描 ${count} 位关注客户的近期动态，过滤掉 5 条公司硬广`,
        '读完周明转发的出海长文，提炼电价与税务审计卡点',
        '优先保留回复过你的人，再按目标筛选能自然互动的动态'
      ]
    },
    text: `早，周六（11月28日）朋友圈替你扫完啦，有 3 件真事值得动一动：

- **赵景明回了你**：说周日在城里，念叨着想量量后车门能开多大（这基本就是把门敞开等你约了）
${ranked.map(item => '- ' + item.text).join('\n')}

顺带一乐：昨晚 5 条硬广直接跳过。倒是 **王总** 又去海钓“空军”了还嘴硬说风大，空了也能顺嘴逗他一句。${followup}

要不要顺手给这几位点个赞，或者先帮谁拟句评论/私信看看？**放心，评论我都先发你过目，你点头我才发**，直接回我一句就行。`
  };
}

export const reportTargets: Record<ReportScene, string[]> = {
  rich: ['zhou', 'chen', 'wang'], quiet: ['wang'], day4: ['zhou', 'lin'], vip: ['zhou']
};

export const article = {
  text: `《东南亚建厂隐性成本复盘》里，真正要一起算的是两笔账：

- **电费**：样例厂预估按原来的工业电价做，实际结算上涨 **18%**。做测算时适合单列高峰用电与涨价情景。
- **税务审计**：本地 ERP 的出入库流水需要和发票、报税记录对得上。从上线前就把字段和凭证对齐，比补账更省事。

跟周明开口，可以先问他现在在算哪一条线，顺手递一份电费和税务分列的测算框架。`,
  trace: { summary: '读完 1 篇长文 · 提取 2 个可聊的成本卡点', steps: ['核对电价变动是样例厂数据', '找出税务审计对 ERP 的具体要求', '把两项成本转为可问的问题'] }
};
