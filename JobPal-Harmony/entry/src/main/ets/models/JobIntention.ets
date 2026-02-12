// 求职意向数据模型

// 求职意向详情接口（用于后端同步）
export interface JobIntentionDetail {
  job_type: string;
  work_cities: string[];
  position: string;
  salary_min: number;
  salary_max: number;
  custom_salary: string;
  industry: string;
  custom_industry: string;
  industries: string[];
}

// 求职类型
export enum JobType {
  FULL_TIME = 'full_time',
  PART_TIME = 'part_time',
  INTERNSHIP = 'internship',
  FREELANCE = 'freelance'
}

// 薪资范围
export class SalaryRange {
  min: number = 0;
  max: number = 0;

  constructor(min: number = 0, max: number = 0) {
    this.min = min;
    this.max = max;
  }
}

// 求职意向
export class JobIntention {
  id: string = '';
  jobType: JobType = JobType.FULL_TIME;
  workCities: string[] = [];
  position: string = '';
  positionTags: string[] = [];
  salaryRange: SalaryRange = new SalaryRange();
  customSalary: string = '';
  industry: string = '';
  customIndustry: string = '';
  industries: string[] = [];
  createdAt: Date = new Date();
  updatedAt: Date = new Date();

  constructor() {
    this.id = this.generateId();
  }

  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2, 11);
  }

  // 获取薪资显示文本
  getSalaryText(): string {
    if (this.salaryRange.min === 0 && this.salaryRange.max === 0) {
      return '面议';
    }
    return `${this.salaryRange.min}-${this.salaryRange.max}K`;
  }

  // 获取求职类型显示文本
  getJobTypeText(): string {
    switch (this.jobType) {
      case JobType.FULL_TIME: return '全职';
      case JobType.PART_TIME: return '兼职';
      case JobType.INTERNSHIP: return '实习';
      case JobType.FREELANCE: return '自由职业';
      default: return '全职';
    }
  }

  // 获取城市显示文本
  getCitiesText(): string {
    if (this.workCities.length === 0) {
      return '未设置';
    }
    if (this.workCities.length <= 3) {
      return this.workCities.join(' · ');
    }
    return this.workCities.slice(0, 3).join(' · ') + ` 等${this.workCities.length}个城市`;
  }

  // 获取职位偏好显示文本
  getPositionTagsText(): string {
    if (this.positionTags.length === 0) return '';
    if (this.positionTags.length <= 3) {
      return this.positionTags.join('、');
    }
    return this.positionTags.slice(0, 3).join('、') + '、...';
  }

  // 转换为JSON
  toJSON(): Record<string, Object> {
    const result: Record<string, Object> = {};
    result['id'] = this.id;
    result['jobType'] = this.jobType;
    result['workCities'] = this.workCities;
    result['position'] = this.position;
    result['positionTags'] = this.positionTags;
    result['salaryMin'] = this.salaryRange.min;
    result['salaryMax'] = this.salaryRange.max;
    result['customSalary'] = this.customSalary;
    result['industry'] = this.industry;
    result['customIndustry'] = this.customIndustry;
    result['industries'] = this.industries;
    result['createdAt'] = this.createdAt.toISOString();
    result['updatedAt'] = this.updatedAt.toISOString();
    return result;
  }

  // 从JSON创建
  static fromJSON(json: Record<string, Object>): JobIntention {
    const intention = new JobIntention();
    if (json['id']) {
      intention.id = json['id'] as string;
    }
    if (json['jobType']) {
      intention.jobType = json['jobType'] as JobType;
    }
    if (json['workCities']) {
      intention.workCities = json['workCities'] as string[];
    }
    if (json['position']) {
      intention.position = json['position'] as string;
    }
    if (json['positionTags']) {
      intention.positionTags = json['positionTags'] as string[];
    }
    const salaryMin = json['salaryMin'] as number || 0;
    const salaryMax = json['salaryMax'] as number || 0;
    intention.salaryRange = new SalaryRange(salaryMin, salaryMax);
    if (json['customSalary']) {
      intention.customSalary = json['customSalary'] as string;
    }
    if (json['industry']) {
      intention.industry = json['industry'] as string;
    }
    if (json['customIndustry']) {
      intention.customIndustry = json['customIndustry'] as string;
    }
    if (json['industries']) {
      intention.industries = json['industries'] as string[];
    }
    if (json['createdAt']) {
      intention.createdAt = new Date(json['createdAt'] as string);
    }
    if (json['updatedAt']) {
      intention.updatedAt = new Date(json['updatedAt'] as string);
    }
    return intention;
  }
}

// 预设的城市列表
export const PRESET_CITIES: string[] = [
  '北京', '上海', '广州', '深圳', '杭州', '成都', '南京', '武汉', '西安', '苏州',
  '天津', '重庆', '长沙', '郑州', '东莞', '青岛', '宁波', '厦门', '福州', '合肥',
  '佛山', '无锡', '大连', '沈阳', '哈尔滨', '济南', '珠海', '中山', '惠州', '昆明'
];

// 预设的行业列表
export const PRESET_INDUSTRIES: string[] = [
  '不限', '互联网/IT', '金融', '教育培训', '医疗健康', '房地产', '制造业',
  '电商', '游戏', '广告传媒', '文化娱乐', '物流运输', '餐饮', '零售',
  '汽车', '能源', '农业', '政府/非营利', '法律', '咨询'
];

// 预设的职位标签
export const PRESET_POSITION_TAGS: string[] = [
  'Java', 'Python', 'JavaScript', 'TypeScript', 'Go', 'C++', 'C#', 'PHP', 'Swift', 'Kotlin',
  'React', 'Vue', 'Angular', 'Node.js', 'Spring', 'Django', 'Flask', 'MySQL', 'Redis', 'MongoDB',
  'Docker', 'Kubernetes', 'AWS', 'Linux', 'Git', '微服务', '分布式', '大数据', 'AI/ML', '区块链'
];

// 预设的薪资范围选项
export const PRESET_SALARY_RANGES: SalaryRange[] = [
  new SalaryRange(0, 0),
  new SalaryRange(3, 5),
  new SalaryRange(5, 10),
  new SalaryRange(10, 15),
  new SalaryRange(15, 20),
  new SalaryRange(20, 25),
  new SalaryRange(25, 30),
  new SalaryRange(30, 40),
  new SalaryRange(40, 50),
  new SalaryRange(50, 100)
];
