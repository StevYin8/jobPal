// 职位状态枚举
export enum JobStatus {
  WISHLIST = 'wishlist',
  APPLIED = 'applied',
  INTERVIEWING = 'interviewing',
  OFFER = 'offer',
  REJECTED = 'rejected'
}

// 职位描述类型枚举
export enum DescriptionType {
  TEXT = 'text',
  IMAGES = 'images'
}

// 职位状态工具类
export class JobStatusUtil {
  static getDisplayName(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST:
        return '意向';
      case JobStatus.APPLIED:
        return '已投递';
      case JobStatus.INTERVIEWING:
        return '面试中';
      case JobStatus.OFFER:
        return '已录用';
      case JobStatus.REJECTED:
        return '已拒绝';
      default:
        return '';
    }
  }

  static getShortName(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST:
        return '意向';
      case JobStatus.APPLIED:
        return '投递';
      case JobStatus.INTERVIEWING:
        return '面试';
      case JobStatus.OFFER:
        return '录用';
      case JobStatus.REJECTED:
        return '拒绝';
      default:
        return '';
    }
  }

  static getColor(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST:
        return '#2196F3'; // 蓝色 - 与iOS对齐
      case JobStatus.APPLIED:
        return '#FF9800'; // 橙色 - 与iOS对齐
      case JobStatus.INTERVIEWING:
        return '#9C27B0'; // 紫色 - 与iOS对齐
      case JobStatus.OFFER:
        return '#4CAF50'; // 绿色 - 与iOS对齐
      case JobStatus.REJECTED:
        return '#F44336'; // 红色 - 与iOS对齐
      default:
        return '#999999';
    }
  }

  static getAllStatuses(): JobStatus[] {
    return [
      JobStatus.WISHLIST,
      JobStatus.APPLIED,
      JobStatus.INTERVIEWING,
      JobStatus.OFFER,
      JobStatus.REJECTED
    ];
  }
}

// 职位模型
@Observed
export class Job {
  id: string;
  companyName: string;
  position: string;
  status: JobStatus;
  interviews: Interview[];
  applicationDate?: Date;
  salary: string;
  location?: string;
  description?: string;
  notes?: string;
  contactPerson?: string;
  contactEmail?: string;
  contactPhone?: string;
  isFavorite: boolean;
  isPinned: boolean;
  selectedResumeId?: string;
  isArchived: boolean;
  jobUrl?: string;
  descriptionType: DescriptionType;
  descriptionImagePaths?: string[];
  statusUpdatedAt?: Date;
  createdAt: Date;

  constructor(
    companyName: string,
    position: string,
    salary: string = '',
    id?: string,
    status: JobStatus = JobStatus.WISHLIST,
    interviews: Interview[] = [],
    applicationDate?: Date,
    location?: string,
    description?: string,
    notes?: string,
    contactPerson?: string,
    contactEmail?: string,
    contactPhone?: string,
    isFavorite: boolean = false,
    isPinned: boolean = false,
    selectedResumeId?: string,
    isArchived: boolean = false,
    jobUrl?: string,
    descriptionType: DescriptionType = DescriptionType.TEXT,
    descriptionImagePaths?: string[],
    statusUpdatedAt?: Date,
    createdAt?: Date
  ) {
    this.id = id ?? this.generateUUID();
    this.companyName = companyName;
    this.position = position;
    this.status = status;
    this.interviews = interviews;
    this.applicationDate = applicationDate;
    this.salary = salary;
    this.location = location;
    this.description = description;
    this.notes = notes;
    this.contactPerson = contactPerson;
    this.contactEmail = contactEmail;
    this.contactPhone = contactPhone;
    this.isFavorite = isFavorite;
    this.isPinned = isPinned;
    this.selectedResumeId = selectedResumeId;
    this.isArchived = isArchived;
    this.jobUrl = jobUrl;
    this.descriptionType = descriptionType;
    this.descriptionImagePaths = descriptionImagePaths;
    this.statusUpdatedAt = statusUpdatedAt;
    this.createdAt = createdAt ?? new Date();
  }

  private generateUUID(): string {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = Math.random() * 16 | 0;
      const v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  }

  // 获取状态显示名称
  getStatusDisplayName(): string {
    return JobStatusUtil.getDisplayName(this.status);
  }

  // 获取状态颜色
  getStatusColor(): string {
    return JobStatusUtil.getColor(this.status);
  }

  // 转换为JSON对象用于存储
  toJSON(): JobJSON {
    return {
      id: this.id,
      companyName: this.companyName,
      position: this.position,
      status: this.status,
      interviews: this.interviews.map(i => i.toJSON()),
      applicationDate: this.applicationDate?.getTime(),
      salary: this.salary,
      location: this.location,
      description: this.description,
      notes: this.notes,
      contactPerson: this.contactPerson,
      contactEmail: this.contactEmail,
      contactPhone: this.contactPhone,
      isFavorite: this.isFavorite,
      isPinned: this.isPinned,
      selectedResumeId: this.selectedResumeId,
      isArchived: this.isArchived,
      jobUrl: this.jobUrl,
      descriptionType: this.descriptionType,
      descriptionImagePaths: this.descriptionImagePaths,
      statusUpdatedAt: this.statusUpdatedAt?.getTime(),
      createdAt: this.createdAt.getTime()
    };
  }

  // 从JSON对象创建
  static fromJSON(json: Record<string, Object>): Job {
    const interviews: Interview[] = [];
    if (json.interviews && Array.isArray(json.interviews)) {
      for (const i of json.interviews as Record<string, Object>[]) {
        interviews.push(Interview.fromJSON(i));
      }
    }

    return new Job(
      json.companyName as string,
      json.position as string,
      json.salary as string ?? '',
      json.id as string,
      json.status as JobStatus ?? JobStatus.WISHLIST,
      interviews,
      json.applicationDate ? new Date(json.applicationDate as number) : undefined,
      json.location as string,
      json.description as string,
      json.notes as string,
      json.contactPerson as string,
      json.contactEmail as string,
      json.contactPhone as string,
      json.isFavorite as boolean ?? false,
      json.isPinned as boolean ?? false,
      json.selectedResumeId as string,
      json.isArchived as boolean ?? false,
      json.jobUrl as string,
      json.descriptionType as DescriptionType ?? DescriptionType.TEXT,
      json.descriptionImagePaths as string[],
      json.statusUpdatedAt ? new Date(json.statusUpdatedAt as number) : undefined,
      json.createdAt ? new Date(json.createdAt as number) : new Date()
    );
  }
}

// 面试类型枚举
export enum InterviewType {
  PHONE = 'phone',
  VIDEO = 'video',
  ONSITE = 'onsite',
  ABILITY = 'ability',
  CULTURE = 'culture',
  TECHNICAL = 'technical',
  HR = 'hr',
  GROUP = 'group'
}

// 面试状态枚举
export enum InterviewStatus {
  SCHEDULED = 'scheduled',
  COMPLETED = 'completed',
  CANCELED = 'canceled',
  RESCHEDULED = 'rescheduled'
}

// 面试结果枚举
export enum InterviewResult {
  NONE = 'none',
  PENDING = 'pending',
  SUCCESS = 'success',
  FAILURE = 'failure'
}

// 面试类型工具类
export class InterviewTypeUtil {
  static getDisplayName(type: InterviewType): string {
    switch (type) {
      case InterviewType.PHONE:
        return '电话面试';
      case InterviewType.VIDEO:
        return '视频面试';
      case InterviewType.ONSITE:
        return '现场面试';
      case InterviewType.ABILITY:
        return '能力面试';
      case InterviewType.CULTURE:
        return '文化面试';
      default:
        return '';
    }
  }

  static getAllTypes(): InterviewType[] {
    return [
      InterviewType.PHONE,
      InterviewType.VIDEO,
      InterviewType.ONSITE,
      InterviewType.ABILITY,
      InterviewType.CULTURE
    ];
  }
}

// 面试状态工具类
export class InterviewStatusUtil {
  static getDisplayName(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED:
        return '已安排';
      case InterviewStatus.COMPLETED:
        return '已完成';
      case InterviewStatus.CANCELED:
        return '已取消';
      case InterviewStatus.RESCHEDULED:
        return '已改期';
      default:
        return '';
    }
  }
}

// 面试结果工具类
export class InterviewResultUtil {
  static getDisplayName(result: InterviewResult): string {
    switch (result) {
      case InterviewResult.NONE:
        return '待定';
      case InterviewResult.PENDING:
        return '等待中';
      case InterviewResult.SUCCESS:
        return '通过';
      case InterviewResult.FAILURE:
        return '未通过';
      default:
        return '';
    }
  }
}

// 面试模型
@Observed
export class Interview {
  id: string;
  jobId: string;
  type: InterviewType;
  jobTitle: string;
  companyName: string;
  customTypeName: string;
  date: Date;
  startTime: string;
  endTime: string;
  location: string;
  notes: string;
  status: InterviewStatus;
  result: InterviewResult;
  feedback?: string;
  isAddedToCalendar: boolean;

  constructor(
    jobId: string,
    companyName: string,
    jobTitle: string,
    date: Date,
    startTime: string,
    endTime: string,
    location: string,
    type: InterviewType,
    customTypeName: string = '',
    notes: string = '',
    id?: string,
    status: InterviewStatus = InterviewStatus.SCHEDULED,
    result: InterviewResult = InterviewResult.NONE,
    feedback?: string,
    isAddedToCalendar: boolean = false
  ) {
    this.id = id ?? this.generateUUID();
    this.jobId = jobId;
    this.type = type;
    this.jobTitle = jobTitle;
    this.companyName = companyName;
    this.customTypeName = customTypeName;
    this.date = date;
    this.startTime = startTime;
    this.endTime = endTime;
    this.location = location;
    this.notes = notes;
    this.status = status;
    this.result = result;
    this.feedback = feedback;
    this.isAddedToCalendar = isAddedToCalendar;
  }

  private generateUUID(): string {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = Math.random() * 16 | 0;
      const v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  }

  // 获取类型显示名称（优先使用自定义名称）
  getTypeDisplayName(): string {
    return this.customTypeName || InterviewTypeUtil.getDisplayName(this.type);
  }

  // 格式化日期（短格式）
  getShortDate(): string {
    const month = (this.date.getMonth() + 1).toString().padStart(2, '0');
    const day = this.date.getDate().toString().padStart(2, '0');
    return `${month}/${day}`;
  }

  // 格式化完整日期时间
  getFullDateTime(): string {
    const year = this.date.getFullYear();
    const month = (this.date.getMonth() + 1).toString().padStart(2, '0');
    const day = this.date.getDate().toString().padStart(2, '0');
    return `${year}年${month}月${day}日 ${this.startTime}`;
  }

  // 转换为JSON对象
  toJSON(): InterviewJSON {
    return {
      id: this.id,
      jobId: this.jobId,
      type: this.type,
      jobTitle: this.jobTitle,
      companyName: this.companyName,
      customTypeName: this.customTypeName,
      date: this.date.getTime(),
      startTime: this.startTime,
      endTime: this.endTime,
      location: this.location,
      notes: this.notes,
      status: this.status,
      result: this.result,
      feedback: this.feedback,
      isAddedToCalendar: this.isAddedToCalendar
    };
  }

  // 从JSON对象创建
  static fromJSON(json: Record<string, Object>): Interview {
    return new Interview(
      json.jobId as string,
      json.companyName as string,
      json.jobTitle as string,
      new Date(json.date as number),
      json.startTime as string,
      json.endTime as string,
      json.location as string,
      json.type as InterviewType ?? InterviewType.PHONE,
      json.customTypeName as string ?? '',
      json.notes as string ?? '',
      json.id as string,
      json.status as InterviewStatus ?? InterviewStatus.SCHEDULED,
      json.result as InterviewResult ?? InterviewResult.NONE,
      json.feedback as string,
      json.isAddedToCalendar as boolean ?? false
    );
  }
}

// JobJSON 接口定义
export interface JobJSON {
  id: string;
  companyName: string;
  position: string;
  status: JobStatus;
  interviews: InterviewJSON[];
  applicationDate?: number;
  salary: string;
  location?: string;
  description?: string;
  notes?: string;
  contactPerson?: string;
  contactEmail?: string;
  contactPhone?: string;
  isFavorite: boolean;
  isPinned: boolean;
  selectedResumeId?: string;
  isArchived: boolean;
  jobUrl?: string;
  descriptionType: DescriptionType;
  descriptionImagePaths?: string[];
  statusUpdatedAt?: number;
  createdAt: number;
}

// InterviewJSON 接口定义
export interface InterviewJSON {
  id: string;
  jobId: string;
  type: InterviewType;
  jobTitle: string;
  companyName: string;
  customTypeName: string;
  date: number;
  startTime: string;
  endTime: string;
  location: string;
  notes: string;
  status: InterviewStatus;
  result: InterviewResult;
  feedback?: string;
  isAddedToCalendar: boolean;
}
