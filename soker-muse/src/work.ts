import type { AiWaitingMessage, ChatTab, WaitKind } from './contract';

export type TaskSpec = {
  origin: ChatTab;
  kind: WaitKind;
  label: string;
  steps: [string, string, string];
  duration: number;
  finish: () => void;
  anchor?: string;
};

export type Task = TaskSpec & { waiting: AiWaitingMessage; startedAt: number };

export function isExecution(kind: WaitKind) {
  return kind === 'like' || kind === 'comment' || kind === 'sync';
}

export function advance(task: Task, currentTime: number) {
  const waiting = task.waiting;
  const fraction = Math.max(0, Math.min(1, (currentTime - task.startedAt) / task.duration));
  const phase = fraction < .34 ? 0 : fraction < .69 ? 1 : fraction < 1 ? 2 : 3;
  waiting.pct = Math.floor(fraction * 100);
  waiting.caption = task.steps[Math.min(phase, 2)];
  if (waiting.allSteps) waiting.stepIdx = phase;
  return fraction === 1;
}
