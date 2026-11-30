import type { AiWaitingMessage, Message } from './contract';
import type { Goal } from './data';
import { stageArt } from './stages';

const escaped: Record<string, string> = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
export const escapeHtml = (text: string) => text.replace(/[&<>"']/g, character => escaped[character]);

function inlineMarkdown(text: string): string {
  return escapeHtml(text).replace(/\*\*([^*\n]+)\*\*/g, '<strong>$1</strong>');
}

export function markdown(text: string): string {
  return text.trim().split(/\n\s*\n/).map(block => {
    const lines = block.split('\n');
    if (lines.every(line => /^\s*[-*] /.test(line))) {
      return `<ul>${lines.map(line => `<li>${inlineMarkdown(line.replace(/^\s*[-*] /, ''))}</li>`).join('')}</ul>`;
    }
    return `<p>${inlineMarkdown(lines.join(' '))}</p>`;
  }).join('');
}

export function action(label: string, name: string, id = '', className = 'pill-button', disabled = false): string {
  return `<button type="button" class="${className} tactile" data-action="${name}" data-id="${escapeHtml(id)}"${disabled ? ' disabled' : ''}>${escapeHtml(label)}</button>`;
}

function innerButton(label: string, name: string, id: string, sub?: string, done = false) {
  return `
    <button type="button" class="inner-action-btn tactile" data-action="${name}" data-id="${escapeHtml(id)}"${done ? ' disabled' : ''}>
      <span>${escapeHtml(label)}${sub ? `<small>${escapeHtml(sub)}</small>` : ''}</span>${done ? '' : '<span aria-hidden="true">→</span>'}
    </button>`;
}

export function sampleQr(push: boolean, version: number): string {
  const finder = (x: number, y: number) => `
    <rect x="${x}" y="${y}" width="26" height="26" rx="4" fill="none" stroke="currentColor" stroke-width="5"/>
    <rect x="${x + 8}" y="${y + 8}" width="10" height="10" rx="1.5" fill="currentColor"/>`;
  const variation = version % 4;
  const blocks = push ? [[44,10,8,8],[52,22,10,8],[40,40,20,20],[68,44,10,8],[82,52,10,10],[42,70,12,8],[68,72,18,18]]
    : [[42,12,8,8],[54,24,8,8],[42,42,16,16],[66,42,8,8],[42,68,10,10],[72,72,18,18]];
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" role="img" aria-label="演示用二维码">
    ${finder(6, 6)}${finder(68, 6)}${finder(6, 68)}
    ${blocks.map(([x, y, width, height]) => `<rect x="${x + variation}" y="${y}" width="${width}" height="${height}" rx="1" fill="currentColor"/>`).join('')}
    ${push ? '<circle cx="47" cy="49" r="1.8" fill="white"/><circle cx="53" cy="49" r="1.8" fill="white"/>' : ''}
  </svg>`;
}

function qr(message: Extract<Message, { role: 'ai_qr' | 'ai_push_qr' }>, seconds: number, version: number) {
  const push = message.role === 'ai_push_qr';
  const { id, status } = message;
  const active = status === 'active';
  const title = {
    loading: '生成二维码中…', scanned: '✓ 扫码已确认', active: push ? '微信消息推送二维码' : '微信登录二维码',
    expired: '二维码已过期', bound: '✓ 微信消息推送已绑定', skipped: '已跳过微信推送绑定'
  }[status];
  const overlaid = {
    loading: '云端准备中…', scanned: '请在微信中确认登录', active: '',
    expired: action('重新获取二维码', 'qr-retry', id), bound: '✓ 已连接微信推送助手', skipped: '已暂不绑定'
  }[status];
  return `
    <div>${markdown(message.text)}</div>
    <div class="inner-surface scan-surface">
      <div class="split scan-heading">
        <span>${title}</span>
        ${active ? `<span class="countdown" data-countdown="${id}">有效期 ${formatSeconds(seconds)}</span>` : ''}
      </div>
      <div class="scan-visual${active ? '' : ' dim'}">
        ${sampleQr(push, version)}
        ${overlaid ? `<div class="scan-overlay">${overlaid}</div>` : ''}
      </div>
      ${active ? `
        <div class="split scan-actions">
          ${action(push ? '保存二维码' : '转发二维码', 'qr-save', id, 'link-button')}
          ${push ? action('暂不绑定', 'push-skip', id, 'link-button') : ''}
          ${action('模拟：已扫码', push ? 'push-bound' : 'qr-scan', id)}
        </div>
        ${action(push ? '模拟 2 分钟过期' : '模拟 3 分钟过期', 'qr-expire', id, 'link-button simulate-expiry')}` : ''}
    </div>`;
}

export function formatSeconds(seconds: number) {
  return `${Math.floor(seconds / 60).toString().padStart(2, '0')}:${(seconds % 60).toString().padStart(2, '0')}`;
}

function progress(percent: number, label: string) {
  return `<div class="progress-track" style="--progress:${percent / 100}" role="progressbar" aria-label="${label}" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${percent}"><div class="progress-fill"></div></div>`;
}

function waiting(message: AiWaitingMessage, nested = false) {
  return `
    <div class="${nested ? 'sync-wait' : 'muse-bubble waiting'}" data-wait="${message.id}" data-kind="${message.kind}">
      ${stageArt[message.kind]}
      ${progress(message.pct, '任务进度')}
      ${message.allSteps ? `
        <ul class="wait-steps">
          ${message.allSteps.map(step => `<li><span aria-hidden="true">○</span><span>${escapeHtml(step.text)}</span></li>`).join('')}
        </ul>` : `
        <div class="wait-caption"><span>${escapeHtml(message.caption)}</span><span>${message.pct}%</span></div>`}
    </div>`;
}

export function updateWaiting(root: ParentNode, message: AiWaitingMessage) {
  const element = root.querySelector<HTMLElement>(`[data-wait="${message.id}"]`);
  if (!element) return;
  element.style.setProperty('--progress', String(message.pct / 100));
  const track = element.querySelector<HTMLElement>('.progress-track')!;
  track.style.setProperty('--progress', String(message.pct / 100));
  track.setAttribute('aria-valuenow', String(message.pct));
  const caption = element.querySelector('.wait-caption');
  if (caption) {
    caption.children[0].textContent = message.caption;
    caption.children[1].textContent = `${message.pct}%`;
  }
  const stepIndex = message.stepIdx ?? 0;
  element.querySelectorAll<HTMLElement>('.wait-steps li').forEach((line, index) => {
    const status = index < stepIndex ? 'done' : index === stepIndex ? 'current' : 'pending';
    if (line.dataset.status === status) return;
    line.dataset.status = status;
    line.children[0].textContent = status === 'done' ? '✓' : status === 'current' ? '●' : '○';
    line.setAttribute('aria-label', `${ { done: '已完成', current: '进行中', pending: '待执行' }[status]}，${line.children[1].textContent}`);
  });
}

type RenderContext = { sync?: AiWaitingMessage; qrSeconds: number; qrVersion: number; syncId?: string };

export function renderMessage(message: Message, context: RenderContext): string {
  const { id } = message;
  switch (message.role) {
    case 'time': return escapeHtml(message.text);
    case 'user': return `<div class="user-bubble">${escapeHtml(message.text)}</div>`;
    case 'ai': {
      const trace = message.trace ? `
        <details class="trace"${message.traceOpen ? ' open' : ''}>
          <summary>${escapeHtml(message.trace.summary)}</summary>
          <ol>${message.trace.steps.map(step => `<li>${escapeHtml(step)}</li>`).join('')}</ol>
        </details>` : '';
      return `<div class="muse-bubble">${trace}<div class="md-body">${markdown(message.text)}</div></div>`;
    }
    case 'ai_waiting': return waiting(message);
    case 'ai_actions': {
      return `<div class="muse-bubble setup"><div class="md-body">${markdown(message.text)}</div>
        <div class="inner-actions">${message.buttons.map(button => innerButton(
          button.done ? `✓ ${button.doneText}` : button.label, 'setup-button', `${id}:${button.id}`,
          button.done ? undefined : button.sub, button.done
        )).join('')}</div></div>`;
    }
    case 'ai_qr':
    case 'ai_push_qr':
      return `<div class="muse-bubble setup full md-body">${qr(message, context.qrSeconds, context.qrVersion)}</div>`;
    case 'ai_account':
      return `<div class="muse-bubble setup full"><div class="md-body">${markdown(message.text)}</div>
        <div class="inner-surface account">
          <div class="account-info">
            <div class="account-initial" aria-hidden="true">张</div>
            <div><strong>${escapeHtml(message.name)}</strong><div class="account-id">${escapeHtml(message.wxid)}</div></div>
          </div>
          ${message.confirmed ? '<span class="confirmed">✓ 已确认使用此微信账号</span>'
            : `<div class="split">${action('就是这个号，继续', 'account-confirm', id)}${action('换号', 'account-switch', id, 'pill-button secondary')}</div>
              ${action('模拟标签同步超时', 'account-fail', id, 'link-button simulate-expiry')}`}
        </div>
      </div>`;
    case 'ai_sync_scope': {
      if (context.sync && context.syncId === id) {
        return `<div class="muse-bubble waiting">${waiting(context.sync, true)}</div>`;
      }
      const complete = message.step === 3 && !message.failed;
      return `<div class="muse-bubble setup full">
        <div class="inner-surface sync-results">
          <div class="split"><span>连接微信</span><span class="confirmed">✓ 已连上</span></div>
          <div class="split"><span>读取联系人（120 位）</span><span class="confirmed">✓ 已完成</span></div>
          <div class="split"><span>读取微信标签（4 组）</span><span class="${message.failed ? 'error' : 'confirmed'}">${message.failed ? '读取超时' : '✓ 已完成'}</span></div>
        </div>
        ${message.failed ? `<div>微信还连着，刚才拉取标签超时了。重试读一次标签就行。</div>${innerButton('重试同步标签', 'sync-retry', id)}` : ''}
        ${complete ? `<div class="md-body">同步好了，读到 <strong>4 个微信标签</strong>（120 位好友）。你想让我先留意哪几组？</div>
          ${innerButton(message.scopeDone ? '✓ 已选好关注分组' : '按微信标签选关注客户', 'scope', id,
            message.scopeDone ? undefined : '默认推荐：意向 · 制造大客户 · 老客（自动去重）', message.scopeDone)}` : ''}
      </div>`;
    }
    case 'time_options': {
      const options = [['08:00', '上班路上先扫一眼'], ['08:30', '到公司前正好看到'], ['09:00', '开工第一件事看']];
      return `<div class="muse-bubble setup full">
        <div class="md-body">${markdown(message.intro)}</div>
        ${message.chosen ? `<div class="inner-surface confirmed">✓ 已设为每天 ${escapeHtml(message.chosen)}</div>` :
          `<div class="inner-actions">${options.map(([time, hint]) => `
            <button type="button" class="inner-action-btn time-option tactile" data-action="pick-time" data-id="${id}" data-time="${time}">
              <span><strong>${time}</strong><small>${hint}</small></span><span>选这个</span>
            </button>`).join('')}</div>`}
      </div>`;
    }
  }
}

export function renderGoals(goals: Goal[]): string {
  const open = goals.filter(goal => goal.status !== 'done');
  const done = goals.filter(goal => goal.status === 'done');
  return `<section class="goal-list" aria-label="长期目标">
    <div class="muse-bubble goal-intro">这里挂着你交代我的 <strong>${open.length} 个长期目标</strong>。它们会直接影响我每天去抖音捞谁、早报先提谁。点进任意一个都能聊两句改策略，也可以在下面直接发一句话加新目标。</div>
    ${open.map(goal => `
      <article class="muse-bubble goal-card">
        <div class="goal-head">
          <div><div class="goal-source">${escapeHtml(goal.source)}</div><h2 class="goal-title">${escapeHtml(goal.title)}</h2></div>
          <span class="goal-state">${goal.status === 'paused' ? '已暂停' : '跟进中'}</span>
        </div>
        <div class="goal-progress">
          <div class="split"><span>${escapeHtml(goal.progressText)}</span><span>${escapeHtml(goal.cadence)}</span></div>
          ${progress(goal.progressPct, '目标进度')}
        </div>
        <div class="inner-surface goal-next"><strong>Soker 下一步</strong>　${escapeHtml(goal.nextAction)}</div>
        <div class="split goal-actions">
          ${action('对话调整', 'goal-chat', goal.id, 'link-button')}
          <div class="goal-secondary">
            ${action(goal.status === 'paused' ? '恢复' : '暂停', 'goal-pause', goal.id, 'goal-pause')}
            ${action('✓ 达成', 'goal-done', goal.id, 'goal-done')}
          </div>
        </div>
      </article>`).join('')}
    ${done.length ? `<div class="detail">已达成（${done.length}）</div>${done.map(goal => `
      <div class="muse-bubble split goal-completed">
        <span>${escapeHtml(goal.title)}</span><span class="confirmed">✓ 已达成</span>
        ${action('查看对话', 'goal-chat', goal.id, 'link-button')}
      </div>`).join('')}` : ''}
  </section>`;
}
