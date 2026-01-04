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
    const result: Record<string, Object> = {};
    result['name'] = this.name;
    result['level'] = this.level;
    result['category'] = this.category;
    return result;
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
    const result: Record<string, Object> = {};
    result['id'] = this.id;
    result['school'] = this.school;
    result['major'] = this.major;
    result['degree'] = this.degree;
    result['start_date'] = this.startDate;
    result['end_date'] = this.endDate;
    result['is_current'] = this.isCurrent;
    result['description'] = this.description;
    return result;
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
    const result: Record<string, Object> = {};
    result['id'] = this.id;
    result['company'] = this.company;
    result['position'] = this.position;
    result['start_date'] = this.startDate;
    result['end_date'] = this.endDate;
    result['is_current'] = this.isCurrent;
    result['description'] = this.description;
    result['achievements'] = this.achievements;
    return result;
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
    const result: Record<string, Object> = {};
    result['id'] = this.id;
    result['name'] = this.name;
    result['role'] = this.role;
    result['start_date'] = this.startDate;
    result['end_date'] = this.endDate;
    result['description'] = this.description;
    result['highlights'] = this.highlights;
    result['tech_stack'] = this.techStack;
    result['link'] = this.link;
    return result;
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

// 注意：求职意向已独立为 JobIntention 模块，不再包含在 CareerProfile 中
// 请使用 JobIntention.ets 中的模型


// 完整职业档案
// 注意：求职意向(JobPreference)已独立为单独模块，不再包含在职业档案中
export class CareerProfile {
  headline: string = '';
  bio: string = '';
  location: string = '';
  yearsOfExperience: number = 0;
  skills: Skill[] = [];
  educations: Education[] = [];
  experiences: Experience[] = [];
  projects: Project[] = [];
  languages: string[] = [];
  certifications: string[] = [];
  socialLinks: Map<string, string> = new Map();
  updatedAt: Date = new Date();
  completeness: number = 0;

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
    // 教育经历 20分
    if (this.educations.length > 0) score += 20;
    // 工作经历 30分
    if (this.experiences.length > 0) {
      score += Math.min(30, this.experiences.length * 15);
    }
    // 项目经历 10分
    if (this.projects.length > 0) {
      score += Math.min(10, this.projects.length * 5);
    }
    this.completeness = Math.min(score, 100);
    return this.completeness;
  }

  toJSON(): Record<string, Object> {
    const socialLinksObj: Record<string, string> = {};
    this.socialLinks.forEach((value, key) => {
      socialLinksObj[key] = value;
    });

    const result: Record<string, Object> = {};
    result['headline'] = this.headline;
    result['bio'] = this.bio;
    result['location'] = this.location;
    result['years_of_experience'] = this.yearsOfExperience;
    result['skills'] = this.skills.map(s => s.toJSON());
    result['educations'] = this.educations.map(e => e.toJSON());
    result['experiences'] = this.experiences.map(e => e.toJSON());
    result['projects'] = this.projects.map(p => p.toJSON());
    result['languages'] = this.languages;
    result['certifications'] = this.certifications;
    result['social_links'] = socialLinksObj;
    result['updated_at'] = this.updatedAt.toISOString();
    result['completeness'] = this.completeness;
    return result;
  }


  static fromJSON(json: Record<string, Object>): CareerProfile {
    const profile = new CareerProfile();
    profile.headline = json['headline'] as string || '';
    profile.bio = json['bio'] as string || '';
    profile.location = json['location'] as string || '';
    profile.yearsOfExperience = json['years_of_experience'] as number || 0;

    if (json['skills'] && Array.isArray(json['skills'])) {
      profile.skills = (json['skills'] as Record<string, Object>[]).map(s => Skill.fromJSON(s));
    }
    if (json['educations'] && Array.isArray(json['educations'])) {
      profile.educations = (json['educations'] as Record<string, Object>[]).map(e => Education.fromJSON(e));
    }
    if (json['experiences'] && Array.isArray(json['experiences'])) {
      profile.experiences = (json['experiences'] as Record<string, Object>[]).map(e => Experience.fromJSON(e));
    }
    if (json['projects'] && Array.isArray(json['projects'])) {
      profile.projects = (json['projects'] as Record<string, Object>[]).map(p => Project.fromJSON(p));
    }

    profile.languages = json['languages'] as string[] || [];
    profile.certifications = json['certifications'] as string[] || [];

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

// 预设技能列表
export const PRESET_SKILLS: string[] = [
  'Java', 'Python', 'JavaScript', 'TypeScript', 'Go', 'C++', 'C#', 'PHP', 'Swift', 'Kotlin',
  'React', 'Vue', 'Angular', 'Node.js', 'Spring', 'Django', 'Flask',
  'MySQL', 'PostgreSQL', 'MongoDB', 'Redis', 'Elasticsearch',
  'Docker', 'Kubernetes', 'AWS', 'Azure', 'GCP',
  'Git', 'Linux', 'CI/CD', '微服务', '分布式系统',
  '项目管理', '团队协作', '沟通能力', '问题解决'
];

// 学历选项类
export class DegreeOption {
  value: string = '';
  label: string = '';

  constructor(value: string, label: string) {
    this.value = value;
    this.label = label;
  }
}

// 学历选项列表
export const DEGREE_OPTIONS: DegreeOption[] = [
  new DegreeOption('high_school', '高中'),
  new DegreeOption('associate', '大专'),
  new DegreeOption('bachelor', '本科'),
  new DegreeOption('master', '硕士'),
  new DegreeOption('phd', '博士')
];
