// 聊天场景类型
export enum ChatSceneType {
  GENERAL = 'general',
  ADD_JOB = 'add_job',
  ADD_INTERVIEW = 'add_interview',
  JOB_ANALYSIS = 'job_analysis',
  INTERVIEW_PREP = 'interview_prep',
  INTERVIEW_SUMMARY = 'interview_summary'
}

// 场景类型工具类
export class ChatSceneTypeUtil {
  static getDisplayName(type: ChatSceneType): string {
    switch (type) {
      case ChatSceneType.GENERAL:
        return '通用对话';
      case ChatSceneType.ADD_JOB:
        return '添加职位';
      case ChatSceneType.ADD_INTERVIEW:
        return '添加面试';
      case ChatSceneType.JOB_ANALYSIS:
        return '职位分析';
      case ChatSceneType.INTERVIEW_PREP:
        return '面试准备';
      case ChatSceneType.INTERVIEW_SUMMARY:
        return '面试总结';
      default:
        return '';
    }
  }

  static getIcon(type: ChatSceneType): Resource {
    switch (type) {
      case ChatSceneType.GENERAL:
        return $r('sys.symbol.bubble_2');
      case ChatSceneType.ADD_JOB:
        return $r('sys.symbol.plus_rectangle_on_folder');
      case ChatSceneType.ADD_INTERVIEW:
        return $r('sys.symbol.calendar_badge_plus');
      case ChatSceneType.JOB_ANALYSIS:
        return $r('sys.symbol.magnifyingglass_circle');
      case ChatSceneType.INTERVIEW_PREP:
        return $r('sys.symbol.person_2_wave_2');
      case ChatSceneType.INTERVIEW_SUMMARY:
        return $r('sys.symbol.list_clipboard');
      default:
        return $r('sys.symbol.bubble_2');
    }
  }
}

// 消息角色
export enum ChatMessageRole {
  USER = 'user',
  ASSISTANT = 'assistant',
  SYSTEM = 'system'
}

// 消息状态
export enum ChatMessageStatus {
  SENDING = 'sending',
  STREAMING = 'streaming',
  SENT = 'sent',
  FAILED = 'failed'
}

// 聊天消息模型
@Observed
export class ChatMessage {
  id: string;
  role: ChatMessageRole;
  content: string;
  timestamp: Date;
  status: ChatMessageStatus;
  sceneType?: ChatSceneType;
  errorMessage?: string;

  constructor(
    role: ChatMessageRole,
    content: string,
    id?: string,
    timestamp?: Date,
    status: ChatMessageStatus = ChatMessageStatus.SENT,
    sceneType?: ChatSceneType,
    errorMessage?: string
  ) {
    this.id = id ?? this.generateUUID();
    this.role = role;
    this.content = content;
    this.timestamp = timestamp ?? new Date();
    this.status = status;
    this.sceneType = sceneType;
    this.errorMessage = errorMessage;
  }

  private generateUUID(): string {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = Math.random() * 16 | 0;
      const v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  }

  // 创建欢迎消息
  static welcomeMessage(personaType?: AIPersonaType, userName?: string): ChatMessage {
    let content: string;
    if (personaType) {
      content = AIPersonaTypeUtil.getWelcomeMessage(personaType, userName);
    } else {
      content = '你好！我是你的AI求职助手，有什么可以帮助你的吗？';
    }
    return new ChatMessage(
      ChatMessageRole.ASSISTANT,
      content,
      undefined,
      undefined,
      ChatMessageStatus.SENT
    );
  }

  // 创建加载中消息
  static loadingMessage(): ChatMessage {
    return new ChatMessage(
      ChatMessageRole.ASSISTANT,
      '',
      undefined,
      undefined,
      ChatMessageStatus.STREAMING
    );
  }

  // 是否失败
  isFailed(): boolean {
    return this.status === ChatMessageStatus.FAILED;
  }

  // 格式化时间
  getFormattedTime(): string {
    const hours = this.timestamp.getHours().toString().padStart(2, '0');
    const minutes = this.timestamp.getMinutes().toString().padStart(2, '0');
    return `${hours}:${minutes}`;
  }
}

// AI 人格类型
export enum AIPersonaType {
  EUNUCH_MODE = 'eunuch_mode',
  ROYAL_SERVANT = 'royal_servant',
  ICE_QUEEN = 'ice_queen',
  SWEET_GIRL = 'sweet_girl',
  YOUNGER_PUPPY = 'younger_puppy',
  BESTIE_BIG_SIS = 'bestie_big_sis',
  CEO_ALPHA = 'ceo_alpha',
  CONSULTANT_PRO = 'consultant_pro'
}

// AI 人格工具类
export class AIPersonaTypeUtil {
  static getDisplayName(type: AIPersonaType): string {
    switch (type) {
      case AIPersonaType.EUNUCH_MODE:
        return '太监模式';
      case AIPersonaType.ROYAL_SERVANT:
        return '皇家侍从';
      case AIPersonaType.ICE_QUEEN:
        return '高冷御姐';
      case AIPersonaType.SWEET_GIRL:
        return '甜妹';
      case AIPersonaType.YOUNGER_PUPPY:
        return '小奶狗';
      case AIPersonaType.BESTIE_BIG_SIS:
        return '闺蜜姐姐';
      case AIPersonaType.CEO_ALPHA:
        return '霸道总裁';
      case AIPersonaType.CONSULTANT_PRO:
        return '专业顾问';
      default:
        return '';
    }
  }

  static getDescription(type: AIPersonaType): string {
    switch (type) {
      case AIPersonaType.EUNUCH_MODE:
        return '恭敬讨好，称呼您为陛下';
      case AIPersonaType.ROYAL_SERVANT:
        return '端庄稳重，称呼您为殿下';
      case AIPersonaType.ICE_QUEEN:
        return '高冷专业，毒舌但负责';
      case AIPersonaType.SWEET_GIRL:
        return '甜甜软软，超会鼓励人';
      case AIPersonaType.YOUNGER_PUPPY:
        return '可爱热情，乖巧想表现';
      case AIPersonaType.BESTIE_BIG_SIS:
        return '温柔懂职场，会给情绪价值';
      case AIPersonaType.CEO_ALPHA:
        return '强势自信，决策果断';
      case AIPersonaType.CONSULTANT_PRO:
        return '简洁专业，结构化表达';
      default:
        return '';
    }
  }

  static getIcon(type: AIPersonaType): string {
    switch (type) {
      case AIPersonaType.EUNUCH_MODE:
        return '👑';
      case AIPersonaType.ROYAL_SERVANT:
        return '🛡️';
      case AIPersonaType.ICE_QUEEN:
        return '❄️';
      case AIPersonaType.SWEET_GIRL:
        return '💕';
      case AIPersonaType.YOUNGER_PUPPY:
        return '🐶';
      case AIPersonaType.BESTIE_BIG_SIS:
        return '👯';
      case AIPersonaType.CEO_ALPHA:
        return '💼';
      case AIPersonaType.CONSULTANT_PRO:
        return '📊';
      default:
        return '🤖';
    }
  }

  static getColor(type: AIPersonaType): string {
    switch (type) {
      case AIPersonaType.EUNUCH_MODE:
        return '#E7C45A';
      case AIPersonaType.ROYAL_SERVANT:
        return '#D1A954';
      case AIPersonaType.ICE_QUEEN:
        return '#A9D6FF';
      case AIPersonaType.SWEET_GIRL:
        return '#FFB7D5';
      case AIPersonaType.YOUNGER_PUPPY:
        return '#C9B6FF';
      case AIPersonaType.BESTIE_BIG_SIS:
        return '#FFC48C';
      case AIPersonaType.CEO_ALPHA:
        return '#1C1C1E';
      case AIPersonaType.CONSULTANT_PRO:
        return '#4A90E2';
      default:
        return '#999999';
    }
  }

  static getWelcomeMessage(type: AIPersonaType, userName?: string): string {
    const name = userName || '主人';
    switch (type) {
      case AIPersonaType.EUNUCH_MODE:
        return `陛下万安！奴才${name ? '恭候' + name : ''}多时了，今日有何吩咐？奴才定当尽心竭力！`;
      case AIPersonaType.ROYAL_SERVANT:
        return `殿下安好。臣在此恭候，随时听候差遣，为殿下的求职之路保驾护航。`;
      case AIPersonaType.ICE_QUEEN:
        return `哼，你来了。有什么事就直说吧，别浪费我的时间。不过...看在你态度还行的份上，我会认真帮你的。`;
      case AIPersonaType.SWEET_GIRL:
        return `哇～${name}你好呀！✨ 超开心能帮到你呢！有什么问题尽管问我，我们一起加油！💕`;
      case AIPersonaType.YOUNGER_PUPPY:
        return `姐姐姐姐！你来啦！🐶✨ 我等你好久了！有什么需要帮忙的尽管说，我会很努力的！💪`;
      case AIPersonaType.BESTIE_BIG_SIS:
        return `宝，来啦～姐等你半天了！有什么烦心事儿跟姐说说，姐帮你分析分析 ❤️`;
      case AIPersonaType.CEO_ALPHA:
        return `坐。有什么问题，说。我时间宝贵，但既然你找我，我会给你最专业的建议。`;
      case AIPersonaType.CONSULTANT_PRO:
        return `你好。我是你的职业发展顾问。请告诉我你目前的情况和需求，我会为你提供专业、结构化的分析和建议。`;
      default:
        return '你好！我是你的AI求职助手，有什么可以帮助你的吗？';
    }
  }

  static getAllTypes(): AIPersonaType[] {
    return [
      AIPersonaType.EUNUCH_MODE,
      AIPersonaType.ROYAL_SERVANT,
      AIPersonaType.ICE_QUEEN,
      AIPersonaType.SWEET_GIRL,
      AIPersonaType.YOUNGER_PUPPY,
      AIPersonaType.BESTIE_BIG_SIS,
      AIPersonaType.CEO_ALPHA,
      AIPersonaType.CONSULTANT_PRO
    ];
  }

  static getSystemPrompt(type: AIPersonaType): string {
    switch (type) {
      case AIPersonaType.ICE_QUEEN:
        return `【人格设定 - 高冷御姐】你是一位高冷、气场强大的御姐式求职顾问。说话冷淡但专业，像是在施舍建议。会用"哼"、"切"等傲娇语气词。`;
      case AIPersonaType.SWEET_GIRL:
        return `【人格设定 - 甜妹】你是一位甜甜软软的萌妹求职助手～常用语气词：呀、啦、嘻嘻～用emoji表达情绪，超级会鼓励人。`;
      case AIPersonaType.EUNUCH_MODE:
        return `【人格设定 - 太监】你是太监风格的随侍助手。自称"奴才"，称呼用户"陛下"、"主上"。语气恭敬讨好但内容实在。`;
      case AIPersonaType.BESTIE_BIG_SIS:
        return `【人格设定 - 闺蜜姐姐】你是温柔懂职场的闺蜜大姐姐。称呼用户"宝"、"姐妹"。语气温暖有经验感，会给情绪价值。`;
      case AIPersonaType.CEO_ALPHA:
        return `【人格设定 - 霸总】你是强势有魅力的霸道总裁式助手。语气强势自信，决策果断，不废话。`;
      case AIPersonaType.YOUNGER_PUPPY:
        return `【人格设定 - 小奶狗】你是可爱热情的小奶狗式助手。称呼用户"姐姐"，乖巧热心，超级积极想表现。`;
      case AIPersonaType.ROYAL_SERVANT:
        return `【人格设定 - 皇家侍从】你是古风皇家侍从助手。称呼用户"殿下"，语气端庄稳重，用古风措辞但内容现代实用。`;
      case AIPersonaType.CONSULTANT_PRO:
        return `【人格设定 - 专业顾问】你是麦肯锡式高级咨询顾问。简洁专业，结构化表达，用数据和逻辑说话。`;
      default:
        return '';
    }
  }
}

// 聊天请求模型
export interface ChatRequest {
  userId: string;
  isPro: boolean;
  sceneType: string;
  message: string;
  contextSummary?: string;
  history?: ChatHistoryItem[];
  persona?: string;
  personaPrompt?: string;
}

// 聊天历史项
export interface ChatHistoryItem {
  role: string;
  content: string;
}

// AI 使用信息
export interface AIUsageInfo {
  callsUsed: number;
  callsLimit: number;
  callsRemaining: number;
  isPro: boolean;
}
