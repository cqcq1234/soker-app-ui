export type Tab = 'huoke' | 'yangke' | 'goals';
export type ChatTab = Exclude<Tab, 'goals'>;
export type WaitKind = 'like' | 'comment' | 'think' | 'douyin' | 'sync';

export interface AiTextMessage {
  id: string;
  role: 'ai';
  text: string;
  trace?: { summary: string; steps: string[] };
  traceOpen?: boolean;
}

export interface AiWaitingMessage {
  id: string;
  role: 'ai_waiting';
  kind: WaitKind;
  pct: number;
  caption: string;
  allSteps?: { text: string }[];
  stepIdx?: number;
}

export interface ActionButton {
  id: string;
  label: string;
  sub?: string;
  action: string;
  done: boolean;
  doneText: string;
}

export type OnboardingMessage =
  | { id: string; role: 'ai_actions'; text: string; buttons: ActionButton[] }
  | { id: string; role: 'ai_qr'; text: string; status: 'loading' | 'active' | 'expired' | 'scanned' }
  | { id: string; role: 'ai_account'; text: string; name: string; wxid: string; confirmed: boolean }
  | { id: string; role: 'ai_sync_scope'; step: 1 | 2 | 3; failed: boolean; scopeDone: boolean }
  | { id: string; role: 'time_options'; intro: string; chosen: string | null }
  | { id: string; role: 'ai_push_qr'; text: string; status: 'active' | 'expired' | 'bound' | 'skipped' };

export type UserMessage = { id: string; role: 'user'; text: string };
export type Message = AiTextMessage | AiWaitingMessage | OnboardingMessage | UserMessage
  | { id: string; role: 'time'; text: string };

export type DraftChoice = { tag: string; text: string };
export type ThreeChoices = [DraftChoice, DraftChoice, DraftChoice];
export type Draft = {
  id: string;
  tab: ChatTab;
  target: string;
  channel: '朋友圈评论' | '微信私信' | '抖音私信' | '抖音评论回复';
  intro: string;
  choices: ThreeChoices;
  targetId?: string;
};

export interface ConfirmedSend {
  draftId: string;
  confirmationId: string;
  option: 0 | 1 | 2;
  target: string;
  channel: Draft['channel'];
  text: string;
  like: boolean;
}

export function explicitChoice(confirmation: string): { option: 0 | 1 | 2; skipLike: boolean } | undefined {
  const normalized = confirmation.normalize('NFKC').trim();
  const match = normalized.match(/^(?:(?:好(?:的)?|行|可以)[,，、 ]*|请|帮我)?(?:就)?发(?:送)?\s*(?:第\s*)?([123一二三])\s*(?:句|条)?(?:吧|就行)?\s*(?:[,，、]?\s*(不(?:用|要)点(?:个)?赞))?[。!！]*$/);
  if (!match) return;
  const option = /[1一]/.test(match[1]) ? 0 : /[2二]/.test(match[1]) ? 1 : 2;
  return { option, skipLike: Boolean(match[2]) };
}

// Only a fresh user turn and a reviewed draft from that conversation can authorize this command.
export function confirmDraft(draft: Draft, tab: ChatTab, message: UserMessage): ConfirmedSend | undefined {
  const choice = explicitChoice(message.text);
  if (!choice || draft.tab !== tab) return;
  return {
    draftId: draft.id,
    confirmationId: message.id,
    option: choice.option,
    target: draft.target,
    channel: draft.channel,
    text: draft.choices[choice.option].text,
    like: draft.channel === '朋友圈评论' && !choice.skipLike
  };
}
