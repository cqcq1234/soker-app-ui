import { confirmDraft, explicitChoice } from './contract';
import type { AiTextMessage, AiWaitingMessage, ChatTab, Draft, Message, Tab, UserMessage } from './contract';
import { drafts, leads, tags } from './data';
import type { DraftKey, Goal, Lead } from './data';
import { acquisitionCopy, article, loadPreferences, reportCopy, reportTargets, savePreferences, scopeCount } from './demo';
import type { ReportScene } from './demo';
import { useIcons } from './icons';
import { expressions, moodFor } from './mood';
import type { Mood } from './mood';
import { DRAFT_CONFIRMATION, readModelOutput } from './prompt';
import { action, escapeHtml, formatSeconds, markdown, renderGoals, renderMessage, sampleQr, updateWaiting } from './render';
import { createActions, parseTime, WechatFlow } from './wechat';
import { advance, isExecution } from './work';
import type { Task, TaskSpec } from './work';

function element<T extends HTMLElement = HTMLElement>(id: string) {
  return document.getElementById(id) as T;
}

const viewport = element('main-viewport');
const input = element<HTMLInputElement>('chat-input');
const sheet = element<HTMLDialogElement>('sheet');
const sheetContent = element('sheet-content');
const avatar = element('btn-avatar');
const preferences = loadPreferences();
const streams: Record<ChatTab, Message[]> = { huoke: [], yangke: [] };
const pendingDrafts: Partial<Record<ChatTab, { draft: Draft; key: DraftKey }>> = {};
const scrollPositions: Record<Tab, number> = { huoke: 0, yangke: 0, goals: 0 };
const inputDrafts: Record<Tab, string> = { huoke: '', yangke: '', goals: '' };
const tabNames: Record<Tab, string> = { huoke: '获客', yangke: '养客', goals: '目标' };
const placeholders: Record<Tab, string> = {
  huoke: '说说想找谁，或让我拟句破冰私信…',
  yangke: '想给谁拟评论，或顺手点个赞…',
  goals: '发一句话，交代我一个新目标…'
};
const renderedMarkup = new WeakMap<HTMLElement, string>();
let activeTab: Tab = 'yangke';
let renderedTab: Tab | undefined;
let reportScene: ReportScene = 'rich';
let quietDays = 0;
let unreadLeads = true;
let task: Task | undefined;
let finishing = false;
let mood: { expression: Mood; status: string; until: number } | undefined;
let toastTimer: number | undefined;
let scene = '';
let sequence = 0;

function id() {
  return `m-${Date.now()}-${++sequence}`;
}

function ai(text: string, trace?: AiTextMessage['trace']): AiTextMessage {
  return { id: id(), role: 'ai', text, trace, traceOpen: false };
}

function user(tab: ChatTab, text: string): UserMessage {
  const message: UserMessage = { id: id(), role: 'user', text };
  streams[tab].push(message);
  return message;
}

function update(follow = false) {
  savePreferences(preferences);
  render(follow);
}

const wechat = new WechatFlow(preferences, streams.yangke, {
  id, update, write: ai, say: text => user('yangke', text), busy: () => Boolean(task),
  start: startTask, mood: setMood
});

function toast(text: string) {
  const node = element('toast');
  node.textContent = text;
  node.hidden = false;
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => { node.hidden = true; }, 2500);
}

function setMood(expression: Mood, status: string = expressions[expression].status, duration = 2000) {
  mood = { expression, status, until: Date.now() + duration };
  renderAvatar();
}

function restingStatus() {
  if (activeTab === 'goals') return `盯着 ${preferences.goals.filter(goal => goal.status === 'active').length} 个目标`;
  if (activeTab === 'huoke') return preferences.douyinAuthed ? '抖音巡逻 · 正在找客' : '未授权抖音';
  if (wechat.status) return wechat.status;
  if (!preferences.wxConnected) return '未连接微信';
  if (preferences.monitoringPaused) return '养客已暂停';
  return `留意 ${scopeCount(preferences)} 位 · 一切安稳`;
}

function renderAvatar() {
  const current = mood && Date.now() < mood.until ? mood : undefined;
  const currentTask = task?.waiting;
  const crossing = Boolean(task && task.origin !== activeTab);
  const relay = Boolean(crossing && task && isExecution(task.kind));
  const workingExpression = task && (task.kind === 'think' || task.kind === 'douyin') ? 'magnifier' : undefined;
  const expression = current?.expression ?? workingExpression ?? (
    activeTab === 'yangke' && !preferences.wxConnected && wechat.phase === 'connect' && scene === 'reconnect' ? 'facepalm' : 'normal'
  );
  const cssMood = current ? expressions[expression].css
    : task?.kind === 'douyin' && workingExpression ? 'hunting'
      : expression === 'normal' && activeTab === 'goals' ? 'goal' : expressions[expression].css;
  if (avatar.dataset.expression !== expression) {
    avatar.dataset.expression = expression;
    for (const key of Object.keys(expressions)) {
      document.getElementById('expr-' + key)?.setAttribute('display', key === expression ? 'inline' : 'none');
    }
  }
  avatar.className = 'mascot-wrap tactile mood-' + cssMood;
  element('alert-ring').hidden = expression !== 'starry';
  const ring = document.getElementById('avatar-progress-svg')!;
  ring.toggleAttribute('hidden', !relay);
  document.getElementById('avatar-progress-circle')!.setAttribute('stroke-dashoffset', String(182.2 * (1 - (currentTask?.pct ?? 0) / 100)));
  const status = relay && task ? `${task.label} ${task.waiting.pct}%`
    : current?.status ?? task?.label ?? restingStatus();
  const caption = element('avatar-sub');
  if (caption.textContent !== status) caption.textContent = status;
  const offline = activeTab === 'yangke' ? !preferences.wxConnected : activeTab === 'huoke' && !preferences.douyinAuthed;
  element('status-dot').className = 'status-dot dot-pulse' + (task ? ' working' : offline ? ' offline' : '');
}

function render(follow = false) {
  const tabChanged = activeTab !== renderedTab;
  const previousScroll = viewport.scrollTop;
  if (tabChanged) {
    viewport.replaceChildren();
    viewport.setAttribute('aria-label', tabNames[activeTab]);
    if (activeTab !== 'goals') {
      const list = document.createElement('div');
      list.className = 'chat-list';
      list.setAttribute('role', 'log');
      list.setAttribute('aria-label', tabNames[activeTab] + '对话');
      viewport.append(list);
    }
  }

  if (activeTab === 'goals') {
    viewport.innerHTML = renderGoals(preferences.goals);
  } else {
    const list = viewport.firstElementChild!;
    const kept = new Map(Array.from(list.children, child => [(child as HTMLElement).dataset.messageId!, child as HTMLElement]));
    for (const [position, message] of streams[activeTab].entries()) {
      let row = kept.get(message.id);
      if (!row) {
        row = document.createElement('div');
        row.dataset.messageId = message.id;
        if (position >= list.childElementCount && !tabChanged) row.classList.add('msg-spring');
      }
      kept.delete(message.id);
      row.classList.add('message-row', message.role === 'time' ? 'time' : message.role === 'user' ? 'user' : 'soker');
      row.dataset.messageRole = message.role;
      row.classList.toggle('is-finishing', finishing && task?.anchor === message.id);
      const markup = renderMessage(message, {
        sync: task?.kind === 'sync' ? task.waiting : undefined, syncId: wechat.syncId,
        qrSeconds: wechat.seconds(message.id), qrVersion: wechat.codeVersion(message.id)
      });
      // Progress ticks update existing nodes, keeping the SVG choreography uninterrupted.
      const stableMarkup = message.role === 'ai_waiting' && row.childElementCount > 0;
      const stableSync = message.role === 'ai_sync_scope' && task?.anchor === message.id && row.querySelector('[data-wait]');
      if (!stableMarkup && !stableSync && renderedMarkup.get(row) !== markup) {
        row.innerHTML = markup;
        renderedMarkup.set(row, markup);
      }
      const current = list.children[position];
      if (current !== row) list.insertBefore(row, current ?? null);
    }
    for (const row of kept.values()) row.remove();
    if (task?.origin === activeTab) updateWaiting(viewport, task.waiting);
  }

  renderedTab = activeTab;
  if (follow && activeTab !== 'goals') viewport.scrollTop = viewport.scrollHeight;
  else if (tabChanged) viewport.scrollTop = scrollPositions[activeTab];
  else viewport.scrollTop = previousScroll;

  for (const button of document.querySelectorAll<HTMLElement>('[data-tab]')) {
    button.setAttribute('aria-pressed', String(button.dataset.tab === activeTab));
  }
  for (const button of document.querySelectorAll<HTMLElement>('[data-scene]')) {
    button.setAttribute('aria-pressed', String(button.dataset.scene === scene));
  }
  element('badge-huoke').hidden = !unreadLeads || !preferences.douyinAuthed;
  element('badge-goals').textContent = String(preferences.goals.filter(goal => goal.status !== 'done').length);
  element('status-clock').textContent = activeTab === 'yangke' && wechat.phase !== 'idle'
    ? '09:10' : activeTab === 'huoke' ? '10:05' : reportScene === 'vip' ? '14:22' : preferences.reportTime;
  input.placeholder = placeholders[activeTab];
  renderAvatar();
}

function switchTab(tab: Tab) {
  if (activeTab !== tab) {
    scrollPositions[activeTab] = viewport.scrollTop;
    inputDrafts[activeTab] = input.value;
    activeTab = tab;
    input.value = inputDrafts[tab];
    syncComposer();
  }
  if (tab === 'huoke') unreadLeads = false;
  render();
}

function startTask(spec: TaskSpec): AiWaitingMessage {
  const waiting: AiWaitingMessage = { id: id(), role: 'ai_waiting', kind: spec.kind, pct: 0, caption: spec.steps[0] };
  if (isExecution(spec.kind)) {
    waiting.allSteps = spec.steps.map(text => ({ text }));
    waiting.stepIdx = 0;
  }
  if (!spec.anchor) streams[spec.origin].push(waiting);
  task = { ...spec, waiting, startedAt: Date.now() };
  render(activeTab === spec.origin);
  return waiting;
}

function replaceWait(tab: ChatTab, text: string, trace?: AiTextMessage['trace']) {
  // Each callback runs synchronously when its transient message is replaced.
  const row = ai(text, trace);
  streams[tab].splice(completionIndex ?? streams[tab].length, 0, row);
}

let completionIndex: number | undefined;
function taskTick() {
  if (!task || finishing) return;
  const running = task;
  const done = advance(running, Date.now());
  if (activeTab === running.origin) updateWaiting(viewport, running.waiting);
  if (!done) return;
  finishing = true;
  const rowId = running.anchor ?? running.waiting.id;
  viewport.querySelector(`[data-message-id="${rowId}"]`)?.classList.add('is-finishing');
  window.setTimeout(() => {
    // A reader who scrolled up keeps their place.
    const atEnd = activeTab === running.origin && viewport.scrollHeight - viewport.scrollTop - viewport.clientHeight < 38;
    const list = streams[running.origin];
    const index = list.findIndex(message => message.id === running.waiting.id);
    completionIndex = index < 0 ? undefined : index;
    if (index >= 0) list.splice(index, 1);
    task = undefined;
    finishing = false;
    running.finish();
    completionIndex = undefined;
    update(atEnd);
  }, 260);
}

function nextReport(which: ReportScene, reset: boolean, tomorrow = false) {
  if (reset) streams.yangke.splice(0);
  reportScene = which;
  if (which === 'rich') quietDays = 0;
  if (which === 'quiet') quietDays = tomorrow ? quietDays + 1 : 1;
  if (which === 'day4') quietDays = 4;
  const timestamp = which === 'vip' ? '刚刚 14:22' : `${which === 'day4' ? '第 4 天 · ' : tomorrow ? '次日 ' : '今天 '}${preferences.reportTime}`;
  const report = reportCopy(which, preferences);
  streams.yangke.push({ id: id(), role: 'time', text: timestamp }, ai(report.text, report.trace));
  if (which === 'vip') setMood('starry', '重点客户有新动态', 2400);
  if (which === 'quiet') setMood('laugh', '王总又去海钓啦', 1900);
}

function initializeLeads() {
  const messages = streams.huoke;
  messages.splice(0);
  messages.push({ id: id(), role: 'time', text: '今天 10:05' });
  if (preferences.douyinAuthed) {
    const copy = acquisitionCopy(preferences);
    messages.push(ai(copy.text, copy.trace));
  } else {
    messages.push(createActions(id(), `还没连抖音呢。授权后，我会每天从 **同行视频评论区和同城热点** 里找客户：

- **只推活线索**：带上对方原话和为什么值得聊
- **加上微信就能交给养客**：告诉我一声，我把线索转过去`, [{
      label: '授权抖音账号开始找客', action: 'douyin-auth', doneText: '已模拟授权抖音', sub: '使用公开互动样例'
    }]));
  }
}

function scanLeads(firstRun = false) {
  if (task) return reply('huoke', '手头这件事还在跑，等它做完我再去扫评论区。');
  startTask({
    origin: 'huoke', kind: 'douyin', label: '抖音巡逻中', duration: 4800,
    steps: ['沿着找客画像扫评论区…', '把同行引流和水军筛掉…', '核对原话，挑出值得聊的人…'],
    finish: () => {
      const copy = acquisitionCopy(preferences, firstRun);
      replaceWait('huoke', copy.text, copy.trace);
      unreadLeads = activeTab !== 'huoke';
      setMood('starry', '捞到活线索啦', 2000);
    }
  });
}

function selectScene(next: string) {
  const tab: ChatTab = next === 'leads' || next === 'douyin-auth' ? 'huoke' : 'yangke';
  if (task?.origin === tab) return toast('这条对话还有任务在跑，可以先切 Tab 看看。');
  scene = next;
  mood = undefined;
  delete pendingDrafts[tab];
  switchTab(tab);
  if (next === 'fresh' || next === 'reconnect' || next === 'reuse') {
    wechat.begin(next);
  } else if (next === 'leads' || next === 'douyin-auth') {
    preferences.douyinAuthed = next === 'leads';
    initializeLeads();
    update(true);
  } else if (wechat.phase !== 'idle') {
    toast('完成当前微信绑定后，就能看早报。');
  } else if (!preferences.wxConnected) {
    wechat.begin('reconnect');
  } else {
    nextReport(next as ReportScene, true);
    update(true);
  }
}

function reply(tab: ChatTab, text: string, trace?: AiTextMessage['trace']) {
  streams[tab].push(ai(text, trace));
  update(activeTab === tab);
}

function prepareDraft(tab: ChatTab, key: DraftKey, tone?: 'short' | 'casual', option?: number) {
  if (task) return reply(tab, '这件事还在跑，做完我再帮你拟。');
  const sample = drafts[key];
  const current = pendingDrafts[tab];
  const base = tone && current?.key === key ? current.draft.choices : sample.choices;
  const revised = base.map((item, index) => ({ ...item, text: tone && (option === undefined || index === option) ? sample[tone][index] : item.text }));
  const trace = {
    summary: tone ? '已按你的要求重写草稿' : '对照客户原话 · 拟了 3 种口吻',
    steps: ['核对对方和原动态', '把语气调到适合这段关系', '整理三句可供过目的草稿']
  };
  const intro = tone ? `好，${option === undefined ? '这三句' : '第 ' + (option + 1) + ' 句'}${tone === 'short' ? '压短一点' : '说随意一点'}。下面是更新后的三句：` : sample.intro;
  const parsed = readModelOutput({ text: intro, choices: revised, trace }, 'draft');
  const draft: Draft = {
    id: id(), tab, target: sample.target, channel: sample.channel, targetId: 'targetId' in sample ? sample.targetId : undefined,
    intro: parsed.text, choices: parsed.choices!
  };
  const question = DRAFT_CONFIRMATION + (draft.channel === '朋友圈评论' ? '，顺手把赞也点了。' : '。');
  const body = `${draft.intro}\n\n${draft.choices.map((choice, index) => `- **${index + 1}. ${choice.tag}**　${choice.text}`).join('\n')}\n\n${question}`;
  const ready = () => {
    pendingDrafts[tab] = { draft, key };
    replaceWait(tab, body, parsed.trace);
  };
  delete pendingDrafts[tab];
  if (tone) {
    pendingDrafts[tab] = { draft, key };
    return reply(tab, body, parsed.trace);
  }
  startTask({
    origin: tab, kind: 'think', label: '正在拟话术', duration: 4000,
    steps: ['回看对方的原话…', '想想用什么口吻最自然…', '整理 3 句给你挑…'], finish: ready
  });
}

function sendReviewedDraft(tab: ChatTab, message: UserMessage) {
  const pending = pendingDrafts[tab];
  if (!pending) return reply(tab, '还没有待确认的草稿。先告诉我想给谁拟句评论或私信。');
  const command = confirmDraft(pending.draft, tab, message);
  if (!command || preferences.sent.some(receipt => receipt.draftId === command.draftId)) return;
  if (task) return reply(tab, '上一件事还在跑，做完后再回我一次要发哪一句。');
  const isComment = command.channel === '朋友圈评论';
  if (tab === 'yangke' ? !preferences.wxConnected : !preferences.douyinAuthed) {
    return reply(tab, '要先在左上角连上账号。这句草稿留在这里，连好后再告诉我发哪一句。');
  }
  delete pendingDrafts[tab];
  const targetId = pending.draft.targetId;
  const addLike = Boolean(command.like && targetId && !preferences.liked.includes(targetId));
  startTask({
    origin: tab, kind: 'comment', label: isComment ? '评论发送中' : '消息发送中', duration: 6500,
    steps: [
      `找到 ${command.target} 的${command.channel}位置`,
      `填入第 ${command.option + 1} 句，核对原文`,
      addLike ? '发出评论，顺手点赞' : '送出这句，核对送达状态'
    ],
    finish: () => {
      preferences.sent.push({ ...command, deliveredAt: Date.now(), liked: addLike });
      if (addLike) preferences.liked.push(targetId!);
      replaceWait(tab, `好嘞，第 ${command.option + 1} 句已经在演示里发给 **${command.target}** 了${addLike ? '，赞也顺手点好了' : ''}。`);
      setMood('celebrate', addLike ? '发出并点赞啦 ✓' : '发出啦 ✓');
    }
  });
}

const likePattern = /点(?:一[下个]|个)?赞|点赞/;
const negativeAction = /不要|别|不用|先不|暂不|还[没未]|没加|不必|不想|取消|尚未|等等/;
function runLike(text: string) {
  if (!preferences.wxConnected) return reply('yangke', '微信还没连上。点左上角连接一下就行。');
  if (task) return reply('yangke', '手头这件事跑完就轮到点赞，稍后再跟我说一声。');
  const named = preferences.customers.filter(customer => text.includes(customer.name) || (customer.id === 'zhou' && text.includes('周总')));
  const context = reportTargets[reportScene];
  const contextual = /这(?:几|两|三|些)位|这(?:几|两|三|些)条|都|全部/.test(text)
    || (context.length === 1 && /这位|这条|给他|给她|^(?:帮我|顺手|请)?(?:点赞|点个赞)[。！!]*$/.test(text));
  if (!named.length && !contextual) return reply('yangke', '想给谁点个赞？告诉我名字，或者说「给这几位都点个赞」。');
  const ids = named.length ? named.map(customer => customer.id) : context;
  const eligible = ids.filter(key => reportTargets.rich.includes(key) || key === 'lin');
  if (!eligible.length) return reply('yangke', '我手里还没有这位客户可以点赞的动态。换一条试试？');
  const todo = eligible.filter(key => !preferences.liked.includes(key));
  if (!todo.length) return reply('yangke', '这几条之前已经赞过了，帮你记着呢。');
  const names = todo.map(key => preferences.customers.find(customer => customer.id === key)?.name).join('、');
  startTask({
    origin: 'yangke', kind: 'like', label: '点赞跑腿中', duration: 6400,
    steps: ['打开云端微信朋友圈', `找到 ${names} 的动态`, '挨个点亮赞，核对点赞状态'],
    finish: () => {
      preferences.liked.push(...todo);
      replaceWait('yangke', `好嘞，演示里已经替你给 **${names}** 点好赞啦。`);
      setMood('celebrate', '都点好赞啦 ✓');
    }
  });
}

function findLead(text: string): Lead {
  return leads.find(lead => text.includes(lead.keywords[0])) ?? leads[0];
}

function transferLead(lead: Lead) {
  const saved = preferences.customers.find(customer => customer.id === lead.id);
  if (saved) return reply('huoke', `**${lead.name}** 已经在养客名单里了，现在留意 **${scopeCount(preferences)} 位**。`);
  preferences.customers.unshift({ id: lead.id, name: lead.name, note: lead.note, on: true, transferred: true });
  setMood('celebrate', '已转入养客 ✓');
  reply('huoke', `搞定！已把 **${lead.name}** 转进「养客」重点名单。现在留意 **${scopeCount(preferences)} 位**，他有新动态我就第一时间叫你。`);
}

function addGoal(title: string, lead?: Lead): Goal {
  const goal: Goal = {
    id: lead ? 'goal-' + lead.id : id(), title, source: lead ? '来自获客 · 跨模块联动' : '刚刚新建 · 全链路盯盘',
    status: 'active', progressText: '刚启动 · 等下一条有用线索', progressPct: lead ? 15 : 0,
    nextAction: lead ? '先拟一句破冰话。加上微信后告诉我，我继续留意他的动态' : '把和目标相关的线索提到抖音巡逻、养客早报前面',
    cadence: lead ? '每 2 天提醒一次进展' : '每周复盘进展',
    keywords: lead ? [lead.keywords[0]] : [title],
    history: [{ role: 'ai', text: `已接下「${title}」。想调整方向或提醒节奏，直接跟我说。` }]
  };
  preferences.goals.unshift(goal);
  setMood('celebrate', '新目标已接单 ✓');
  update();
  return goal;
}

function changeGoal(goal: Goal, status: Goal['status']) {
  if (goal.status === status) return;
  goal.status = status;
  if (status === 'done') {
    goal.progressPct = 100;
    goal.progressText = '已达成';
    goal.history.push({ role: 'ai', text: '目标达成，恭喜！这条进展我帮你收好了。' });
    setMood('celebrate', '目标达成啦 ✓');
  } else {
    goal.history.push({ role: 'ai', text: status === 'paused' ? '好，先把这个目标暂停。' : '好，已恢复跟进这个目标。' });
  }
  update();
}

function receive(text: string) {
  if (activeTab === 'goals') {
    addGoal(text);
    viewport.scrollTop = 0;
    return;
  }
  const tab = activeTab;
  const message = user(tab, text);
  const reaction = moodFor(text);
  if (reaction) setMood(reaction, undefined, reaction === 'laugh' ? 2800 : 2300);

  if (explicitChoice(text)) return sendReviewedDraft(tab, message);

  const pending = pendingDrafts[tab];
  const revision = /随意|口语|自然一点|短一点|简短|精简|缩短/.test(text);
  if (pending && revision) {
    const token = text.normalize('NFKC').match(/第\s*([123一二三])\s*[句条]/)?.[1];
    const index = token === undefined ? undefined : /[1一]/.test(token) ? 0 : /[2二]/.test(token) ? 1 : 2;
    return prepareDraft(tab, pending.key, /短|精简/.test(text) ? 'short' : 'casual', index);
  }
  if (pending && /发吧|可以发|直接发|发第|别发|不要发|发送/.test(text)) {
    if (/^(?:别发了|不要发了|取消发送)[。！!]*$/.test(text)) {
      delete pendingDrafts[tab];
      return reply(tab, '好，这轮草稿先收起来。');
    }
    return reply(tab, '这轮草稿还留着。确定要发时，回我「发第 1 句」这样带编号的话就行。');
  }

  if (tab === 'huoke') {
    if (!preferences.douyinAuthed) return reply(tab, '先在对话里点「授权抖音账号开始找客」，连上后就能搜。');
    const lead = findLead(text);
    if (!negativeAction.test(text) && /已加微信|加上微信了|加了微信|转去?养客|转入养客/.test(text)) return transferLead(lead);
    if (!negativeAction.test(text) && /挂.{0,5}进目标|加入目标|挂.{0,6}目标|放进目标/.test(text)) {
      if (preferences.goals.some(goal => goal.id === 'goal-' + lead.id)) return reply(tab, `**${lead.name}** 已经挂进目标了。`);
      addGoal('本月跟进抖音线索 · ' + lead.name, lead);
      return reply(tab, `好，已经把 **${lead.name}** 挂进「目标」，每 2 天提醒你看看进度。`);
    }
    if (/拟|草稿|破冰|写.{0,5}句|起草/.test(text) && !negativeAction.test(text)) return prepareDraft(tab, lead.id as DraftKey);
    if (/画像|关键词|改找|想找|帮我找|找一些|找一批/.test(text) && !negativeAction.test(text)) {
      preferences.persona = text.replace(/^(?:把)?(?:找客|抖音)?画像(?:改成|换成|设为)?[：: ]*/u, '').trim() || text;
      savePreferences(preferences);
      return scanLeads();
    }
    if (/巡逻|线索|搜一|扫一|再找/.test(text) && !negativeAction.test(text)) return scanLeads();
    return reply(tab, '想找什么样的客户，告诉我地区、行业和需求就行。要给现有线索拟句话，也可以直接叫他的名字。');
  }

  if (wechat.phase === 'time') {
    const time = parseTime(text);
    if (time) return wechat.chooseTime(time);
    if (/点|时间|[：:]/.test(text)) return reply(tab, '我还没读到有效的时间。试试「7点半」或「08:30」。');
  }
  if (wechat.phase !== 'idle') return reply(tab, '接着完成上面这一步，我就能继续帮你留意客户。');
  if (/改.{0,3}时间|几点发.{0,3}早报|早报时间|早报.{0,8}(?:点|[:：])/.test(text)) {
    wechat.askTime();
    const time = parseTime(text);
    if (time) wechat.chooseTime(time);
    return;
  }
  if (!negativeAction.test(text) && /绑.{0,3}推送|连接微信推送/.test(text) && preferences.wxConnected) return wechat.requestPush();
  if (/改名单|改分组|改.{0,3}标签/.test(text)) {
    render(true);
    return openScope('');
  }
  if (/暂停.{0,6}养客|暂停一下|^暂停[。！!]*$/.test(text)) {
    preferences.monitoringPaused = true;
    return reply(tab, '好，先暂停养客。想继续时跟我说一声。');
  }
  if (/恢复养客|继续养客|恢复监控/.test(text)) {
    preferences.monitoringPaused = false;
    return reply(tab, '好，已经恢复关注客户动态。');
  }
  if (/第\s*[4四]\s*天|看早报|今天早报|次日早报/.test(text)) {
    if (!preferences.wxConnected) return reply(tab, '微信目前还没连上。连上后再来找我看早报。');
    if (preferences.monitoringPaused) return reply(tab, '养客暂停中。可以先说「恢复养客」。');
    const tomorrow = text.includes('次日');
    const quietRun = tomorrow && quietDays > 0;
    const which = /第\s*[4四]\s*天/.test(text) || (quietRun && quietDays === 3) ? 'day4' : quietRun ? 'quiet' : 'rich';
    nextReport(which, false, tomorrow);
    return update(true);
  }
  const draftRequest = /拟|草稿|写.{0,5}句|起草|暖个场|逗一下/.test(text);
  if (!negativeAction.test(text) && draftRequest) {
    const key: DraftKey | undefined = /周明|周总|出海/.test(text) ? 'zhou'
      : /王总|海钓|空军|逗一下/.test(text) ? 'wang'
        : /陈雨桐|补电/.test(text) ? 'chen'
          : /赵景明|赵总/.test(text) ? 'zhao' : /林疏影|暖场/.test(text) ? 'lin' : undefined;
    return key ? prepareDraft(tab, key) : reply(tab, '想给哪位拟？告诉我名字就行。');
  }
  if (likePattern.test(text) && !negativeAction.test(text) && !/[?？]|能不能|可以吗|是不是|要不要|如果|为什么|怎么/.test(text)) {
    return runLike(text);
  }
  if (/长文|文章|正文/.test(text) && /读|要点|分析|看看|说说/.test(text)) {
    if (task) return reply(tab, '等手头这件事做完，再帮你读这篇。');
    return void startTask({
      origin: tab, kind: 'think', label: '正在读长文', duration: 4300,
      steps: ['翻开文章正文…', '找电价和税务审计的关键数字…', '挑个能跟周明接上话的切入点…'],
      finish: () => replaceWait(tab, article.text, article.trace)
    });
  }
  const shortReply: Partial<Record<Mood, string>> = {
    laugh: '哈哈，偶尔聊点轻松的，客户也更愿意接话。',
    facepalm: '先别慌。把当时说的那句给我看看，我帮你想想怎么接回来。',
    starry: '哇，恭喜！要是已经拿下对应目标，可以去「目标」给它标个达成。',
    curious: '想弄清哪条动态？告诉我名字，我帮你翻翻背景。',
    sweat: '辛苦了。先歇口气，我帮你把最值得看的几条挑出来。'
  };
  reply(tab, (reaction && shortReply[reaction]) || '想让我给谁拟句评论、替谁点个赞，或者读读早报里的文章？直接跟我说就行。');
}

function syncComposer() {
  const filled = Boolean(input.value.trim());
  element('btn-send').hidden = !filled;
  element('btn-mic').hidden = filled;
}

function openSheet(title: string, contents: string) {
  element('sheet-title').textContent = title;
  sheetContent.innerHTML = contents;
  if (!sheet.open) sheet.showModal();
  positionSheet();
}

function positionSheet() {
  const shell = document.querySelector('.phone-shell')!.getBoundingClientRect();
  sheet.style.bottom = Math.max(0, window.innerHeight - shell.bottom) + 'px';
  sheet.style.maxHeight = Math.round(shell.height * .84) + 'px';
}

function card(label: string, detail: string, button = '') {
  return `<div class="sheet-card split"><div><strong>${escapeHtml(label)}</strong><span class="detail">${escapeHtml(detail)}</span></div>${button}</div>`;
}

function showSettings() {
  openSheet('授权与全局设置', `<div class="sheet-stack">
    ${card('抖音获客授权', preferences.douyinAuthed ? '已授权 · 按画像巡逻' : '未授权',
      action(preferences.douyinAuthed ? '断开' : '去授权', 'douyin-settings'))}
    ${card('微信连接', preferences.wxConnected ? '已连接 · 张航' : '待连接',
      action(preferences.wxConnected ? '断开连接' : '去连接', 'wx-settings'))}
    ${card('早报时间', '每天 ' + preferences.reportTime, action('聊一聊改时间', 'report-time'))}
    ${card('微信消息推送', preferences.pushBound && preferences.wxConnected ? '已绑定' : '待绑定',
      action(preferences.pushBound && preferences.wxConnected ? '查看推送码' : '去绑定', 'push-settings'))}
    ${card('关注分组', `留意 ${scopeCount(preferences)} 位客户`, action('修改', 'scope'))}
    <div class="sheet-card"><strong>本地演示</strong><div class="split">
      ${action('微信首绑', 'scene', 'fresh', 'link-button')}
      ${action('核对已有账号', 'scene', 'reuse', 'link-button')}
      ${action('断连重绑', 'scene', 'reconnect', 'link-button')}
    </div></div>
  </div>`);
}

function showCustomers() {
  openSheet('Soker 共享客户记忆', `<div class="sheet-stack">
    ${card('抖音找客画像', preferences.persona)}
    <p class="sheet-copy">留意 ${scopeCount(preferences)} 位客户。获客转入的线索会同步到这里。</p>
    ${preferences.customers.map(customer => card(customer.name, customer.note,
      `<span class="goal-state">${customer.on ? '重点盯' : '常规'}</span>`)).join('')}
  </div>`);
}

function showExpressions() {
  openSheet('Soker 的 8 种表情', `<div class="sheet-grid">${Object.entries(expressions).map(([key, expression]) => `
    <button type="button" class="sheet-card tactile" data-action="expression" data-id="${key}">
      <strong>${expression.icon} ${expression.label}</strong><span class="detail">${expression.hint}</span>
    </button>`).join('')}</div>`);
}

function openScope(anchor: string) {
  openSheet('按微信标签选关注客户', `<form id="scope-form" data-id="${escapeHtml(anchor)}" class="sheet-stack">
    <p class="sheet-copy">勾选要留意的分组。重叠的客户会自动合并。</p>
    ${tags.map(tag => `<label class="sheet-card check-row"><span>${tag.name}<span class="detail">${tag.members.length} 位</span></span>
      <input type="checkbox" name="tag" value="${tag.id}"${preferences.tagIds.includes(tag.id) ? ' checked' : ''}></label>`).join('')}
    <button type="submit" class="pill-button" id="scope-save">确认关注 ${scopeCount(preferences)} 位</button>
  </form>`);
}

function openVip() {
  openSheet('选择重点客户', `<form id="vip-form" class="sheet-stack">
    <p class="sheet-copy">有值得跟进的动态时，我会优先提醒你。</p>
    ${preferences.customers.map(customer => `<label class="sheet-card check-row"><span>${escapeHtml(customer.name)}<span class="detail">${escapeHtml(customer.note)}</span></span>
      <input type="checkbox" name="vip" value="${customer.id}"${customer.on ? ' checked' : ''}></label>`).join('')}
    <button type="submit" class="pill-button">记住重点客户</button>
  </form>`);
}

function goalChat(goal: Goal, initialFocus = false) {
  openSheet('和 Soker 聊目标', `
    <strong>${escapeHtml(goal.title)}</strong>
    <p class="sheet-copy">${escapeHtml(goal.cadence)}</p>
    <div class="goal-thread" role="log" aria-label="目标对话">${goal.history.map(message => `
      <div class="message-row ${message.role}"><div class="${message.role === 'user' ? 'user-bubble' : 'muse-bubble'}">
        ${message.role === 'ai' ? markdown(message.text) : escapeHtml(message.text)}
      </div></div>`).join('')}</div>
    <form id="goal-form" data-id="${goal.id}" class="goal-thread-form">
      <input id="goal-input" name="message" maxlength="350" type="text" aria-label="说说要怎么调整" placeholder="改策略、节奏，或暂停…" autocomplete="off">
      <button class="pill-button" type="submit">发送</button>
    </form>`);
  const thread = sheetContent.querySelector('.goal-thread')!;
  thread.scrollTop = thread.scrollHeight;
  if (initialFocus) element('goal-input').focus();
}

function adjustGoal(goal: Goal, text: string) {
  goal.history.push({ role: 'user', text });
  if (/^暂停|先暂停/.test(text)) changeGoal(goal, 'paused');
  else if (/^恢复|继续跟进/.test(text)) changeGoal(goal, 'active');
  else if (/^达成|已达成|标记达成/.test(text)) changeGoal(goal, 'done');
  else if (/每[天周月两二三四五六日]|节奏|几点|提醒/.test(text) && !/策略|关键词/.test(text)) {
    goal.cadence = text.replace(/^(?:节奏)?(?:改成|调整为|调整到|改为)[：: ]*/, '') || text;
    goal.history.push({ role: 'ai', text: `好，跟进节奏记成「${goal.cadence}」。` });
  } else {
    goal.nextAction = text;
    goal.keywords = [goal.title, text];
    goal.history.push({ role: 'ai', text: `行，下一步先按「${text}」走。相关线索会排到前面。` });
  }
  update();
  goalChat(goal, true);
}

function saveQr(codeId: string) {
  const code = wechat.getCode(codeId);
  if (code?.status !== 'active' || !wechat.seconds(codeId)) return;
  const svg = sampleQr(code.role === 'ai_push_qr', wechat.codeVersion(codeId));
  const url = URL.createObjectURL(new Blob([svg], { type: 'image/svg+xml' }));
  const download = document.createElement('a');
  download.href = url;
  download.download = 'Soker-演示二维码.svg';
  download.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
  toast('演示码已保存，可以转发到另一台设备。');
}

function setupButton(key: string) {
  if (activeTab === 'goals') return;
  const [messageId, buttonId] = key.split(':');
  const message = streams[activeTab].find(item => item.id === messageId);
  if (message?.role !== 'ai_actions') return;
  const button = message.buttons.find(item => item.id === buttonId);
  if (!button || button.done) return;
  if (activeTab === 'yangke' && wechat.handleButton(message, button)) return;
  if (button.action === 'douyin-auth' && activeTab === 'huoke') {
    if (task) return toast('等手头任务完成，就能开始授权巡逻。');
    button.done = true;
    preferences.douyinAuthed = true;
    user('huoke', '模拟授权，按我的画像帮我找客');
    savePreferences(preferences);
    scanLeads(true);
  }
  if (button.action === 'vip-picker' && wechat.activeOptions(messageId, 'vip')) openVip();
  if (button.action === 'report-enter' && wechat.phase === 'idle') {
    button.done = true;
    nextReport('rich', false);
    update(true);
  }
}

document.addEventListener('click', event => {
  const clicked = (event.target as Element).closest<HTMLButtonElement>('button');
  if (!clicked || clicked.disabled) return;
  if (clicked.dataset.tab) return switchTab(clicked.dataset.tab as Tab);
  if (clicked.dataset.scene) return selectScene(clicked.dataset.scene);
  const key = clicked.dataset.id ?? '';
  switch (clicked.dataset.action) {
    case 'close-sheet': return sheet.close();
    case 'scene': sheet.close(); return selectScene(key);
    case 'expression': sheet.close(); return setMood(key as Mood, undefined, key === 'celebrate' ? 2000 : 3300);
    case 'setup-button': return setupButton(key);
    case 'qr-expire': return wechat.expire(key, true);
    case 'qr-retry': return wechat.refreshCode(key);
    case 'qr-scan': return wechat.scanned(key);
    case 'qr-save': return saveQr(key);
    case 'push-skip': return wechat.finishPush(key, false);
    case 'push-bound': return wechat.finishPush(key, true);
    case 'account-confirm': return wechat.confirmAccount(key, false);
    case 'account-fail': return wechat.confirmAccount(key, true);
    case 'account-switch': return wechat.switchAccount(key);
    case 'sync-retry': return wechat.retrySync(key);
    case 'scope': return openScope(key);
    case 'pick-time': return wechat.chooseTime(clicked.dataset.time!, key);
    case 'report-time': sheet.close(); switchTab('yangke'); return wechat.askTime();
    case 'push-settings':
      sheet.close();
      if (!preferences.wxConnected) return selectScene('reconnect');
      switchTab('yangke');
      return wechat.requestPush();
    case 'wx-settings':
      sheet.close();
      if (wechat.phase !== 'idle' && !preferences.wxConnected) return switchTab('yangke');
      return selectScene(preferences.wxConnected ? 'reconnect' : 'fresh');
    case 'douyin-settings': sheet.close(); return selectScene('douyin-auth');
  }
  if (clicked.dataset.action?.startsWith('goal-')) {
    const goal = preferences.goals.find(item => item.id === key);
    if (!goal) return;
    if (clicked.dataset.action === 'goal-chat') return goalChat(goal);
    if (clicked.dataset.action === 'goal-done') return changeGoal(goal, 'done');
    if (clicked.dataset.action === 'goal-pause') return changeGoal(goal, goal.status === 'paused' ? 'active' : 'paused');
  }
});

document.addEventListener('submit', event => {
  const form = event.target as HTMLFormElement;
  event.preventDefault();
  if (form.id === 'composer') {
    const text = input.value.trim();
    if (!text) return;
    input.value = '';
    syncComposer();
    receive(text);
  }
  if (form.id === 'scope-form') {
    const selected = new FormData(form).getAll('tag').map(String);
    if (!selected.length) return;
    sheet.close();
    switchTab('yangke');
    wechat.finishScope(form.dataset.id ?? '', selected);
  }
  if (form.id === 'vip-form') {
    const selected = new Set(new FormData(form).getAll('vip').map(String));
    preferences.customers.forEach(customer => { customer.on = selected.has(customer.id); });
    sheet.close();
    wechat.finishVip();
  }
  if (form.id === 'goal-form') {
    const goal = preferences.goals.find(item => item.id === form.dataset.id);
    const text = String(new FormData(form).get('message') ?? '').trim();
    if (goal && text) adjustGoal(goal, text);
  }
});

sheet.addEventListener('change', event => {
  const form = (event.target as Element).closest<HTMLFormElement>('#scope-form');
  if (!form) return;
  const selected = new FormData(form).getAll('tag').map(String);
  const button = element<HTMLButtonElement>('scope-save');
  button.disabled = selected.length === 0;
  button.textContent = selected.length ? `确认关注 ${scopeCount(preferences, selected)} 位` : '至少选一个分组';
});
sheet.addEventListener('click', event => {
  if (event.target !== sheet) return;
  const rect = sheet.getBoundingClientRect();
  if (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom) sheet.close();
});
viewport.addEventListener('toggle', event => {
  const details = event.target as HTMLDetailsElement;
  if (activeTab === 'goals' || !details.classList.contains('trace')) return;
  const rowId = details.closest<HTMLElement>('[data-message-id]')?.dataset.messageId;
  const message = streams[activeTab].find(item => item.id === rowId);
  if (message?.role === 'ai') message.traceOpen = details.open;
}, true);
input.addEventListener('input', syncComposer);
input.addEventListener('keydown', event => {
  if (event.key === 'Enter' && (event.isComposing || event.keyCode === 229)) event.preventDefault();
});
element('btn-menu').addEventListener('click', showSettings);
element('btn-customers').addEventListener('click', showCustomers);
element('btn-expressions').addEventListener('click', showExpressions);
avatar.addEventListener('click', showExpressions);
element('btn-plus').addEventListener('click', () => {
  const examples = {
    yangke: ['帮我给周明拟句评论', '把这篇长文的要点讲讲', '帮我给这几位都点个赞'],
    huoke: ['再去抖音扫一圈', '给陈厂长拟句私信', '陈厂长已加微信，转去养客'],
    goals: ['每周约两位制造业老客面谈']
  }[activeTab];
  openSheet('可以这样跟我说', `<div class="sheet-stack">${examples.map(text =>
    action(text, 'insert-example', text, 'sheet-card')).join('')}</div>`);
});
sheet.addEventListener('click', event => {
  const button = (event.target as Element).closest<HTMLElement>('[data-action="insert-example"]');
  if (!button) return;
  input.value = button.dataset.id!;
  sheet.close();
  syncComposer();
  input.focus();
});
element('btn-mic').addEventListener('click', () => {
  toast('可以用系统键盘的听写，把想说的话填进输入框。');
  input.focus();
});
window.addEventListener('resize', () => { if (sheet.open) positionSheet(); });

useIcons(document);
initializeLeads();
if (preferences.wxConnected) {
  scene = 'rich';
  nextReport('rich', false);
  render(false);
} else {
  scene = 'reconnect';
  wechat.begin('reconnect');
}

window.setInterval(() => {
  wechat.tick();
  taskTick();
  renderAvatar();
  for (const countdown of viewport.querySelectorAll<HTMLElement>('[data-countdown]')) {
    const text = '有效期 ' + formatSeconds(wechat.seconds(countdown.dataset.countdown!));
    if (countdown.textContent !== text) countdown.textContent = text;
  }
}, 100);
