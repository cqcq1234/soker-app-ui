import type { Draft, ThreeChoices } from './contract';

export type Goal = {
  id: string;
  title: string;
  source: string;
  status: 'active' | 'paused' | 'done';
  progressText: string;
  progressPct: number;
  nextAction: string;
  cadence: string;
  keywords: string[];
  history: { role: 'ai' | 'user'; text: string }[];
};

export type Customer = { id: string; name: string; note: string; on: boolean; transferred?: boolean };

export const customers: Customer[] = [
  { id: 'zhou', name: '周明', note: '制造大客户 · 精密部件', on: true },
  { id: 'chen', name: '陈雨桐', note: '意向 L7 · 近期试驾', on: true },
  { id: 'wang', name: '王总', note: '制造大客户 · 爱海钓', on: true },
  { id: 'lin', name: '林疏影', note: '已成交老客 · 45 天未联', on: false },
  { id: 'zhao', name: '赵景明', note: '意向七座 · 等试驾时间', on: false }
];

const range = (start: number, size: number) => Array.from({ length: size }, (_, index) => start + index);
export const tags = [
  { id: 'intent', name: '意向客户', members: range(1, 38) },
  { id: 'factory', name: '制造大客户', members: range(31, 16) },
  { id: 'existing', name: '已成交老客', members: range(47, 42) },
  { id: 'peer', name: '行业同行', members: range(89, 24) }
];
export const initialTags = ['intent', 'factory', 'existing'];

export type Lead = { id: string; handle: string; name: string; note: string; intent: string; evidence: string; keywords: string[] };
export const leads: Lead[] = [
  { id: 'dy-chen', handle: '@陈厂长-苏州精密', name: '陈厂长（苏州精密）', note: '抖音获客转入 · 越南建厂', intent: '高意向',
    evidence: '在「越南建厂电价」视频下留言「明年打算搬两条线过去，税务审计谁懂？」',
    keywords: ['陈厂长', '制造', '出海', '建厂', '电价', '税务', '越南', '江浙沪', 'ERP', '苏州'] },
  { id: 'dy-dapeng', handle: '@大鹏带俩娃', name: '大鹏带俩娃', note: '抖音获客转入 · 家用七座', intent: '高意向',
    evidence: '在七座车测评下问「二排装俩安全座椅，后备箱还能塞露营车不？」',
    keywords: ['大鹏', '七座', '露营车', '安全座椅', '家用', '带娃'] },
  { id: 'dy-li', handle: '@老李做汽配', name: '老李做汽配', note: '抖音获客转入 · 出海降本', intent: '中意向',
    evidence: '连着给 3 条出海降本视频点赞并求测算表',
    keywords: ['老李', '汽配', '出海', '降本', '测算表', '制造'] }
];

export const initialGoals: Goal[] = [
  {
    id: 'g-zhou', title: '12月15日前约到周明面谈东南亚方案', source: '关联养客 · 重点客户', status: 'active',
    progressText: '阶段 2/3 · 刚发现切入点', progressPct: 68, cadence: '有动态实时盯 · 每周一复盘',
    nextAction: '他刚转了越南电价涨 18% 长文，建议今天趁热评论破冰', keywords: ['周明', '东南亚'],
    history: [{ role: 'ai', text: '这个目标我一直在盯。今天刚抓到周明转了篇东南亚建厂成本长文，正好撞在电价和税务审计上，要不要按这个切口推进？' }]
  },
  {
    id: 'g-douyin', title: '每周在抖音捞 15 条江浙沪制造高意向线索', source: '关联获客 · 抖音巡逻', status: 'active',
    progressText: '本周已捞 11/15 条', progressPct: 73, cadence: '每天 10:00 / 16:00 巡逻两次',
    nextAction: '已屏蔽 19 条同行引流，重点扫「出海/电价/ERP」评论区', keywords: ['江浙沪', '制造'],
    history: [{ role: 'ai', text: '本周捞到 11 条真实老板评论，「@陈厂长-苏州精密」意向最高。想调整关键词或地区直接跟我说就行。' }]
  },
  {
    id: 'g-lin', title: '把 10 位 30 天未联老客轻巧暖一遍', source: '关联养客 · 老客保活', status: 'active',
    progressText: '已完成 4/10 位', progressPct: 40, cadence: '每周三、周五早报各推 1 位',
    nextAction: '下一位轮到林疏影（45天未联），昨晚刚发娃期末感叹', keywords: ['老客'],
    history: [{ role: 'ai', text: '已经帮你自然互动了 4 位老客。林疏影昨晚发了孩子升学动态，适合作为第 5 位。' }]
  }
];

type DraftSample = Omit<Draft, 'id'> & { casual: [string, string, string]; short: [string, string, string] };
const voices = (first: string, second: string, third: string): ThreeChoices => [
  { tag: '专业共鸣', text: first }, { tag: '轻松递话', text: second }, { tag: '顺势约聊', text: third }
];

export const drafts = {
  zhou: {
    tab: 'yangke', channel: '朋友圈评论', target: '周明', targetId: 'zhou',
    intro: '结合周明转的《东南亚建厂隐性成本复盘》（**越南电价涨 18%**、**本地 ERP 税务审计**），拟了 3 条评论：',
    choices: voices(
      '周总抓得很准，今年好几家去越南的厂子都是算漏了电价浮升和本地税务审计这块隐性账。',
      '这篇写得太实在了，上次听您提明年东南亚布局，电价和税务那块确实得提前留余量。',
      '干货很硬，周总有空喝杯咖啡吗？带一份越南成本测算给您参考。'
    ),
    casual: ['周总，这俩坑都挺实在，电价和税务得一起算。', '这篇还真把账说透了，电价多留点余量心里踏实。', '周总有空喝杯咖啡？咱顺手把这笔账掰开聊聊。'],
    short: ['周总，电价和税务这两笔得一起算。', '这篇把隐性成本讲透了。', '周总，有空一起聊聊电价测算？']
  },
  chen: {
    tab: 'yangke', channel: '朋友圈评论', target: '陈雨桐', targetId: 'chen',
    intro: '给 **陈雨桐** 的北线自驾补电朋友圈拟了 3 条评论：',
    choices: voices('往北过了服务区下高速 3 公里有个超充站，旁边刚好有咖啡厅，我把定位发你？',
      '北线有几个带母婴室的快充点特省心，出发前我甩你清单。', '带娃跑长途最怕等充电，哪几个站不用排队，我整理好发你？'),
    casual: ['往北那个超充站挺方便，发你定位？', '带娃走北线，我给你甩几个好用的充电点。', '到时候别耗在排队上，我先给你备个站点清单。'],
    short: ['要北线超充定位吗？', '我有几个带母婴室的快充点。', '出发前发你一份补电清单？']
  },
  wang: {
    tab: 'yangke', channel: '朋友圈评论', target: '王总', targetId: 'wang',
    intro: '给 **王总** 的海钓“空军”动态拟了 3 句。今天光聊鱼，不聊工作：',
    choices: voices('王总这叫重在参与，鱼护轻一点回家路上省油哈哈。', '今天的鱼都很懂避险，王总下次带我沾沾仙气～',
      '照片构图满分，就是桶里有点过于环保了哈哈！'),
    casual: ['桶很干净，主打一个环保哈哈。', '王总，鱼今天集体休假吧？', '下回带我，我负责提空桶。'],
    short: ['回程省油了哈哈。', '今天的鱼懂避险。', '下回带我提桶！']
  },
  lin: {
    tab: 'yangke', channel: '朋友圈评论', target: '林疏影', targetId: 'lin',
    intro: '给 **林疏影** 的期末动态拟了 3 句暖场话：',
    choices: voices('看得出孩子这学期挺努力，期末忙完终于可以喘口气了。', '家长也得颁个期末坚持奖哈哈。', '忙完这阵一起喝杯咖啡，聊聊你们家期末趣事？'),
    casual: ['娃真给力，终于能松口气啦。', '期末过关，家长也该放个假！', '回头喝杯咖啡听你讲讲这阵的趣事。'],
    short: ['孩子真棒！', '家长也辛苦啦。', '忙完约咖啡？']
  },
  zhao: {
    tab: 'yangke', channel: '微信私信', target: '赵景明',
    intro: '给 **赵景明** 拟了 3 句约时间的私信：',
    choices: voices('赵总，周日下午您几点方便？我把七座那台开到您附近，您亲手拉一下后车门最直观。',
      '赵总我周日也在城里，顺路把车开过去给您看看后车门开口？十分钟不耽误您事。', '赵总周日安排好了吗？之前您念叨想量一下后车门，有空随时招呼我。'),
    casual: ['赵总周日几点方便？我把车开过去。', '周日我顺路开车过来，您拉一下后车门试试？', '赵总哪会儿有空，喊我就行。'],
    short: ['赵总，周日几点看车方便？', '周日我把试驾车开过去？', '您说个时间，我带车过来。']
  },
  'dy-chen': {
    tab: 'huoke', channel: '抖音私信', target: leads[0].handle,
    intro: '给 **@陈厂长-苏州精密** 拟了 3 条抖音破冰私信，围绕他问的越南电价和税务审计：',
    choices: voices('陈厂长您好，刚看到您问越南搬线电价和税务审计。我有一份测算清单，方便发您参考吗？',
      '陈厂长也在看越南搬线呀？那边电价和本地 ERP 审计确实要算细一点，咱们交流下？', '陈总好，看到您问东南亚建厂税务，方便加个微信发您一份测算表？'),
    casual: ['陈厂长，看到您在算越南搬线那笔账，清单发您看看？', '电费和税务刚好我也在研究，咱交流两句？', '方便加个微信不？发您份越南成本表。'],
    short: ['有份越南搬线清单，发您？', '越南电价和税务这块能交流下吗？', '方便加微信看个测算表吗？']
  },
  'dy-dapeng': {
    tab: 'huoke', channel: '抖音评论回复', target: leads[1].handle,
    intro: '给 **@大鹏带俩娃** 拟了 3 条评论回复，先聊他问的七座装载：',
    choices: voices('二排装俩安全座椅以后，三排折一半最容易塞露营车。最好按您自家推车尺寸试一下。', '带俩娃出门，露营车绝对刚需哈哈。我给你找个实装尺寸？',
      '如果方便私信一下露营车尺寸，我帮你对下后备箱开口。'),
    casual: ['三排折半更好塞，先拿推车量一下。', '奶爸懂奶爸哈哈，帮你找个实装图？', '甩我个车车尺寸，我帮你对对。'],
    short: ['三排折半更好放。', '要看实装尺寸吗？', '发个推车尺寸我帮你对。']
  },
  'dy-li': {
    tab: 'huoke', channel: '抖音私信', target: leads[2].handle,
    intro: '按 **@老李做汽配** 在找出海测算表的线索，拟了 3 条私信：',
    choices: voices('李总，您在找出海成本测算表吗？我这儿正好有一份空表，您可以先按实际电费和物流填一下。',
      '李总也在啃出海成本这块呀，我把手上的空表发您一份？', '要是您愿意聊聊准备去哪个市场，我可以帮您看看测算时要留哪几笔。'),
    casual: ['李总，测算表我这儿有，发您一份？', '出海这笔账确实难算，给您个空表试试？', '您在看哪儿？我帮您捋捋成本项。'],
    short: ['李总，测算空表发您？', '这份表能试算出海成本。', '您想先算哪个市场？']
  }
} satisfies Record<string, DraftSample>;

export type DraftKey = keyof typeof drafts;
