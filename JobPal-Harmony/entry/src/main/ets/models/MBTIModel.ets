// MBTI 模型 - 与iOS版本共用相同数据
// 颜色方案与iOS保持一致

// MBTI 维度枚举
export enum MBTIDimension {
  EI = 'EI',  // 外向/内向
  SN = 'SN',  // 感觉/直觉
  TF = 'TF',  // 思考/情感
  JP = 'JP'   // 判断/知觉
}

// MBTI 分组
export enum MBTIGroup {
  Analyst = 'analyst',     // 分析师 - 紫色
  Diplomat = 'diplomat',   // 外交家 - 绿色
  Sentinel = 'sentinel',   // 守护者 - 蓝色
  Explorer = 'explorer'    // 探险家 - 黄色
}

// 分组颜色 - 与iOS保持一致
export const MBTIGroupColors: Record<string, string> = {
  'analyst': '#88619A',   // 紫色
  'diplomat': '#33A474',  // 绿色
  'sentinel': '#4298B4',  // 蓝色
  'explorer': '#E4AE3A'   // 黄色
};

// 分组名称
export const MBTIGroupNames: Record<string, string> = {
  'analyst': '分析师',
  'diplomat': '外交家',
  'sentinel': '守护者',
  'explorer': '探险家'
};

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
  selectedOption: string;
}


// MBTI 16种人格类型
export type MBTIType = 'INTJ' | 'INTP' | 'ENTJ' | 'ENTP' |
                       'INFJ' | 'INFP' | 'ENFJ' | 'ENFP' |
                       'ISTJ' | 'ISFJ' | 'ESTJ' | 'ESFJ' |
                       'ISTP' | 'ISFP' | 'ESTP' | 'ESFP';

// MBTI 分数类
export class MBTIScores {
  E: number = 0;
  I: number = 0;
  S: number = 0;
  N: number = 0;
  T: number = 0;
  F: number = 0;
  J: number = 0;
  P: number = 0;

  constructor(e: number = 0, i: number = 0, s: number = 0, n: number = 0,
    t: number = 0, f: number = 0, j: number = 0, p: number = 0) {
    this.E = e;
    this.I = i;
    this.S = s;
    this.N = n;
    this.T = t;
    this.F = f;
    this.J = j;
    this.P = p;
  }
}

// MBTI 测试结果类
export class MBTIResult {
  id: string = '';
  type: MBTIType = 'INTJ';
  testDate: Date = new Date();
  scores: MBTIScores = new MBTIScores();

  constructor(id: string = '', type: MBTIType = 'INTJ', testDate: Date = new Date(), scores: MBTIScores = new MBTIScores()) {
    this.id = id;
    this.type = type;
    this.testDate = testDate;
    this.scores = scores;
  }
}

// MBTI 类型信息
export interface MBTITypeInfo {
  type: MBTIType;
  name: string;
  description: string;
  careers: string[];
  strengths: string[];
  challenges: string[];
  workplace: string;
  relationships: string;
  growth: string[];
  group: MBTIGroup;
  color: string;
}

// 获取类型分组
function getTypeGroup(type: MBTIType): MBTIGroup {
  if (['INTJ', 'INTP', 'ENTJ', 'ENTP'].includes(type)) return MBTIGroup.Analyst;
  if (['INFJ', 'INFP', 'ENFJ', 'ENFP'].includes(type)) return MBTIGroup.Diplomat;
  if (['ISTJ', 'ISFJ', 'ESTJ', 'ESFJ'].includes(type)) return MBTIGroup.Sentinel;
  return MBTIGroup.Explorer;
}

// 获取类型颜色
function getTypeColor(type: MBTIType): string {
  const group = getTypeGroup(type);
  return MBTIGroupColors[group];
}


// MBTI 类型数据 - 与iOS版本保持一致
export const MBTITypeData: Record<MBTIType, MBTITypeInfo> = {
  'INTJ': {
    type: 'INTJ',
    name: '建筑师',
    description: '富有想象力和战略思维的思想家，一切皆在计划之中。独立、有远见、追求完美，善于制定长期计划并执行。在职场中，适合需要战略规划和独立思考的岗位。',
    careers: ['战略规划师', '数据分析师', '架构师', '科学家', '程序员', '咨询顾问'],
    strengths: ['战略思维能力强，善于制定长期规划和解决复杂问题', '独立自主，不依赖他人认可，专注于自己的目标', '追求卓越，对自己和工作有很高的标准', '善于学习新知识，能快速掌握复杂概念和系统'],
    challenges: ['可能显得过于冷漠或傲慢，需要学会表达关心', '对他人的情感需求不够敏感，容易忽视人际关系', '过于追求完美，可能导致决策缓慢或过度批判'],
    workplace: '在职场中，INTJ 是出色的战略规划者和问题解决者。他们喜欢独立工作，不喜欢被过多干预。INTJ 适合需要深度思考和长期规划的岗位，如技术架构、战略咨询、研发等。',
    relationships: 'INTJ 在人际关系中重视深度而非广度，他们倾向于与少数志同道合的人建立深厚的联系。虽然表面上可能显得冷淡，但一旦建立信任，INTJ 会是非常忠诚和支持的朋友。',
    growth: ['培养情商，学会识别和回应他人的情感需求，建立更温暖的人际关系', '接受不完美，学会在适当时候做出决定，不要过度分析', '开放心态接受不同观点，有时直觉和情感也是重要的决策因素'],
    group: MBTIGroup.Analyst,
    color: '#88619A'
  },
  'INTP': {
    type: 'INTP',
    name: '逻辑学家',
    description: '具有创造力的发明家，对知识有着不懈的追求。喜欢分析和解决复杂问题，追求逻辑和效率。在职场中，适合需要深度思考和创新的技术岗位。',
    careers: ['程序员', '科学家', '数据分析师', '研究员', '架构师', '工程师'],
    strengths: ['逻辑思维能力极强，善于分析和解决抽象问题', '创造力丰富，能够产生独特创新的想法和理论', '客观公正，能够不带偏见地评估情况和信息', '求知欲强烈，对学习新知识有无限的热情'],
    challenges: ['可能过于沉浸在思考中，忽视实际执行和截止日期', '社交互动可能让人感到疲惫，需要学会与他人合作', '可能对常规任务缺乏耐心，需要培养执行力'],
    workplace: 'INTP 在职场中是出色的问题分析师和创新者。他们擅长处理复杂的技术问题和理论工作，喜欢自由度高的工作环境。',
    relationships: 'INTP 在人际关系中倾向于保持一定距离，但与志趣相投的人可以建立深厚的智识上的友谊。他们欣赏能够进行深度讨论的朋友。',
    growth: ['设定明确的目标和截止日期，将想法转化为实际行动', '培养社交技能，学会与他人建立更紧密的情感联系', '接受有些问题没有完美答案，学会在不确定中做出决定'],
    group: MBTIGroup.Analyst,
    color: '#88619A'
  },
  'ENTJ': {
    type: 'ENTJ',
    name: '指挥官',
    description: '大胆、富有想象力且意志强大的领导者，总能找到解决方法。天生的领导者，善于组织和管理，追求效率和成就。在职场中，适合管理和领导岗位。',
    careers: ['CEO/总经理', '项目经理', '律师', '咨询顾问', '创业者', '银行家'],
    strengths: ['天生的领导力，善于组织团队实现目标', '战略眼光出色，能看到全局并制定有效计划', '自信果断，能在压力下做出明智决策', '高效执行，追求结果，能推动项目快速前进'],
    challenges: ['可能过于强势，需要学会倾听他人意见', '对情感问题可能不够敏感，容易伤害他人', '可能过于追求效率，忽视团队成员的感受'],
    workplace: 'ENTJ 在职场中是天生的领导者和管理者。他们善于制定战略、分配资源和推动执行。',
    relationships: 'ENTJ 在人际关系中追求深度和效率，他们欣赏有能力、有野心的人。虽然可能显得强势，但对亲近的人非常忠诚和支持。',
    growth: ['培养耐心和同理心，学会倾听和理解他人的感受', '接受有时候过程和人际关系与结果同样重要', '给自己和他人犯错的空间，不要过于苛刻'],
    group: MBTIGroup.Analyst,
    color: '#88619A'
  },
  'ENTP': {
    type: 'ENTP',
    name: '辩论家',
    description: '聪明好奇的思想家，不会放弃任何智力上的挑战。喜欢辩论和探索新想法，富有创造力。在职场中，适合需要创新和解决问题的岗位。',
    careers: ['创业者', '咨询顾问', '市场营销', '律师', '记者', '设计师'],
    strengths: ['思维敏捷，善于从多角度分析问题', '创新能力强，能产生大量新颖的想法', '口才出色，善于说服和辩论', '适应能力强，能快速应对变化和挑战'],
    challenges: ['可能过于喜欢辩论，有时显得好争论', '想法很多但执行力可能不足，容易分心', '可能忽视他人的情感反应，过于理性'],
    workplace: 'ENTP 在职场中是出色的创新者和问题解决者。他们擅长头脑风暴、战略规划和开拓新市场。',
    relationships: 'ENTP 在人际关系中充满活力和魅力，他们喜欢与聪明、有趣的人交往。享受智识上的交流和友好的辩论。',
    growth: ['培养专注力，选择重要的项目并坚持到底', '学会区分辩论和争吵，注意维护人际关系', '重视他人的情感需求，不要总是用逻辑回应一切'],
    group: MBTIGroup.Analyst,
    color: '#88619A'
  },
  'INFJ': {
    type: 'INFJ',
    name: '提倡者',
    description: '安静而神秘，同时鼓舞人心且不知疲倦的理想主义者。富有洞察力和同理心，追求有意义的人际关系。在职场中，适合需要理解他人和提供帮助的岗位。',
    careers: ['心理咨询师', '作家/编辑', '心理学家', '人力资源', '教师', '设计师'],
    strengths: ['洞察力敏锐，能理解他人未说出口的需求和动机', '理想主义，对改善他人生活有强烈的使命感', '创造力丰富，能用独特方式表达复杂的想法', '决心坚定，一旦确定目标会全力以赴'],
    challenges: ['可能过于理想化，对现实感到失望', '过于关注他人需求，容易忽视自己的需要', '可能过于敏感，容易被负面情绪影响'],
    workplace: 'INFJ 在职场中是有远见的策划者和人才培养者。他们擅长理解人、激励团队，适合咨询、人力资源、教育等需要同理心的岗位。',
    relationships: 'INFJ 在人际关系中追求深度和真诚的连接。他们是出色的倾听者，能够深刻理解他人的感受。',
    growth: ['设定健康的边界，学会说不，照顾好自己的需求', '接受世界的不完美，专注于能够改变的事情', '培养实用技能，将理想转化为可行的行动计划'],
    group: MBTIGroup.Diplomat,
    color: '#33A474'
  },
  'INFP': {
    type: 'INFP',
    name: '调停者',
    description: '诗意、善良的利他主义者，总是热心地为正义事业提供帮助。理想主义者，追求内心的价值观，富有创造力。在职场中，适合需要创意和人文关怀的岗位。',
    careers: ['作家/编辑', '设计师', '心理咨询师', '艺术家', '心理学家', '教师'],
    strengths: ['理想主义，对价值观和信念有强烈的坚持', '创造力丰富，在艺术和写作方面有独特天赋', '同理心强，能够深刻理解和接纳他人', '开放包容，尊重差异，追求和谐的人际关系'],
    challenges: ['可能过于理想化，难以接受现实的局限', '情绪敏感，容易受到批评的影响', '可能在实际执行和决策方面缺乏效率'],
    workplace: 'INFP 在职场中是富有创意的贡献者和价值观的守护者。他们擅长创意工作、写作、设计等能表达个人价值观的岗位。',
    relationships: 'INFP 在人际关系中寻求深度和真诚。他们是理想化的伴侣和朋友，能够给予无条件的支持和理解。',
    growth: ['培养实践能力，将创意转化为具体成果', '学会接受建设性批评，将其视为成长的机会', '设定明确的目标和计划，不要只停留在想象阶段'],
    group: MBTIGroup.Diplomat,
    color: '#33A474'
  },
  'ENFJ': {
    type: 'ENFJ',
    name: '主人公',
    description: '富有魅力、鼓舞人心的领导者，能够吸引听众。善于理解他人，富有同理心，追求和谐的人际关系。在职场中，适合需要激励他人和团队合作的岗位。',
    careers: ['教师', '人力资源', '心理咨询师', '项目经理', '市场营销', '记者'],
    strengths: ['领导力强，能够激励和带动团队', '同理心丰富，善于理解和满足他人需求', '沟通能力出色，能够清晰表达并说服他人', '责任心强，对承诺和目标有强烈的使命感'],
    challenges: ['可能过于关注他人认可，忽视自己需求', '难以拒绝他人，可能承担过多责任', '对批评敏感，可能将他人的问题内化为自己的责任'],
    workplace: 'ENFJ 在职场中是出色的团队领导者和人才培养者。他们擅长激励团队、协调关系，适合人力资源、教育、管理等需要人际技能的岗位。',
    relationships: 'ENFJ 在人际关系中是热情慷慨的给予者。他们善于创造和谐的关系，能够让周围的人感到被理解和支持。',
    growth: ['学会优先考虑自己的需求，不要总是牺牲自己', '接受你无法解决所有人的问题，有些事情不是你的责任', '培养独处的能力，在照顾他人之前先照顾好自己'],
    group: MBTIGroup.Diplomat,
    color: '#33A474'
  },
  'ENFP': {
    type: 'ENFP',
    name: '竞选者',
    description: '热情、有创造力、社交能力强的自由精神者，总能找到微笑的理由。乐观开朗，喜欢探索新事物，富有感染力。在职场中，适合需要创意和人际交往的岗位。',
    careers: ['市场营销', '咨询顾问', '记者', '设计师', '教师', '活动策划'],
    strengths: ['热情洋溢，能感染和激励周围的人', '创意丰富，善于发现可能性和新机会', '社交能力强，能与各种人建立良好关系', '灵活适应，能快速应对变化和新情况'],
    challenges: ['可能过于分散精力，难以专注完成项目', '情绪波动较大，需要学会管理情绪', '可能过于理想化，忽视实际限制'],
    workplace: 'ENFP 在职场中是充满活力的创意者和连接者。他们擅长头脑风暴、公关营销、创意策划等需要热情和创意的岗位。',
    relationships: 'ENFP 在人际关系中热情开放，能够快速与他人建立联系。他们善于发现他人的优点，并给予真诚的赞美和支持。',
    growth: ['培养专注力和执行力，将创意转化为成果', '学会面对和处理负面情绪，而不是逃避', '重视承诺和跟进，建立可靠的信誉'],
    group: MBTIGroup.Diplomat,
    color: '#33A474'
  },
  'ISTJ': {
    type: 'ISTJ',
    name: '物流师',
    description: '实际且注重事实的人，其可靠性不容置疑。负责任、有条理、追求稳定，善于执行和遵守规则。在职场中，适合需要精确和可靠的岗位。',
    careers: ['会计师', '审计师', '项目经理', '工程师', '公务员', '银行家'],
    strengths: ['可靠负责，始终如一地完成承诺和任务', '组织能力强，善于制定和执行计划', '注重细节，能确保工作的准确性和质量', '实事求是，以事实和逻辑为基础做决策'],
    challenges: ['可能过于固守传统，对变化持保守态度', '可能不够灵活，难以适应意外情况', '可能过于注重规则，忽视人情和创意'],
    workplace: 'ISTJ 在职场中是可靠的执行者和守护者。他们擅长管理流程、保障质量，适合财务、审计、项目管理等需要精确和可靠的岗位。',
    relationships: 'ISTJ 在人际关系中重视忠诚和承诺。他们可能不善于表达情感，但会用行动证明自己的关心。',
    growth: ['培养灵活性，接受变化是生活的一部分', '学会表达情感，让他人知道你的关心', '偶尔尝试新事物，走出舒适区探索可能性'],
    group: MBTIGroup.Sentinel,
    color: '#4298B4'
  },
  'ISFJ': {
    type: 'ISFJ',
    name: '守卫者',
    description: '非常专注且温暖的守护者，随时准备保护他们所爱的人。细心周到，乐于助人，追求和谐的环境。在职场中，适合需要耐心和关怀的服务岗位。',
    careers: ['护士', '教师', '行政人员', '人力资源', '会计师', '心理咨询师'],
    strengths: ['体贴周到，善于关注和满足他人需求', '可靠尽责，能够持续稳定地完成工作', '记忆力好，能记住他人的偏好和重要细节', '耐心细致，在需要细心呵护的工作中表现出色'],
    challenges: ['可能过于在意他人看法，难以拒绝请求', '可能压抑自己的需求，过度牺牲自己', '可能过于害怕冲突，回避必要的对抗'],
    workplace: 'ISFJ 在职场中是贴心的支持者和服务提供者。他们擅长照顾细节、服务他人，适合医疗护理、教育、行政等需要耐心和关怀的岗位。',
    relationships: 'ISFJ 在人际关系中是温暖体贴的给予者。他们会记住他人的喜好和需求，并默默地提供支持。',
    growth: ['学会设定边界，照顾好自己的需求', '勇敢表达不同意见，健康的冲突是关系的一部分', '培养自信，相信自己的判断和价值'],
    group: MBTIGroup.Sentinel,
    color: '#4298B4'
  },
  'ESTJ': {
    type: 'ESTJ',
    name: '总经理',
    description: '出色的管理者，在管理事务或人员方面无与伦比。务实高效，善于组织和执行，追求秩序和规则。在职场中，适合管理和行政岗位。',
    careers: ['项目经理', '公务员', '银行家', '律师', '会计师', '工程师'],
    strengths: ['组织能力出色，善于建立系统和流程', '执行力强，能够高效地完成目标', '诚实直接，沟通清晰明确', '责任感强，对承诺和职责有强烈的使命感'],
    challenges: ['可能过于固执，难以接受不同意见', '可能过于关注规则，忽视个人情况和感受', '可能显得过于强势和控制'],
    workplace: 'ESTJ 在职场中是高效的管理者和组织者。他们擅长制定规则、监督执行，适合运营管理、行政、法律等需要组织和控制的岗位。',
    relationships: 'ESTJ 在人际关系中重视传统和承诺。他们是可靠的家庭成员和朋友，会积极承担责任。',
    growth: ['培养耐心，倾听他人的想法和感受', '接受不同做事方式的价值，不要过于坚持自己的方法', '学会在控制和灵活性之间找到平衡'],
    group: MBTIGroup.Sentinel,
    color: '#4298B4'
  },
  'ESFJ': {
    type: 'ESFJ',
    name: '执政官',
    description: '非常关心他人的人，善于社交，受欢迎，总是热心帮助他人。热情友好，善于照顾他人，追求和谐的社交关系。在职场中，适合需要人际交往和服务的岗位。',
    careers: ['人力资源', '护士', '教师', '销售', '行政人员', '活动策划'],
    strengths: ['社交能力强，善于建立和维护人际关系', '关心他人，能够敏锐地察觉他人的需求', '组织能力好，擅长协调活动和团队', '忠诚可靠，对朋友和家人有强烈的责任感'],
    challenges: ['可能过于在意他人看法，忽视自己需求', '可能难以处理批评，容易感到受伤', '可能过于传统，难以接受不同的生活方式'],
    workplace: 'ESFJ 在职场中是出色的团队协调者和服务提供者。他们擅长人际沟通、客户服务，适合人力资源、销售、活动策划等需要人际技能的岗位。',
    relationships: 'ESFJ 在人际关系中是温暖慷慨的给予者。他们善于照顾他人，创造温馨的家庭和友谊氛围。',
    growth: ['培养独立思考，不要过于依赖他人认可', '接受批评是成长的机会，不要将其个人化', '尊重不同的生活方式和价值观'],
    group: MBTIGroup.Sentinel,
    color: '#4298B4'
  },
  'ISTP': {
    type: 'ISTP',
    name: '鉴赏家',
    description: '大胆而实际的实验者，掌握各种工具。善于动手解决问题，喜欢探索事物的运作方式。在职场中，适合需要实践和技术能力的岗位。',
    careers: ['工程师', '技术员', '飞行员', '数据分析师', '程序员', '运动员'],
    strengths: ['动手能力强，善于解决实际问题', '冷静沉着，能在危机中保持理性', '适应能力强，能快速应对变化', '独立自主，不需要过多指导就能完成工作'],
    challenges: ['可能过于冷漠，难以表达情感', '可能对长期承诺感到不安，追求自由', '可能过于冒险，忽视潜在危险'],
    workplace: 'ISTP 在职场中是出色的问题解决者和实践者。他们擅长处理机械、技术、紧急情况等需要动手能力的工作。',
    relationships: 'ISTP 在人际关系中倾向于保持一定距离，但他们会用行动而非言语表达关心。他们欣赏独立且不过于情绪化的伴侣。',
    growth: ['学会表达情感，让他人了解你的内心世界', '培养长期规划能力，不要只关注当下', '在追求自由的同时，也要重视承诺和责任'],
    group: MBTIGroup.Explorer,
    color: '#E4AE3A'
  },
  'ISFP': {
    type: 'ISFP',
    name: '探险家',
    description: '灵活和有魅力的艺术家，时刻准备探索和体验新事物。富有艺术感，追求自由和美感，善于感受当下。在职场中，适合需要创意和审美的岗位。',
    careers: ['设计师', '艺术家', '护士', '厨师', '表演者', '教师'],
    strengths: ['艺术感强，善于创造美和表达情感', '善良温和，关心他人和自然', '活在当下，能够享受生活中的美好时刻', '灵活适应，能自然地应对变化'],
    challenges: ['可能过于敏感，容易受到批评影响', '可能回避冲突，难以表达不满', '可能缺乏长期规划，过于关注当下'],
    workplace: 'ISFP 在职场中是富有创意的艺术家和和谐的团队成员。他们擅长设计、艺术、服务等能发挥创意和关怀的岗位。',
    relationships: 'ISFP 在人际关系中温暖体贴，能够敏锐地感知他人的情绪。他们追求和谐的关系，会尽力避免冲突。',
    growth: ['学会表达自己的意见和需求，不要总是迎合', '培养长期规划能力，为未来做准备', '接受冲突是健康关系的一部分，学会处理分歧'],
    group: MBTIGroup.Explorer,
    color: '#E4AE3A'
  },
  'ESTP': {
    type: 'ESTP',
    name: '企业家',
    description: '聪明、精力充沛、善于感知的人，真正享受生活在边缘。行动导向，善于应对变化，喜欢冒险和挑战。在职场中，适合需要灵活应变和行动力的岗位。',
    careers: ['销售', '创业者', '市场营销', '运动员', '飞行员', '项目经理'],
    strengths: ['行动力强，能够快速做出决策并执行', '适应能力强，在变化中如鱼得水', '社交能力出色，能与各种人建立关系', '观察力敏锐，能快速把握情况和机会'],
    challenges: ['可能过于冲动，忽视长期后果', '可能对细节和规则缺乏耐心', '可能在情感上显得浅薄，难以进行深度连接'],
    workplace: 'ESTP 在职场中是充满能量的行动者和问题解决者。他们擅长销售、创业、紧急应对等需要快速反应和人际技能的岗位。',
    relationships: 'ESTP 在人际关系中充满魅力和活力，能够让周围的人感到兴奋。他们喜欢冒险和新体验。',
    growth: ['培养耐心和长期思考能力', '学会在行动前考虑后果和他人感受', '投入时间建立深层的人际关系'],
    group: MBTIGroup.Explorer,
    color: '#E4AE3A'
  },
  'ESFP': {
    type: 'ESFP',
    name: '表演者',
    description: '自发、精力充沛、热情的表演者，生活永远不会围绕着他们无聊。热爱生活，善于社交，喜欢娱乐和表演。在职场中，适合需要社交和表现力的岗位。',
    careers: ['表演者', '销售', '教师', '活动策划', '市场营销', '设计师'],
    strengths: ['热情洋溢，能够感染和激励他人', '善于社交，能与各种人建立友好关系', '活在当下，能够充分享受生活', '实用主义，善于解决眼前的问题'],
    challenges: ['可能过于追求刺激，忽视长期规划', '可能难以专注于不有趣的任务', '可能过于敏感批评，需要他人认可'],
    workplace: 'ESFP 在职场中是充满活力的表演者和连接者。他们擅长销售、娱乐、活动策划等需要人际魅力和创意的岗位。',
    relationships: 'ESFP 在人际关系中热情开放，是派对的灵魂人物。他们善于让他人感到快乐和被接纳。',
    growth: ['培养长期规划能力，为未来做准备', '学会处理不那么有趣但重要的责任', '在寻求外界认可的同时，也要培养内在的自我价值感'],
    group: MBTIGroup.Explorer,
    color: '#E4AE3A'
  }
};


// MBTI 测试题目 - 48题专业版（每维度12题）- 与iOS版本保持一致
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
  const scores = new MBTIScores();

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

  return new MBTIResult(
    Date.now().toString(),
    type,
    new Date(),
    scores
  );
}
