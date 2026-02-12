// 职位列表数据模型 - 对应iOS的JobListing模型

// 职位列表项（列表展示用）
export class JobListingItem {
  id: number = 0;
  title: string = '';
  company: string = '';
  city: string[] = [];
  salaryMin: number = 0;
  salaryMax: number = 0;
  salaryRaw: string = '';
  isRemote: boolean = false;
  tags: string[] = [];
  skills: string[] = [];
  source: string = '';
  url: string = '';
  pubDate: string = '';
  createdAt: string = '';
  experienceRequired: string = '';
  educationRequired: string = '';
  companySize: string = '';
  matchScore: number = 0;
  cityPriority: number = 0;
  matchReasons: string[] = [];

  // 格式化城市显示
  get formattedCity(): string {
    if (this.city.length === 0) return '';
    return this.city.join(' / ');
  }

  // 格式化薪资显示
  get formattedSalary(): string {
    if (this.salaryRaw && this.salaryRaw.length > 0) {
      return this.salaryRaw;
    }
    if (this.salaryMin > 0 && this.salaryMax > 0) {
      if (this.salaryMin === this.salaryMax) {
        return `${Math.floor(this.salaryMin / 1000)}K`;
      }
      return `${Math.floor(this.salaryMin / 1000)}K-${Math.floor(this.salaryMax / 1000)}K`;
    } else if (this.salaryMin > 0) {
      return `${Math.floor(this.salaryMin / 1000)}K+`;
    } else if (this.salaryMax > 0) {
      return `≤${Math.floor(this.salaryMax / 1000)}K`;
    }
    return '面议';
  }

  // 来源显示名称
  get sourceDisplayName(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return 'V2EX';
      case 'eleduck': return '电鸭';
      case 'guopin': return '国聘';
      case 'boss': return 'Boss直聘';
      case 'lagou': return '拉勾';
      case 'zhipin': return '智联';
      case 'liepin': return '猎聘';
      default: return this.source;
    }
  }

  // 来源标签颜色（各品牌官方色）
  get sourceColor(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return '#778087';
      case 'eleduck': return '#E8B730';
      case 'guopin': return '#CC3333';
      case 'boss': return '#00BFA5';
      case 'lagou': return '#19BD6C';
      case 'zhipin': return '#2D8CF0';
      case 'liepin': return '#F26522';
      default: return '#6B7F8E';
    }
  }

  // 匹配等级
  get matchLevel(): string {
    if (this.matchScore >= 80) return 'excellent';
    if (this.matchScore >= 60) return 'good';
    if (this.matchScore >= 40) return 'fair';
    return 'low';
  }

  // 匹配等级显示名
  get matchLevelName(): string {
    switch (this.matchLevel) {
      case 'excellent': return '极佳匹配';
      case 'good': return '优质匹配';
      case 'fair': return '一般匹配';
      default: return '';
    }
  }

  // 匹配等级颜色
  get matchLevelColor(): string {
    switch (this.matchLevel) {
      case 'excellent': return '#34C759';
      case 'good': return '#007AFF';
      case 'fair': return '#FF9500';
      default: return '#8E8E93';
    }
  }

  // 是否是目标城市或远程
  get isTargetCityOrRemote(): boolean {
    return this.cityPriority <= 1;
  }

  // 格式化发布时间
  get formattedPubDate(): string {
    const dateStr = this.pubDate || this.createdAt;
    if (!dateStr) return '';
    const date = new Date(dateStr);
    const now = new Date();
    const diffMs = now.getTime() - date.getTime();
    const diffMinutes = Math.floor(diffMs / 60000);
    const diffHours = Math.floor(diffMs / 3600000);
    const diffDays = Math.floor(diffMs / 86400000);

    if (diffDays > 0) {
      if (diffDays === 1) return '昨天';
      if (diffDays < 7) return `${diffDays}天前`;
      if (diffDays < 30) return `${Math.floor(diffDays / 7)}周前`;
      return `${Math.floor(diffDays / 30)}月前`;
    } else if (diffHours > 0) {
      return `${diffHours}小时前`;
    } else if (diffMinutes > 0) {
      return `${diffMinutes}分钟前`;
    }
    return '刚刚';
  }

  static fromJSON(json: Record<string, Object>): JobListingItem {
    const item = new JobListingItem();
    item.id = (json['id'] as number) || 0;
    item.title = (json['title'] as string) || '';
    item.company = (json['company'] as string) || '';
    item.city = (json['city'] as string[]) || [];
    item.salaryMin = (json['salary_min'] as number) || 0;
    item.salaryMax = (json['salary_max'] as number) || 0;
    item.salaryRaw = (json['salary_raw'] as string) || '';
    item.isRemote = (json['is_remote'] as boolean) || false;
    item.tags = (json['tags'] as string[]) || [];
    item.skills = (json['skills'] as string[]) || [];
    item.source = (json['source'] as string) || '';
    item.url = (json['url'] as string) || '';
    item.pubDate = (json['pub_date'] as string) || '';
    item.createdAt = (json['created_at'] as string) || '';
    item.experienceRequired = (json['experience_required'] as string) || '';
    item.educationRequired = (json['education_required'] as string) || '';
    item.companySize = (json['company_size'] as string) || '';
    item.matchScore = (json['match_score'] as number) || 0;
    item.cityPriority = (json['city_priority'] as number) || 0;
    item.matchReasons = (json['match_reasons'] as string[]) || [];
    return item;
  }
}

// 职位详情（完整信息）
export class JobListingDetail {
  id: number = 0;
  title: string = '';
  company: string = '';
  city: string[] = [];
  salaryMin: number = 0;
  salaryMax: number = 0;
  salaryRaw: string = '';
  description: string = '';
  requirements: string = '';
  benefits: string = '';
  companyIntro: string = '';
  jobRequirements: string = '';
  jobResponsibilities: string = '';
  companySize: string = '';
  companyIndustry: string = '';
  experienceRequired: string = '';
  educationRequired: string = '';
  jobType: string = '';
  isRemote: boolean = false;
  tags: string[] = [];
  skills: string[] = [];
  source: string = '';
  url: string = '';
  publisherName: string = '';
  pubDate: string = '';
  isActive: boolean = true;
  viewCount: number = 0;
  applyCount: number = 0;
  createdAt: string = '';
  contactEmail: string = '';
  contactPhone: string = '';
  contactWechat: string = '';
  applicationUrl: string = '';
  companyAddress: string = '';

  get formattedSalary(): string {
    if (this.salaryRaw && this.salaryRaw.length > 0) return this.salaryRaw;
    if (this.salaryMin > 0 && this.salaryMax > 0) {
      if (this.salaryMin === this.salaryMax) return `${Math.floor(this.salaryMin / 1000)}K`;
      return `${Math.floor(this.salaryMin / 1000)}K-${Math.floor(this.salaryMax / 1000)}K`;
    } else if (this.salaryMin > 0) {
      return `${Math.floor(this.salaryMin / 1000)}K+`;
    } else if (this.salaryMax > 0) {
      return `≤${Math.floor(this.salaryMax / 1000)}K`;
    }
    return '面议';
  }

  get fullLocation(): string {
    if (this.city.length === 0) return '';
    return this.city.join(' / ');
  }

  get sourceDisplayName(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return 'V2EX';
      case 'eleduck': return '电鸭';
      case 'guopin': return '国聘';
      case 'boss': return 'Boss直聘';
      case 'lagou': return '拉勾';
      case 'zhipin': return '智联';
      case 'liepin': return '猎聘';
      default: return this.source;
    }
  }

  get sourceColor(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return '#778087';
      case 'eleduck': return '#E8B730';
      case 'guopin': return '#CC3333';
      case 'boss': return '#00BFA5';
      case 'lagou': return '#19BD6C';
      case 'zhipin': return '#2D8CF0';
      case 'liepin': return '#F26522';
      default: return '#6B7F8E';
    }
  }

  get isV2EX(): boolean {
    return this.source.toLowerCase() === 'v2ex';
  }

  get hasContactInfo(): boolean {
    return (this.contactEmail.length > 0) || (this.contactPhone.length > 0) ||
      (this.contactWechat.length > 0) || (this.applicationUrl.length > 0) ||
      (this.companyAddress.length > 0);
  }

  get jobTypeDisplayName(): string {
    switch (this.jobType.toLowerCase()) {
      case 'full-time':
      case 'fulltime': return '全职';
      case 'part-time':
      case 'parttime': return '兼职';
      case 'contract': return '合同工';
      case 'intern':
      case 'internship': return '实习';
      default: return this.jobType;
    }
  }

  static fromJSON(json: Record<string, Object>): JobListingDetail {
    const d = new JobListingDetail();
    d.id = (json['id'] as number) || 0;
    d.title = (json['title'] as string) || '';
    d.company = (json['company'] as string) || '';
    d.city = (json['city'] as string[]) || [];
    d.salaryMin = (json['salary_min'] as number) || 0;
    d.salaryMax = (json['salary_max'] as number) || 0;
    d.salaryRaw = (json['salary_raw'] as string) || '';
    d.description = (json['description'] as string) || '';
    d.requirements = (json['requirements'] as string) || '';
    d.benefits = (json['benefits'] as string) || '';
    d.companyIntro = (json['company_intro'] as string) || '';
    d.jobRequirements = (json['job_requirements'] as string) || '';
    d.jobResponsibilities = (json['job_responsibilities'] as string) || '';
    d.companySize = (json['company_size'] as string) || '';
    d.companyIndustry = (json['company_industry'] as string) || '';
    d.experienceRequired = (json['experience_required'] as string) || '';
    d.educationRequired = (json['education_required'] as string) || '';
    d.jobType = (json['job_type'] as string) || '';
    d.isRemote = (json['is_remote'] as boolean) || false;
    d.tags = (json['tags'] as string[]) || [];
    d.skills = (json['skills'] as string[]) || [];
    d.source = (json['source'] as string) || '';
    d.url = (json['url'] as string) || '';
    d.publisherName = (json['publisher_name'] as string) || '';
    d.pubDate = (json['pub_date'] as string) || '';
    d.isActive = (json['is_active'] as boolean) !== false;
    d.viewCount = (json['view_count'] as number) || 0;
    d.applyCount = (json['apply_count'] as number) || 0;
    d.createdAt = (json['created_at'] as string) || '';
    d.contactEmail = (json['contact_email'] as string) || '';
    d.contactPhone = (json['contact_phone'] as string) || '';
    d.contactWechat = (json['contact_wechat'] as string) || '';
    d.applicationUrl = (json['application_url'] as string) || '';
    d.companyAddress = (json['company_address'] as string) || '';
    return d;
  }
}

// 职位列表响应
export interface JobListResponse {
  total: number;
  page: number;
  page_size: number;
  items: Object[];
  has_more_in_city?: boolean;
  other_city_count?: number;
}

// 收藏职位项
export class SavedJobItem {
  id: number = 0;
  jobId: number = 0;
  title: string = '';
  company: string = '';
  city: string[] = [];
  salaryMin: number = 0;
  salaryMax: number = 0;
  salaryRaw: string = '';
  isRemote: boolean = false;
  source: string = '';
  url: string = '';
  pubDate: string = '';
  savedAt: string = '';

  get formattedCity(): string {
    if (this.city.length === 0) return '';
    return this.city.join(' / ');
  }

  get formattedSalary(): string {
    if (this.salaryRaw && this.salaryRaw.length > 0) return this.salaryRaw;
    if (this.salaryMin > 0 && this.salaryMax > 0) {
      if (this.salaryMin === this.salaryMax) return `${Math.floor(this.salaryMin / 1000)}K`;
      return `${Math.floor(this.salaryMin / 1000)}K-${Math.floor(this.salaryMax / 1000)}K`;
    } else if (this.salaryMin > 0) {
      return `${Math.floor(this.salaryMin / 1000)}K+`;
    } else if (this.salaryMax > 0) {
      return `≤${Math.floor(this.salaryMax / 1000)}K`;
    }
    return '面议';
  }

  get sourceDisplayName(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return 'V2EX';
      case 'eleduck': return '电鸭';
      case 'guopin': return '国聘';
      case 'boss': return 'Boss直聘';
      case 'lagou': return '拉勾';
      case 'zhipin': return '智联';
      case 'liepin': return '猎聘';
      default: return this.source;
    }
  }

  get sourceColor(): string {
    switch (this.source.toLowerCase()) {
      case 'v2ex': return '#778087';
      case 'eleduck': return '#E8B730';
      case 'guopin': return '#CC3333';
      case 'boss': return '#00BFA5';
      case 'lagou': return '#19BD6C';
      case 'zhipin': return '#2D8CF0';
      case 'liepin': return '#F26522';
      default: return '#6B7F8E';
    }
  }

  static fromJSON(json: Record<string, Object>): SavedJobItem {
    const item = new SavedJobItem();
    item.id = (json['id'] as number) || 0;
    item.jobId = (json['job_id'] as number) || 0;
    item.title = (json['title'] as string) || '';
    item.company = (json['company'] as string) || '';
    item.city = (json['city'] as string[]) || [];
    item.salaryMin = (json['salary_min'] as number) || 0;
    item.salaryMax = (json['salary_max'] as number) || 0;
    item.salaryRaw = (json['salary_raw'] as string) || '';
    item.isRemote = (json['is_remote'] as boolean) || false;
    item.source = (json['source'] as string) || '';
    item.url = (json['url'] as string) || '';
    item.pubDate = (json['pub_date'] as string) || '';
    item.savedAt = (json['saved_at'] as string) || '';
    return item;
  }
}

// 筛选参数
export class JobSearchFilter {
  keyword: string = '';
  city: string = '';
  source: string = '';
  salaryMin: number = 0;
  salaryMax: number = 0;
  isRemote: number = -1; // -1=不限, 0=坐班, 1=远程
  days: number = 30;

  get isEmpty(): boolean {
    return this.keyword.length === 0 && this.city.length === 0 &&
      this.source.length === 0 && this.salaryMin === 0 &&
      this.salaryMax === 0 && this.isRemote === -1;
  }

  get activeFilterCount(): number {
    let count = 0;
    if (this.city.length > 0) count++;
    if (this.source.length > 0) count++;
    if (this.salaryMin > 0 || this.salaryMax > 0) count++;
    if (this.isRemote >= 0) count++;
    return count;
  }

  reset(): void {
    this.keyword = '';
    this.city = '';
    this.source = '';
    this.salaryMin = 0;
    this.salaryMax = 0;
    this.isRemote = -1;
    this.days = 30;
  }
}
