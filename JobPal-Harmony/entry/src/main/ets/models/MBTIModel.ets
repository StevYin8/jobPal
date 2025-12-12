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

// MBTI 测试题目
export const MBTIQuestions: MBTIQuestion[] = [
  // EI 维度题目
  { id: 1, question: '在社交场合中，你通常会：', optionA: '主动与陌生人交谈', optionB: '等待别人来找你', dimension: MBTIDimension.EI },
  { id: 2, question: '独处时，你会觉得：', optionA: '无聊，想找人聊天', optionB: '放松，享受自己的时间', dimension: MBTIDimension.EI },
  { id: 3, question: '参加聚会后，你会感到：', optionA: '精力充沛', optionB: '需要休息恢复', dimension: MBTIDimension.EI },
  { id: 4, question: '工作中，你更喜欢：', optionA: '团队协作', optionB: '独立完成', dimension: MBTIDimension.EI },
  { id: 5, question: '遇到问题时，你倾向于：', optionA: '与他人讨论', optionB: '自己思考', dimension: MBTIDimension.EI },

  // SN 维度题目
  { id: 6, question: '了解新事物时，你更注重：', optionA: '具体的细节和事实', optionB: '整体概念和可能性', dimension: MBTIDimension.SN },
  { id: 7, question: '你更相信：', optionA: '经验和已证实的方法', optionB: '直觉和预感', dimension: MBTIDimension.SN },
  { id: 8, question: '阅读时，你更喜欢：', optionA: '按字面意思理解', optionB: '寻找深层含义', dimension: MBTIDimension.SN },
  { id: 9, question: '你更擅长记住：', optionA: '具体的事实和数据', optionB: '概念和关联', dimension: MBTIDimension.SN },
  { id: 10, question: '做计划时，你更倾向于：', optionA: '详细规划每一步', optionB: '保持灵活开放', dimension: MBTIDimension.SN },

  // TF 维度题目
  { id: 11, question: '做决定时，你更看重：', optionA: '逻辑和客观分析', optionB: '对他人的影响', dimension: MBTIDimension.TF },
  { id: 12, question: '给他人反馈时，你更倾向于：', optionA: '直接坦诚', optionB: '委婉体贴', dimension: MBTIDimension.TF },
  { id: 13, question: '面对冲突，你更看重：', optionA: '解决问题本身', optionB: '维护关系和谐', dimension: MBTIDimension.TF },
  { id: 14, question: '评价他人时，你更注重：', optionA: '能力和成就', optionB: '态度和努力', dimension: MBTIDimension.TF },
  { id: 15, question: '你认为更重要的是：', optionA: '追求真相', optionB: '照顾感受', dimension: MBTIDimension.TF },

  // JP 维度题目
  { id: 16, question: '你更喜欢：', optionA: '提前计划', optionB: '随机应变', dimension: MBTIDimension.JP },
  { id: 17, question: '面对截止日期，你通常：', optionA: '提前完成', optionB: '最后时刻冲刺', dimension: MBTIDimension.JP },
  { id: 18, question: '你的工作空间通常：', optionA: '整洁有序', optionB: '有点杂乱但能找到东西', dimension: MBTIDimension.JP },
  { id: 19, question: '做决定时，你更倾向于：', optionA: '快速决定', optionB: '保持选择开放', dimension: MBTIDimension.JP },
  { id: 20, question: '休假时，你更喜欢：', optionA: '有详细的行程', optionB: '随心所欲地探索', dimension: MBTIDimension.JP }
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
