// MBTI 维度枚举
export enum MBTIDimension {
  EI = 'EI',  // 外向/内向
  SN = 'SN',  // 感觉/直觉
  TF = 'TF',  // 思考/情感
  JP = 'JP'   // 判断/知觉
}

// MBTI 题目
export interface MBTIQuestion {
  id: number;
  question: string;
  optionA: string;
  optionB: string;
  dimension: MBTIDimension;
}

// MBTI 答案
export interface MBTIAnswer {
  questionId: number;
  selectedOption: string;  // 'A' 或 'B'
}

// MBTI 16种人格类型
export type MBTIType = 'INTJ' | 'INTP' | 'ENTJ' | 'ENTP' |
                       'INFJ' | 'INFP' | 'ENFJ' | 'ENFP' |
                       'ISTJ' | 'ISFJ' | 'ESTJ' | 'ESFJ' |
                       'ISTP' | 'ISFP' | 'ESTP' | 'ESFP';

// MBTI 分数接口
export interface MBTIScores {
  E: number;
  I: number;
  S: number;
  N: number;
  T: number;
  F: number;
  J: number;
  P: number;
}

// MBTI 测试结果
export interface MBTIResult {
  id: string;
  type: MBTIType;
  testDate: Date;
  scores: MBTIScores;
}

// MBTI 类型信息
export interface MBTITypeInfo {
  type: MBTIType;
  name: string;
  description: string;
  careers: string[];
  strengths: string[];
  challenges: string[];
  color: string;
}

// MBTI 类型数据
export const MBTITypeData: Record<MBTIType, MBTITypeInfo> = {
  'INTJ': {
    type: 'INTJ',
    name: '建筑师',
    description: '富有想象力和战略性的思想家，一切皆在计划之中。',
    careers: ['战略顾问', '系统分析师', '架构师', '科学家', '程序员'],
    strengths: ['战略性思维', '独立自主', '意志坚定', '追求卓越'],
    challenges: ['过于理性', '完美主义', '不善社交'],
    color: '#8B5CF6'
  },
  'INTP': {
    type: 'INTP',
    name: '逻辑学家',
    description: '具有创造力的发明家，对知识有着止不住的渴望。',
    careers: ['程序员', '科学家', '分析师', '研究员', '工程师'],
    strengths: ['逻辑分析', '创新思维', '客观公正', '求知欲强'],
    challenges: ['优柔寡断', '不切实际', '社交困难'],
    color: '#06B6D4'
  },
  'ENTJ': {
    type: 'ENTJ',
    name: '指挥官',
    description: '大胆、富有想象力且意志强大的领导者，总能找到或创造解决方法。',
    careers: ['CEO', '经理', '律师', '咨询顾问', '企业家'],
    strengths: ['领导能力', '高效执行', '自信果断', '战略规划'],
    challenges: ['不够耐心', '情感疏离', '控制欲强'],
    color: '#DC2626'
  },
  'ENTP': {
    type: 'ENTP',
    name: '辩论家',
    description: '聪明好奇的思想者，不会放弃任何智力上的挑战。',
    careers: ['企业家', '咨询师', '营销', '律师', '记者'],
    strengths: ['思维敏捷', '创意丰富', '善于辩论', '适应力强'],
    challenges: ['缺乏耐心', '好辩论', '不够专注'],
    color: '#F59E0B'
  },
  'INFJ': {
    type: 'INFJ',
    name: '提倡者',
    description: '安静而神秘，同时鼓舞人心且不知疲倦的理想主义者。',
    careers: ['心理咨询师', '作家', '心理学家', 'HR', '教师'],
    strengths: ['富有洞察力', '理想主义', '有原则', '富有同情心'],
    challenges: ['过于理想化', '容易倦怠', '完美主义'],
    color: '#10B981'
  },
  'INFP': {
    type: 'INFP',
    name: '调停者',
    description: '诗意、善良的利他主义者，总是热情地为正义事业提供帮助。',
    careers: ['作家', '设计师', '咨询师', '艺术家', '心理学家'],
    strengths: ['富有同理心', '创造力强', '追求意义', '忠于价值观'],
    challenges: ['过于理想', '自我批评', '不切实际'],
    color: '#8B5CF6'
  },
  'ENFJ': {
    type: 'ENFJ',
    name: '主人公',
    description: '富有魅力鼓舞人心的领导者，能够让听众着迷。',
    careers: ['教师', 'HR经理', '咨询师', '团队经理', '营销'],
    strengths: ['天生领袖', '富有魅力', '善于沟通', '同理心强'],
    challenges: ['过于理想', '难以拒绝', '过度承诺'],
    color: '#EC4899'
  },
  'ENFP': {
    type: 'ENFP',
    name: '竞选者',
    description: '热情、有创造力、社交能力强的自由精神。',
    careers: ['营销', '咨询师', '记者', '设计师', '教师'],
    strengths: ['热情洋溢', '创意丰富', '善于社交', '乐观积极'],
    challenges: ['难以专注', '过于理想', '容易分心'],
    color: '#F97316'
  },
  'ISTJ': {
    type: 'ISTJ',
    name: '物流师',
    description: '务实可靠的个体，忠于自己的责任。',
    careers: ['会计', '审计', '项目经理', '工程师', '银行家'],
    strengths: ['可靠负责', '条理清晰', '务实高效', '忠诚守信'],
    challenges: ['过于固执', '不善变通', '忽视情感'],
    color: '#6366F1'
  },
  'ISFJ': {
    type: 'ISFJ',
    name: '守卫者',
    description: '非常专注且温暖的守护者，随时准备保护爱的人。',
    careers: ['护士', '教师', '行政', 'HR', '会计'],
    strengths: ['忠诚可靠', '细心体贴', '耐心负责', '乐于助人'],
    challenges: ['难以拒绝', '不善表达', '回避冲突'],
    color: '#14B8A6'
  },
  'ESTJ': {
    type: 'ESTJ',
    name: '总经理',
    description: '出色的管理者，无与伦比的秩序维护者。',
    careers: ['经理', '公务员', '银行家', '律师', '会计'],
    strengths: ['组织能力强', '可靠守信', '直接果断', '追求效率'],
    challenges: ['过于固执', '不够灵活', '忽视情感'],
    color: '#EF4444'
  },
  'ESFJ': {
    type: 'ESFJ',
    name: '执政官',
    description: '非常有爱心、社交能力强的人，总是热心帮助他人。',
    careers: ['HR', '护士', '教师', '销售', '活动策划'],
    strengths: ['热心助人', '善于社交', '忠诚可靠', '组织能力强'],
    challenges: ['过于敏感', '寻求认可', '难以接受批评'],
    color: '#F472B6'
  },
  'ISTP': {
    type: 'ISTP',
    name: '鉴赏家',
    description: '大胆而务实的实验家，精通各种工具。',
    careers: ['工程师', '技师', '飞行员', '分析师', '程序员'],
    strengths: ['动手能力强', '冷静理性', '灵活应变', '独立自主'],
    challenges: ['情感疏离', '冒险倾向', '难以承诺'],
    color: '#64748B'
  },
  'ISFP': {
    type: 'ISFP',
    name: '探险家',
    description: '灵活有魅力的艺术家，随时准备探索新事物。',
    careers: ['设计师', '艺术家', '护士', '厨师', '教师'],
    strengths: ['艺术天赋', '随和亲切', '敏感细腻', '追求美感'],
    challenges: ['回避冲突', '难以规划', '过于敏感'],
    color: '#A855F7'
  },
  'ESTP': {
    type: 'ESTP',
    name: '企业家',
    description: '聪明、精力充沛且善于感知的人，真正享受冒险。',
    careers: ['销售', '企业家', '营销', '运动员', '经理'],
    strengths: ['行动力强', '适应力强', '务实灵活', '魅力十足'],
    challenges: ['不够耐心', '冒险冲动', '忽视细节'],
    color: '#EAB308'
  },
  'ESFP': {
    type: 'ESFP',
    name: '表演者',
    description: '自发、精力充沛且热情的表演者。',
    careers: ['演员', '销售', '教师', '活动策划', '营销'],
    strengths: ['热情洋溢', '善于社交', '乐观开朗', '适应力强'],
    challenges: ['难以专注', '回避问题', '冲动消费'],
    color: '#F43F5E'
  }
};

// MBTI 测试题目 - 48题专业版（每维度12题）
export const MBTIQuestions: MBTIQuestion[] = [
  // ============ E/I 维度题目 (12题) ============
  { id: 1, question: '在社交场合中，你通常会：', optionA: '主动与他人交流，认识新朋友', optionB: '等待他人来找你交谈', dimension: MBTIDimension.EI },
  { id: 2, question: '周末你更喜欢：', optionA: '参加派对或社交活动', optionB: '在家独处或与少数亲密朋友相处', dimension: MBTIDimension.EI },
  { id: 3, question: '工作时，你更喜欢：', optionA: '在团队中与他人协作', optionB: '独立完成任务', dimension: MBTIDimension.EI },
  { id: 4, question: '当你感到疲惫时，你会：', optionA: '与朋友聚会来恢复精力', optionB: '独处一段时间来恢复精力', dimension: MBTIDimension.EI },
  { id: 5, question: '在会议中，你通常：', optionA: '积极发言和参与讨论', optionB: '先倾听他人，经过思考后再发言', dimension: MBTIDimension.EI },
  { id: 6, question: '你更喜欢的工作环境是：', optionA: '开放式办公室，可以随时交流', optionB: '安静的私人空间', dimension: MBTIDimension.EI },
  { id: 7, question: '遇到问题时，你倾向于：', optionA: '与他人讨论寻求解决方案', optionB: '自己先思考，必要时再寻求帮助', dimension: MBTIDimension.EI },
  { id: 8, question: '在陌生环境中，你会：', optionA: '很快融入并结交新朋友', optionB: '需要较长时间适应和观察', dimension: MBTIDimension.EI },
  { id: 9, question: '你的朋友圈通常是：', optionA: '广泛，认识很多不同的人', optionB: '较小，但关系更深入', dimension: MBTIDimension.EI },
  { id: 10, question: '接到电话时，你的第一反应是：', optionA: '期待，喜欢与人交流', optionB: '希望是短信或邮件代替', dimension: MBTIDimension.EI },
  { id: 11, question: '团队活动中，你更倾向于：', optionA: '组织和带动气氛', optionB: '配合他人，做好自己的部分', dimension: MBTIDimension.EI },
  { id: 12, question: '长时间独处后，你会：', optionA: '渴望社交活动', optionB: '感到舒适和充电', dimension: MBTIDimension.EI },

  // ============ S/N 维度题目 (12题) ============
  { id: 13, question: '学习新事物时，你更喜欢：', optionA: '从具体的例子和实践开始', optionB: '先了解整体概念和理论', dimension: MBTIDimension.SN },
  { id: 14, question: '做决策时，你更关注：', optionA: '当前的事实和细节', optionB: '未来的可能性和趋势', dimension: MBTIDimension.SN },
  { id: 15, question: '你更擅长记住：', optionA: '具体的事实和细节', optionB: '整体印象和概念', dimension: MBTIDimension.SN },
  { id: 16, question: '在工作中，你更喜欢：', optionA: '遵循已验证的方法', optionB: '尝试新的创新方法', dimension: MBTIDimension.SN },
  { id: 17, question: '阅读时，你更喜欢：', optionA: '实用的操作指南', optionB: '富有想象力的故事', dimension: MBTIDimension.SN },
  { id: 18, question: '你认为自己是：', optionA: '脚踏实地的现实主义者', optionB: '富有想象力的理想主义者', dimension: MBTIDimension.SN },
  { id: 19, question: '与人交流时，你更关注：', optionA: '对方说的具体内容', optionB: '对方话语背后的含义', dimension: MBTIDimension.SN },
  { id: 20, question: '描述事物时，你更倾向于：', optionA: '用具体准确的语言', optionB: '用比喻和抽象的表达', dimension: MBTIDimension.SN },
  { id: 21, question: '面对新项目，你会先想：', optionA: '具体要做什么步骤', optionB: '这个项目的意义和可能性', dimension: MBTIDimension.SN },
  { id: 22, question: '你更相信：', optionA: '眼见为实的经验', optionB: '直觉和预感', dimension: MBTIDimension.SN },
  { id: 23, question: '解决问题时，你倾向于：', optionA: '使用已知的成熟方案', optionB: '寻找创新的解决途径', dimension: MBTIDimension.SN },
  { id: 24, question: '你更喜欢的工作内容是：', optionA: '处理具体明确的任务', optionB: '探索未知领域和可能性', dimension: MBTIDimension.SN },

  // ============ T/F 维度题目 (12题) ============
  { id: 25, question: '做决定时，你更重视：', optionA: '逻辑分析和客观事实', optionB: '个人价值观和他人感受', dimension: MBTIDimension.TF },
  { id: 26, question: '当朋友遇到困难时，你会：', optionA: '帮助分析问题，提供解决方案', optionB: '倾听并给予情感支持', dimension: MBTIDimension.TF },
  { id: 27, question: '在团队中，你更看重：', optionA: '完成任务的效率和质量', optionB: '团队成员的和谐关系', dimension: MBTIDimension.TF },
  { id: 28, question: '面对批评时，你会：', optionA: '客观分析批评是否合理', optionB: '首先考虑批评者的态度和动机', dimension: MBTIDimension.TF },
  { id: 29, question: '你更倾向于被别人认为：', optionA: '公正和理性的', optionB: '体贴和有同情心的', dimension: MBTIDimension.TF },
  { id: 30, question: '在争论中，你更看重：', optionA: '找出正确的答案', optionB: '维护双方的关系', dimension: MBTIDimension.TF },
  { id: 31, question: '评价他人时，你更关注：', optionA: '他们的能力和成就', optionB: '他们的人品和为人', dimension: MBTIDimension.TF },
  { id: 32, question: '做出艰难决定时，你更依赖：', optionA: '理性分析利弊', optionB: '内心的感受和价值观', dimension: MBTIDimension.TF },
  { id: 33, question: '当别人犯错时，你会：', optionA: '直接指出问题所在', optionB: '委婉提醒，顾及对方感受', dimension: MBTIDimension.TF },
  { id: 34, question: '你认为一个好的决策应该：', optionA: '基于客观数据和逻辑', optionB: '考虑到所有人的感受', dimension: MBTIDimension.TF },
  { id: 35, question: '面对冲突时，你更倾向于：', optionA: '就事论事，解决问题', optionB: '先安抚情绪，再处理事情', dimension: MBTIDimension.TF },
  { id: 36, question: '你觉得更重要的是：', optionA: '追求真理和正确', optionB: '维护和谐和关系', dimension: MBTIDimension.TF },

  // ============ J/P 维度题目 (12题) ============
  { id: 37, question: '对于计划，你：', optionA: '喜欢提前制定详细计划', optionB: '喜欢保持灵活，随机应变', dimension: MBTIDimension.JP },
  { id: 38, question: '你的工作桌面通常：', optionA: '整洁有序，物品归位', optionB: '看似杂乱，但自己知道东西在哪', dimension: MBTIDimension.JP },
  { id: 39, question: '截止日期对你来说：', optionA: '是必须遵守的约束', optionB: '是可以灵活调整的参考', dimension: MBTIDimension.JP },
  { id: 40, question: '开始一个项目时，你倾向于：', optionA: '先制定完整的计划再行动', optionB: '边做边调整计划', dimension: MBTIDimension.JP },
  { id: 41, question: '你更喜欢：', optionA: '事情按计划进行', optionB: '保持开放，迎接意外', dimension: MBTIDimension.JP },
  { id: 42, question: '旅行时，你更倾向于：', optionA: '提前规划好行程', optionB: '随心所欲地探索', dimension: MBTIDimension.JP },
  { id: 43, question: '你认为规则：', optionA: '应该被遵守和尊重', optionB: '可以根据情况灵活变通', dimension: MBTIDimension.JP },
  { id: 44, question: '完成任务时，你倾向于：', optionA: '尽早完成，不拖延', optionB: '在截止日期前完成即可', dimension: MBTIDimension.JP },
  { id: 45, question: '面对多个任务时，你会：', optionA: '列出清单，按优先级处理', optionB: '根据心情和状态灵活处理', dimension: MBTIDimension.JP },
  { id: 46, question: '对于变化，你通常：', optionA: '感到不安，喜欢稳定', optionB: '感到兴奋，喜欢新鲜感', dimension: MBTIDimension.JP },
  { id: 47, question: '在日程安排上，你：', optionA: '喜欢固定的时间表', optionB: '喜欢保持弹性空间', dimension: MBTIDimension.JP },
  { id: 48, question: '做决定时，你：', optionA: '喜欢尽快做出决定', optionB: '喜欢保留选项，再观望', dimension: MBTIDimension.JP }
];

// 计算MBTI结果
export function calculateMBTIResult(answers: MBTIAnswer[]): MBTIResult {
  const scores: MBTIScores = { E: 0, I: 0, S: 0, N: 0, T: 0, F: 0, J: 0, P: 0 };

  for (const answer of answers) {
    const question = MBTIQuestions.find(q => q.id === answer.questionId);
    if (!question) continue;

    const isOptionA = answer.selectedOption === 'A';

    switch (question.dimension) {
      case MBTIDimension.EI:
        if (isOptionA) scores.E++; else scores.I++;
        break;
      case MBTIDimension.SN:
        if (isOptionA) scores.S++; else scores.N++;
        break;
      case MBTIDimension.TF:
        if (isOptionA) scores.T++; else scores.F++;
        break;
      case MBTIDimension.JP:
        if (isOptionA) scores.J++; else scores.P++;
        break;
    }
  }

  const type = (
    (scores.E >= scores.I ? 'E' : 'I') +
    (scores.S >= scores.N ? 'S' : 'N') +
    (scores.T >= scores.F ? 'T' : 'F') +
    (scores.J >= scores.P ? 'J' : 'P')
  ) as MBTIType;

  return {
    id: Date.now().toString(),
    type: type,
    testDate: new Date(),
    scores: scores
  };
}
