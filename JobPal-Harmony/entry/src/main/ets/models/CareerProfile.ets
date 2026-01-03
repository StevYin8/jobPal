// 职业档案数据模型

// 技能
export class Skill {
  name: string = '';
  level: number = 3; // 1-5
  category: string = ''; // language, framework, tool, soft

  constructor(name: string = '', level: number = 3, category: string = '') {
    this.name = name;
    this.level = level;
    this.category = category;
  }

  toJSON(): Record<string, Object> {
    return {
      name: this.name,
      level: this.level,
      category: this.category
    };
  }

  static fromJSON(json: Record<string, Object>): Skill {
    return new Skill(
      json['name'] as string || '',
      json['level'] as number || 3,
      json['category'] as string || ''
    );
  }
}

// 教育经历
export class Education {
  id: string = '';
  school: string = '';
  major: string = '';
  degree: string = ''; // high_school, associate, bachelor, master, phd
  startDate: string = ''; // YYYY-MM
  endDate: string = '';
  isCurrent: boolean = false;
  description: string = '';

  constructor() {
    this.id = this.generateId();
  }

  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2, 11);
  }

  getDegreeText(): string {
    switch (this.degree) {
      case 'high_school': return '高中';
      case 'associate': return '大专';
      case 'bachelor': return '本科';
      case 'master': return '硕士';
      case 'phd': return '博士';
      default: return '';
    }
  }

  getDateRangeText(): string {
    if (!this.startDate) return '';
    const start = this.startDate.replace('-', '.');
    if (this.isCurrent) return `${start} - 至今`;
    if (!this.endDate) return start;
    return `${start} - ${this.endDate.replace('-', '.')}`;
  }

  toJSON(): Record<string, Object> {
    return {
      id: this.id,
      school: this.school,
      major: this.major,
      degree: this.degree,
      start_date: this.startDate,
      end_date: this.endDate,
      is_current: this.isCurrent,
      description: this.description
    };
  }

  static fromJSON(json: Record<string, Object>): Education {
    const edu = new Education();
    edu.id = json['id'] as string || edu.id;
    edu.school = json['school'] as string || '';
    edu.major = json['major'] as string || '';
    edu.degree = json['degree'] as string || '';
    edu.startDate = json['start_date'] as string || '';
    edu.endDate = json['end_date'] as string || '';
    edu.isCurrent = json['is_current'] as boolean || false;
    edu.description = json['description'] as string || '';
    return edu;
  }
}

// 工作经历
export class Experience {
  id: string = '';
  company: string = '';
  position: string = '';
  startDate: string = '';
  endDate: string = '';
  isCurrent: boolean = false;
  description: string = '';
  achievements: string[] = [];

  constructor() {
    this.id = this.generateId();
  }

  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2, 11);
  }

  getDateRangeText(): string {
    if (!this.startDate) return '';
    const start = this.startDate.replace('-', '.');
    if (this.isCurrent) return `${start} - 至今`;
    if (!this.endDate) return start;
    return `${start} - ${this.endDate.replace('-', '.')}`;
  }

  toJSON(): Record<string, Object> {
    return {
      id: this.id,
      company: this.company,
      position: this.position,
      start_date: this.startDate,
      end_date: this.endDate,
      is_current: this.isCurrent,
      description: this.description,
      achievements: this.achievements
    };
  }

  static fromJSON(json: Record<string, Object>): Experience {
    const exp = new Experience();
    exp.id = json['id'] as string || exp.id;
    exp.company = json['company'] as string || '';
    exp.position = json['position'] as string || '';
    exp.startDate = json['start_date'] as string || '';
    exp.endDate = json['end_date'] as string || '';
    exp.isCurrent = json['is_current'] as boolean || false;
    exp.description = json['description'] as string || '';
    exp.achievements = json['achievements'] as string[] || [];
    return exp;
  }
}

// 项目经历
export class Project {
  id: string = '';
  name: string = '';
  role: string = '';
  startDate: string = '';
  endDate: string = '';
  description: string = '';
  highlights: string[] = [];
  techStack: string[] = [];
  link: string = '';

  constructor() {
    this.id = this.generateId();
  }

  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2, 11);
  }

  getDateRangeText(): string {
    if (!this.startDate) return '';
    const start = this.startDate.replace('-', '.');
    if (!this.endDate) return start;
    return `${start} - ${this.endDate.replace('-', '.')}`;
  }

  toJSON(): Record<string, Object> {
    return {
      id: this.id,
      name: this.name,
      role: this.role,
      start_date: this.startDate,
      end_date: this.endDate,
      description: this.description,
      highlights: this.highlights,
      tech_stack: this.techStack,
      link: this.link
    };
  }

  static fromJSON(json: Record<string, Object>): Project {
    const proj = new Project();
    proj.id = json['id'] as string || proj.id;
    proj.name = json['name'] as string || '';
    proj.role = json['role'] as string || '';
    proj.startDate = json['start_date'] as string || '';
    proj.endDate = json['end_date'] as string || '';
    proj.description = json['description'] as string || '';
    proj.highlights = json['highlights'] as string[] || [];
    proj.techStack = json['tech_stack'] as string[] || [];
    proj.link = json['link'] as string || '';
    return proj;
  }
}

// 求职意向
export class JobPreference {
  jobType: string = 'full_time';
  workCities: string[] = [];
  position: string = '';
  salaryMin: number = 0;
  salaryMax: number = 0;
  customSalary: string = '';
  industries: string[] = [];
  remotePreference: string = ''; // onsite, remote, hybrid
  availableDate: string = '';

  getSalaryText(): string {
    if (this.customSalary) return this.customSalary;
    if (this.salaryMin === 0 && this.salaryMax === 0) return '面议';
    return `${this.salaryMin}-${this.salaryMax}K`;
  }

  getJobTypeText(): string {
    switch (this.jobType) {
      case 'full_time': return '全职';
      case 'part_time': return '兼职';
      case 'internship': return '实习';
      case 'freelance': return '自由职业';
      default: return '全职';
    }
  }

  toJSON(): Record<string, Object> {
    return {
      job_type: this.jobType,
      work_cities: this.workCities,
      position: this.position,
      salary_min: this.salaryMin,
      salary_max: this.salaryMax,
      custom_salary: this.customSalary,
      industries: this.industries,
      remote_preference: this.remotePreference,
      available_date: this.availableDate
    };
  }

  static fromJSON(json: Record<string, Object>): JobPreference {
    const pref = new JobPreference();
    pref.jobType = json['job_type'] as string || 'full_time';
    pref.workCities = json['work_cities'] as string[] || [];
    pref.position = json['position'] as string || '';
    pref.salaryMin = json['salary_min'] as number || 0;
    pref.salaryMax = json['salary_max'] as number || 0;
    pref.customSalary = json['custom_salary'] as string || '';
    pref.industries = json['industries'] as string[] || [];
    pref.remotePreference = json['remote_preference'] as string || '';
    pref.availableDate = json['available_date'] as string || '';
    return pref;
  }
}

// 完整职业档案
export class CareerProfile {
  // 基本信息
  headline: string = ''; // 职业头衔
  bio: string = ''; // 个人简介
  location: string = ''; // 所在城市
  yearsOfExperience: number = 0;

  // 技能
  skills: Skill[] = [];

  // 教育经历
  educations: Education[] = [];

  // 工作经历
  experiences: Experience[] = [];

  // 项目经历
  projects: Project[] = [];

  // 求职意向
  jobPreference: JobPreference = new JobPreference();

  // 其他
  languages: string[] = [];
  certifications: string[] = [];
  socialLinks: Map<string, string> = new Map();

  // 元数据
  updatedAt: Date = new Date();
  completeness: number = 0;

  // 计算完整度
  calculateCompleteness(): number {
    let score = 0;

    // 基本信息 20分
    if (this.headline) score += 5;
    if (this.bio) score += 5;
    if (this.location) score += 5;
    if (this.yearsOfExperience > 0) score += 5;

    // 技能 20分
    if (this.skills.length > 0) {
      score += Math.min(20, this.skills.length * 4);
    }

    // 教育经历 15分
    if (this.educations.length > 0) score += 15;

    // 工作经历 25分
    if (this.experiences.length > 0) {
      score += Math.min(25, this.experiences.length * 12);
    }

    // 项目经历 10分
    if (this.projects.length > 0) {
      score += Math.min(10, this.projects.length * 5);
    }

    // 求职意向 10分
    if (this.jobPreference.position) score += 3;
    if (this.jobPreference.workCities.length > 0) score += 3;
    if (this.jobPreference.salaryMin > 0 || this.jobPreference.salaryMax > 0) score += 2;
    if (this.jobPreference.jobType) score += 2;

    this.completeness = Math.min(score, 100);
    return this.completeness;
  }

  toJSON(): Record<string, Object> {
    const socialLinksObj: Record<string, string> = {};
    this.socialLinks.forEach((value, key) => {
      socialLinksObj[key] = value;
    });

    return {
      headline: this.headline,
      bio: this.bio,
      location: this.location,
      years_of_experience: this.yearsOfExperience,
      skills: this.skills.map(s => s.toJSON()),
      educations: this.educations.map(e => e.toJSON()),
      experiences: this.experiences.map(e => e.toJSON()),
      projects: this.projects.map(p => p.toJSON()),
      job_preference: this.jobPreference.toJSON(),
      languages: this.languages,
      certifications: this.certifications,
      social_links: socialLinksObj,
      updated_at: this.updatedAt.toISOString(),
      completeness: this.completeness
    };
  }

  static fromJSON(json: Record<string, Object>): CareerProfile {
    const profile = new CareerProfile();

    profile.headline = json['headline'] as string || '';
    profile.bio = json['bio'] as string || '';
    profile.location = json['location'] as string || '';
    profile.yearsOfExperience = json['years_of_experience'] as number || 0;

    // 技能
    if (json['skills'] && Array.isArray(json['skills'])) {
      profile.skills = (json['skills'] as Record<string, Object>[]).map(s => Skill.fromJSON(s));
    }

    // 教育经历
    if (json['educations'] && Array.isArray(json['educations'])) {
      profile.educations = (json['educations'] as Record<string, Object>[]).map(e => Education.fromJSON(e));
    }

    // 工作经历
    if (json['experiences'] && Array.isArray(json['experiences'])) {
      profile.experiences = (json['experiences'] as Record<string, Object>[]).map(e => Experience.fromJSON(e));
    }

    // 项目经历
    if (json['projects'] && Array.isArray(json['projects'])) {
      profile.projects = (json['projects'] as Record<string, Object>[]).map(p => Project.fromJSON(p));
    }

    // 求职意向
    if (json['job_preference']) {
      profile.jobPreference = JobPreference.fromJSON(json['job_preference'] as Record<string, Object>);
    }

    profile.languages = json['languages'] as string[] || [];
    profile.certifications = json['certifications'] as string[] || [];

    // 社交链接
    if (json['social_links']) {
      const links = json['social_links'] as Record<string, string>;
      Object.keys(links).forEach(key => {
        profile.socialLinks.set(key, links[key]);
      });
    }

    if (json['updated_at']) {
      profile.updatedAt = new Date(json['updated_at'] as string);
    }
    profile.completeness = json['completeness'] as number || 0;

    return profile;
  }
}

// 预设技能分类
export const SKILL_CATEGORIES: Record<string, string> = {
  'language': '编程语言',
  'framework': '框架',
  'tool': '工具',
  'soft': '软技能'
};

// 预设技能列表
export const PRESET_SKILLS: string[] = [
  'Java', 'Python', 'JavaScript', 'TypeScript', 'Go', 'C++', 'C#', 'PHP', 'Swift', 'Kotlin',
  'React', 'Vue', 'Angular', 'Node.js', 'Spring', 'Django', 'Flask',
  'MySQL', 'PostgreSQL', 'MongoDB', 'Redis', 'Elasticsearch',
  'Docker', 'Kubernetes', 'AWS', 'Azure', 'GCP',
  'Git', 'Linux', 'CI/CD', '微服务', '分布式系统',
  '项目管理', '团队协作', '沟通能力', '问题解决'
];

// 学历选项
export const DEGREE_OPTIONS: { value: string; label: string }[] = [
  { value: 'high_school', label: '高中' },
  { value: 'associate', label: '大专' },
  { value: 'bachelor', label: '本科' },
  { value: 'master', label: '硕士' },
  { value: 'phd', label: '博士' }
];
