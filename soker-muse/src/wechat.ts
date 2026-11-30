import type { ActionButton, AiTextMessage, AiWaitingMessage, Message, OnboardingMessage } from './contract';
import type { Preferences } from './demo';
import { scopeCount } from './demo';
import type { TaskSpec } from './work';

type SetupAction = { label: string; action: string; doneText: string; sub?: string };
type Qr = Extract<OnboardingMessage, { role: 'ai_qr' | 'ai_push_qr' }>;
type Sync = Extract<OnboardingMessage, { role: 'ai_sync_scope' }>;
type Time = Extract<OnboardingMessage, { role: 'time_options' }>;
type Phase = 'idle' | 'connect' | 'qr' | 'login' | 'account' | 'sync' | 'scope' | 'vip' | 'time' | 'push';

const scanHelp = '把下面这张码 **发给身边的同事或家人**（或发到电脑），对着对方屏幕用微信「扫一扫」就行。';

export function createActions(id: string, text: string, buttons: SetupAction[]): Extract<OnboardingMessage, { role: 'ai_actions' }> {
  return { id, role: 'ai_actions', text, buttons: buttons.map((button, index) => ({ ...button, id: String(index), done: false })) };
}

export function parseTime(text: string): string | undefined {
  const normalized = text.normalize('NFKC');
  const match = normalized.match(/(?:^|[^\d])(\d{1,2}|二十[一二三]?|十[一二三四五六七八九]?|[一二两三四五六七八九])\s*(点|时|:)\s*(半|[0-9]{1,2}(?!\d))?/);
  if (!match) return;
  const map: Record<string, number> = { 一: 1, 二: 2, 两: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9 };
  const raw = match[1];
  const hourNumber = raw.startsWith('二十') ? 20 + (map[raw[2]] ?? 0)
    : raw.startsWith('十') ? 10 + (map[raw[1]] ?? 0) : map[raw] ?? Number(raw);
  const hour = /下午|晚上|傍晚/.test(normalized) && hourNumber < 12 ? hourNumber + 12 : hourNumber;
  const minute = match[3] === '半' ? 30 : Number(match[3] ?? 0);
  if (hour > 23 || minute > 59 || (match[2] === ':' && !match[3]) || /\d{3}/.test(normalized.slice(match.index))) return;
  return `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`;
}

interface FlowHooks {
  id: () => string;
  update: (follow?: boolean) => void;
  write: (text: string) => AiTextMessage;
  say: (text: string) => void;
  busy: () => boolean;
  start: (spec: TaskSpec) => AiWaitingMessage;
  mood: (mood: 'facepalm' | 'celebrate', status: string) => void;
}

export class WechatFlow {
  phase: Phase = 'idle';
  syncId?: string;
  private purpose: 'fresh' | 'reconnect' | 'settings' = 'fresh';
  private activeId?: string;
  private qr?: { message: Qr; deadline: number; version: number };
  private version = 0;
  private openTime?: Time;

  constructor(private preferences: Preferences, private messages: Message[], private hooks: FlowHooks) {}

  get status(): string | undefined {
    const phase = this.phase;
    if (phase === 'idle') return;
    if (phase === 'sync' && this.messages.some(message => message.id === this.syncId && message.role === 'ai_sync_scope' && message.failed)) return '微信标签待读取';
    if (phase === 'qr' && this.qr?.message.status === 'expired') return '登录码已过期';
    if (phase === 'push' && this.qr?.message.status === 'expired') return '推送码已过期';
    return {
      connect: '未连接微信', qr: '等待扫码', login: '等待微信确认', account: '核对账号', sync: '微信同步中',
      scope: '选择关注分组', vip: '选择重点客户', time: '设早报时间', push: '绑定微信推送'
    }[phase];
  }

  begin(mode: 'fresh' | 'reconnect' | 'reuse') {
    this.purpose = mode === 'reconnect' ? 'reconnect' : 'fresh';
    this.preferences.wxConnected = false;
    this.openTime = undefined;
    this.qr = undefined;
    this.syncId = undefined;
    if (mode !== 'reconnect') this.messages.splice(0);
    this.messages.push({ id: this.hooks.id(), role: 'time', text: '今天 09:10' });
    if (mode === 'reuse') {
      this.reviewAccount('检测到你之前连过微信，核对一下是不是还用这个号：');
    } else {
      this.phase = 'connect';
      const reconnect = mode === 'reconnect';
      const text = reconnect
        ? `微信刚掉线了。之前的 **${scopeCount(this.preferences)} 位关注客户**和 **${this.preferences.reportTime} 早报**都在，扫个新码就能接回去。`
        : `你好，我是 **Soker**，你的养客小助理。

选好客户后，我每天早上帮你把朋友圈和转发文章看一遍：

- **有真事才找你**：谁回你了、谁转了行业长文、谁有破冰时机
- **没大事不啰嗦**：广告直接跳过，重点客户有机会第一时间提醒`;
      this.options(text, [{
        label: reconnect ? '重新连接微信' : '连接微信', sub: '一会儿把码发给身边人或电脑扫一下就行',
        action: 'wx-connect', doneText: '已开始连接微信'
      }]);
      if (reconnect) this.hooks.mood('facepalm', '微信掉线啦');
    }
    this.hooks.update(true);
  }

  handleButton(message: Extract<OnboardingMessage, { role: 'ai_actions' }>, button: ActionButton): boolean {
    if (message.id !== this.activeId || button.done) return false;
    switch (button.action) {
      case 'wx-connect':
        button.done = true;
        this.hooks.say(this.purpose === 'reconnect' ? '好，重新扫码连接' : '好，连接微信');
        this.issueLogin(true);
        return true;
      case 'login-confirm':
        button.done = true;
        if (this.purpose === 'reconnect') this.reconnected();
        else this.reviewAccount('登上了，核对一下是不是你要用来养客的这个微信号：');
        this.hooks.update(true);
        return true;
      case 'vip-skip':
        this.preferences.customers.forEach(customer => { customer.on = false; });
        this.finishVip();
        return true;
      default:
        return false;
    }
  }

  private options(text: string, buttons: SetupAction[]) {
    const message = createActions(this.hooks.id(), text, buttons);
    this.activeId = message.id;
    this.messages.push(message);
  }

  private reviewAccount(text: string) {
    this.phase = 'account';
    this.activeId = this.hooks.id();
    this.messages.push({
      id: this.activeId, role: 'ai_account', text,
      name: '张航 · 销售顾问', wxid: 'wxid_zhanghang_hz', confirmed: false
    });
  }

  confirmAccount(id: string, fail: boolean) {
    const account = this.messages.find(message => message.id === id);
    if (this.phase !== 'account' || id !== this.activeId || account?.role !== 'ai_account' || this.hooks.busy()) return;
    account.confirmed = true;
    const sync: Sync = { id: this.hooks.id(), role: 'ai_sync_scope', step: 1, failed: false, scopeDone: false };
    this.messages.push(sync);
    this.runSync(sync, false, fail);
  }

  switchAccount(id: string) {
    if (this.phase !== 'account' || id !== this.activeId) return;
    const index = this.messages.findIndex(message => message.id === id);
    if (index >= 0) this.messages.splice(index, 1);
    this.hooks.say('我换一个微信号');
    this.issueLogin(true);
  }

  retrySync(id: string) {
    const sync = this.messages.find(message => message.id === id);
    if (id !== this.syncId || sync?.role !== 'ai_sync_scope' || !sync.failed || this.hooks.busy()) return;
    this.runSync(sync, true, false);
  }

  private runSync(sync: Sync, retry: boolean, fail: boolean) {
    this.phase = 'sync';
    this.syncId = sync.id;
    sync.failed = false;
    this.hooks.start({
      origin: 'yangke', kind: 'sync', label: retry ? '重试标签中' : '同步微信中', duration: retry ? 4900 : 6600, anchor: sync.id,
      steps: retry
        ? ['沿用已连上的微信', '重新读取微信标签', '核对分组与好友数']
        : ['核对已连上的微信', '读取联系人（120 位）', '读取微信标签（4 组）'],
      finish: () => {
        sync.step = fail ? 2 : 3;
        sync.failed = fail;
        this.phase = fail ? 'sync' : 'scope';
        if (fail) this.hooks.mood('facepalm', '读取标签超时');
      }
    });
  }

  finishScope(id: string, selected: string[]) {
    if (!selected.length) return;
    const sync = this.messages.find(message => message.id === id);
    this.preferences.tagIds = selected;
    if (sync?.role === 'ai_sync_scope' && !sync.failed && sync.step === 3 && !sync.scopeDone && id === this.syncId) {
      sync.scopeDone = true;
      this.phase = 'vip';
      this.options(`已记下 **${scopeCount(this.preferences)} 位**客户。有没有谁的动态值得我第一时间提醒你？`, [
        { label: '选择重点客户', action: 'vip-picker', doneText: '已选好重点客户' },
        { label: '暂时不设重点', action: 'vip-skip', doneText: '已暂不设置重点' }
      ]);
    } else {
      this.messages.push(this.hooks.write(`名单已更新，现在留意 **${scopeCount(this.preferences)} 位**。`));
    }
    this.hooks.update(true);
  }

  activeOptions(id: string, phase: Phase) {
    return this.activeId === id && this.phase === phase;
  }

  finishVip() {
    if (this.phase !== 'vip') return;
    const message = this.messages.find(item => item.id === this.activeId);
    if (message?.role === 'ai_actions') {
      const hasVip = this.preferences.customers.some(customer => customer.on);
      for (const button of message.buttons) {
        button.done = true;
        button.doneText = hasVip ? '已选好重点客户' : '已暂不设置重点';
      }
    }
    this.askTime(true);
  }

  askTime(first = false) {
    if (this.phase === 'time') return;
    if (!first) {
      if (this.phase !== 'idle') return;
      this.purpose = 'settings';
    }
    this.phase = 'time';
    const names = this.preferences.customers.filter(customer => customer.on).map(customer => customer.name);
    const intro = first && names.length ? `好，**${names.join('、')}** 记成重点了。` : '';
    this.openTime = {
      id: this.hooks.id(), role: 'time_options', chosen: null,
      intro: intro + '每天早报你想几点收到？直接发消息告诉我，或者点下面一个常用的：'
    };
    this.messages.push(this.openTime);
    this.hooks.update(true);
  }

  chooseTime(time: string, buttonId?: string) {
    if (this.phase !== 'time' || !this.openTime || (buttonId && this.openTime.id !== buttonId)) return;
    this.openTime.chosen = time;
    this.preferences.reportTime = time;
    if (buttonId) this.hooks.say(`每天 ${time} 发给我`);
    if (this.purpose === 'settings') {
      this.phase = 'idle';
      this.messages.push(this.hooks.write(`好，以后早报每天 **${time}** 发给你。`));
      this.hooks.update(true);
    } else {
      this.issuePush(true);
    }
  }

  requestPush() {
    if (this.phase !== 'idle') return;
    this.purpose = 'settings';
    this.issuePush(true);
  }

  private issueLogin(loading: boolean) {
    this.phase = 'qr';
    const message: Qr = {
      id: this.hooks.id(), role: 'ai_qr', text: loading ? '正在准备专属登录二维码……\n\n' + scanHelp : '换好新二维码了。' + scanHelp,
      status: loading ? 'loading' : 'active'
    };
    this.addQr(message, 180);
    if (loading) {
      window.setTimeout(() => {
        if (this.qr?.message !== message || message.status !== 'loading') return;
        message.status = 'active';
        message.text = scanHelp;
        this.qr.deadline = Date.now() + 180_000;
        this.hooks.update(true);
      }, 500);
    }
  }

  private issuePush(first: boolean) {
    this.phase = 'push';
    this.addQr({
      id: this.hooks.id(), role: 'ai_push_qr', status: 'active',
      text: first
        ? `收到，以后每天 **${this.preferences.reportTime}** 发早报。

想直接在 **微信里** 收到早报和重点提醒，用微信扫下面这个码绑定推送助手（**2 分钟内有效**）。`
        : '换好新的微信推送绑定码了，**2 分钟内有效**。'
    }, 120);
  }

  private addQr(message: Qr, seconds: number) {
    this.qr = { message, deadline: Date.now() + seconds * 1000, version: this.version++ };
    this.messages.push(message);
    this.hooks.update(true);
  }

  getCode(id: string): Qr | undefined {
    return this.qr?.message.id === id ? this.qr.message : undefined;
  }

  seconds(id: string): number {
    return this.getCode(id) && this.qr ? Math.max(0, Math.ceil((this.qr.deadline - Date.now()) / 1000)) : 0;
  }

  codeVersion(id: string): number {
    return this.getCode(id) ? this.qr!.version : 0;
  }

  tick() {
    const message = this.qr?.message;
    if (message?.status === 'active' && this.seconds(message.id) === 0) this.expire(message.id, false);
  }

  expire(id: string, follow: boolean) {
    const message = this.getCode(id);
    if (message?.status !== 'active') return;
    message.status = 'expired';
    this.hooks.update(follow);
  }

  refreshCode(id: string) {
    const message = this.getCode(id);
    if (message?.status !== 'expired') return;
    const index = this.messages.indexOf(message);
    if (index >= 0) this.messages.splice(index, 1);
    if (message.role === 'ai_qr') this.issueLogin(false);
    else this.issuePush(false);
  }

  scanned(id: string) {
    const message = this.getCode(id);
    if (message?.role !== 'ai_qr' || message.status !== 'active') return;
    if (!this.seconds(id)) return this.expire(id, true);
    message.status = 'scanned';
    this.phase = 'login';
    this.options('扫到了。请在手机微信里点一下 **「确认登录」**。', [
      { label: '模拟：已在微信确认登录', action: 'login-confirm', doneText: '已在微信确认登录' }
    ]);
    this.hooks.update(true);
  }

  finishPush(id: string, bound: boolean) {
    const message = this.getCode(id);
    if (message?.role !== 'ai_push_qr' || message.status !== 'active') return;
    if (!this.seconds(id)) return this.expire(id, true);
    message.status = bound ? 'bound' : 'skipped';
    this.preferences.pushBound = bound;
    this.preferences.wxConnected = true;
    this.phase = 'idle';
    this.hooks.say(bound ? '扫好了，已绑定微信消息推送' : '先在 App 里看就行');
    const names = this.preferences.customers.filter(customer => customer.on).map(customer => customer.name);
    const text = `都安排好了。现在帮你留意 **${scopeCount(this.preferences)} 位**客户，每天 **${this.preferences.reportTime}** 发早报。${
      names.length ? `重点留意 **${names.join('、')}**。` : ''}

${bound ? '样例微信推送已连上，早报和重点提醒也会显示在 App 里。' : '早报和重点提醒先在 App 里看，以后随时可以说「绑微信推送」。'}`;
    if (this.purpose === 'settings') this.messages.push(this.hooks.write(text));
    else this.options(text, [{ label: '进入明早早报', action: 'report-enter', doneText: '已进入明早早报' }]);
    this.hooks.mood('celebrate', '早报安排好了 ✓');
    this.hooks.update(true);
  }

  private reconnected() {
    this.phase = 'idle';
    this.preferences.wxConnected = true;
    this.options(`连回来了，微信「张航」已恢复在线。原来的 **${scopeCount(this.preferences)} 位**客户、重点提醒和 **${this.preferences.reportTime} 早报**都接上了。`, [
      { label: '看今天的早报', action: 'report-enter', doneText: '已展开今日早报' }
    ]);
    this.hooks.mood('celebrate', '重连成功 ✓');
  }
}
