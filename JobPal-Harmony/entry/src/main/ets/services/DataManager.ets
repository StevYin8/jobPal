import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { Job, JobStatus, Interview, InterviewType, InterviewStatus, InterviewResult } from '../models/Job';
import { Resume } from '../models/Resume';
import { AIPersonaType, ChatSession, ChatMessage, ChatMessageRole, ChatMessageStatus } from '../models/ChatMessage';
import { MBTIResult, MBTIType, MBTIScores } from '../models/MBTIModel';
import { JobIntention, JobIntentionDetail, JobType, SalaryRange } from '../models/JobIntention';
import { CareerProfile } from '../models/CareerProfile';
import { authService } from './AuthService';

// 数据管理器 - 单例模式
export class DataManager {
  private static instance: DataManager;
  private context: common.UIAbilityContext | null = null;
  private dataPreferences: preferences.Preferences | null = null;

  private readonly JOBS_KEY = 'jobs';
  private readonly RESUMES_KEY = 'resumes';
  private readonly FIRST_LAUNCH_KEY = 'isFirstLaunch';
  private readonly SELECTED_PERSONA_KEY = 'selectedPersona';
  private readonly USER_NAME_KEY = 'userName';
  private readonly USER_TITLE_KEY = 'userTitle';
  private readonly IS_PRO_KEY = 'isPro';
  private readonly MBTI_RESULTS_KEY = 'mbtiResults';
  private readonly SAVED_JOBS_KEY = 'savedJobs';
  private readonly ANONYMOUS_ID_KEY = 'anonymousId';
  private readonly AI_USAGE_COUNT_KEY = 'aiUsageCount';
  private readonly AI_USAGE_RESET_DATE_KEY = 'aiUsageResetDate';
  private readonly CHAT_SESSIONS_KEY = 'chatSessions';
  private readonly USER_EMAIL_KEY = 'userEmail';
  private readonly USER_PHONE_KEY = 'userPhone';
  private readonly HUAWEI_OPEN_ID_KEY = 'huaweiOpenId';
  private readonly JOB_INTENTION_KEY = 'jobIntention';
  private readonly CAREER_PROFILE_KEY = 'careerProfile';
  private readonly AI_CONSENT_KEY = 'aiConsent';
  private readonly AI_CONSENT_DATE_KEY = 'aiConsentDate';
  private readonly API_BASE_URL = 'http://120.55.96.42:8000/api';

  // 数据存储
  private _jobs: Job[] = [];
  private _resumes: Resume[] = [];
  private _isFirstLaunch: boolean = true;
  private _anonymousId: string = '';
  private _selectedPersona: AIPersonaType = AIPersonaType.EUNUCH_MODE;
  private _userName: string = '';
  private _userTitle: string = '';
  private _userEmail: string = '';
  private _userPhone: string = '';
  private _isPro: boolean = false;
  private _mbtiResults: MBTIResult[] = [];
  private _savedJobIds: string[] = [];
  private _aiUsageCount: number = 0;
  private _aiUsageResetDate: string = '';
  private _chatSessions: ChatSession[] = [];
  private _huaweiOpenId: string = '';
  private _jobIntention: JobIntention | null = null;
  private _careerProfile: CareerProfile | null = null;
  private _aiConsent: boolean = false;
  private _aiConsentDate: string = '';

  private constructor() {}

  static getInstance(): DataManager {
    if (!DataManager.instance) {
      DataManager.instance = new DataManager();
    }
    return DataManager.instance;
  }

  // 初始化
  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    try {
      this.dataPreferences = await preferences.getPreferences(context, 'jobpal_data');
      await this.loadAllData();
    } catch (error) {
      console.error('DataManager initialize error:', JSON.stringify(error));
    }
  }

  // 加载所有数据
  private async loadAllData(): Promise<void> {
    if (!this.dataPreferences) return;

    try {
      // 加载职位数据
      const jobsJson = await this.dataPreferences.get(this.JOBS_KEY, '[]') as string;
      const jobsArray = JSON.parse(jobsJson) as Record<string, Object>[];
      this._jobs = jobsArray.map(j => Job.fromJSON(j));

      // 加载简历数据
      const resumesJson = await this.dataPreferences.get(this.RESUMES_KEY, '[]') as string;
      const resumesArray = JSON.parse(resumesJson) as Record<string, Object>[];
      this._resumes = resumesArray.map(r => Resume.fromJSON(r));

      // 加载首次启动标识
      this._isFirstLaunch = await this.dataPreferences.get(this.FIRST_LAUNCH_KEY, true) as boolean;

      // 加载选中的AI人格
      const personaValue = await this.dataPreferences.get(this.SELECTED_PERSONA_KEY, AIPersonaType.EUNUCH_MODE) as string;
      this._selectedPersona = personaValue as AIPersonaType;

      // 加载用户名
      this._userName = await this.dataPreferences.get(this.USER_NAME_KEY, '') as string;

      // 加载用户头衔
      this._userTitle = await this.dataPreferences.get(this.USER_TITLE_KEY, '') as string;

      // 加载用户邮箱
      this._userEmail = await this.dataPreferences.get(this.USER_EMAIL_KEY, '') as string;

      // 加载用户手机号
      this._userPhone = await this.dataPreferences.get(this.USER_PHONE_KEY, '') as string;

      // 加载华为openId
      this._huaweiOpenId = await this.dataPreferences.get(this.HUAWEI_OPEN_ID_KEY, '') as string;

      // 加载Pro状态
      this._isPro = await this.dataPreferences.get(this.IS_PRO_KEY, false) as boolean;

      // 加载或生成匿名ID
      let savedAnonymousId = await this.dataPreferences.get(this.ANONYMOUS_ID_KEY, '') as string;
      if (!savedAnonymousId) {
        savedAnonymousId = this.generateUUID();
        await this.dataPreferences.put(this.ANONYMOUS_ID_KEY, savedAnonymousId);
        await this.dataPreferences.flush();
      }
      this._anonymousId = savedAnonymousId;

      // 加载AI使用统计
      this._aiUsageCount = await this.dataPreferences.get(this.AI_USAGE_COUNT_KEY, 0) as number;
      this._aiUsageResetDate = await this.dataPreferences.get(this.AI_USAGE_RESET_DATE_KEY, '') as string;
      // 检查是否需要重置（按月重置）
      await this.checkAndResetAIUsage();

      // 加载聊天会话
      await this.loadChatSessions();

      // 加载求职意向
      const intentionJson = await this.dataPreferences.get(this.JOB_INTENTION_KEY, '') as string;
      if (intentionJson) {
        this._jobIntention = JobIntention.fromJSON(JSON.parse(intentionJson) as Record<string, Object>);
      }

      // 加载职业档案
      const profileJson = await this.dataPreferences.get(this.CAREER_PROFILE_KEY, '') as string;
      if (profileJson) {
        this._careerProfile = CareerProfile.fromJSON(JSON.parse(profileJson) as Record<string, Object>);
      }

      // 加载MBTI测试结果
      await this.loadMBTIResults();

      // 加载AI同意状态（按账号维度）
      await this.reloadAIConsentForCurrentAccount();

    } catch (error) {
      console.error('Load data error:', JSON.stringify(error));
    }
  }

  // 加载MBTI结果
  private async loadMBTIResults(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      const resultsJson = await this.dataPreferences.get(this.MBTI_RESULTS_KEY, '[]') as string;
      const resultsArray = JSON.parse(resultsJson) as MBTIResultData[];
      const results: MBTIResult[] = [];
      for (const r of resultsArray) {
        const scores = new MBTIScores(
          r.scores.E, r.scores.I, r.scores.S, r.scores.N,
          r.scores.T, r.scores.F, r.scores.J, r.scores.P
        );
        const result = new MBTIResult(
          r.id,
          r.type as MBTIType,
          new Date(r.testDate),
          scores
        );
        results.push(result);
      }
      this._mbtiResults = results;
    } catch (error) {
      console.error('Load MBTI results error:', JSON.stringify(error));
      this._mbtiResults = [];
    }
  }

  // 生成UUID
  private generateUUID(): string {
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
      const r = Math.random() * 16 | 0;
      const v = c === 'x' ? r : (r & 0x3 | 0x8);
      return v.toString(16);
    });
  }

  // 获取匿名ID
  get anonymousId(): string {
    return this._anonymousId;
  }

  // 保存职位数据
  private async saveJobs(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      const jobsJson = JSON.stringify(this._jobs.map(j => j.toJSON()));
      await this.dataPreferences.put(this.JOBS_KEY, jobsJson);
      await this.dataPreferences.flush();
    } catch (error) {
      console.error('Save jobs error:', JSON.stringify(error));
    }
  }

  // 保存简历数据
  private async saveResumes(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      const resumesJson = JSON.stringify(this._resumes.map(r => r.toJSON()));
      await this.dataPreferences.put(this.RESUMES_KEY, resumesJson);
      await this.dataPreferences.flush();
    } catch (error) {
      console.error('Save resumes error:', JSON.stringify(error));
    }
  }

  // ========== 职位相关操作 ==========

  // 获取所有职位（不含归档）- 返回副本以确保状态更新
  getJobs(): Job[] {
    return this._jobs.filter(j => !j.isArchived);
  }

  // 获取所有职位（包含归档）- 返回副本以确保状态更新
  getAllJobs(): Job[] {
    return [...this._jobs];
  }

  // 获取归档职位
  getArchivedJobs(): Job[] {
    return this._jobs.filter(j => j.isArchived);
  }

  // 根据状态获取职位
  getJobsByStatus(status: JobStatus): Job[] {
    return this._jobs.filter(j => j.status === status && !j.isArchived);
  }

  // 根据ID获取职位
  getJobById(id: string): Job | undefined {
    return this._jobs.find(j => j.id === id);
  }

  // 添加职位
  async addJob(job: Job): Promise<void> {
    this._jobs.unshift(job);
    await this.saveJobs();
  }

  // 更新职位
  async updateJob(job: Job): Promise<void> {
    const index = this._jobs.findIndex(j => j.id === job.id);
    if (index !== -1) {
      this._jobs[index] = job;
      await this.saveJobs();
    }
  }

  // 删除职位
  async deleteJob(id: string): Promise<void> {
    this._jobs = this._jobs.filter(j => j.id !== id);
    await this.saveJobs();
  }

  // 归档职位
  async archiveJob(id: string): Promise<void> {
    const job = this._jobs.find(j => j.id === id);
    if (job) {
      job.isArchived = true;
      await this.saveJobs();
    }
  }

  // 恢复归档职位
  async unarchiveJob(id: string): Promise<void> {
    const job = this._jobs.find(j => j.id === id);
    if (job) {
      job.isArchived = false;
      await this.saveJobs();
    }
  }

  // 切换收藏状态
  async toggleFavorite(id: string): Promise<void> {
    const job = this._jobs.find(j => j.id === id);
    if (job) {
      job.isFavorite = !job.isFavorite;
      await this.saveJobs();
    }
  }

  // 切换置顶状态
  async togglePinned(id: string): Promise<void> {
    const job = this._jobs.find(j => j.id === id);
    if (job) {
      job.isPinned = !job.isPinned;
      await this.saveJobs();
    }
  }

  // 更新职位状态
  async updateJobStatus(id: string, status: JobStatus): Promise<void> {
    const job = this._jobs.find(j => j.id === id);
    if (job) {
      job.status = status;
      job.statusUpdatedAt = new Date();
      await this.saveJobs();
    }
  }

  // ========== 面试相关操作 ==========

  // 获取所有面试
  getAllInterviews(): Interview[] {
    const interviews: Interview[] = [];
    for (const job of this._jobs) {
      interviews.push(...job.interviews);
    }
    return interviews.sort((a, b) => b.date.getTime() - a.date.getTime());
  }

  // 获取即将进行的面试
  getUpcomingInterviews(): Interview[] {
    const now = new Date();
    return this.getAllInterviews()
      .filter(i => i.date >= now)
      .sort((a, b) => a.date.getTime() - b.date.getTime());
  }

  // 获取今日面试
  getTodayInterviews(): Interview[] {
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    const tomorrow = new Date(today);
    tomorrow.setDate(tomorrow.getDate() + 1);

    return this.getAllInterviews()
      .filter(i => i.date >= today && i.date < tomorrow);
  }

  // 根据ID获取面试
  getInterviewById(id: string): Interview | undefined {
    for (const job of this._jobs) {
      const interview = job.interviews.find(i => i.id === id);
      if (interview) {
        return interview;
      }
    }
    return undefined;
  }

  // 添加面试
  async addInterview(jobId: string, interview: Interview): Promise<void> {
    const job = this._jobs.find(j => j.id === jobId);
    if (job) {
      job.interviews.push(interview);
      // 如果添加面试，自动更新职位状态为面试中（从意愿或已申请状态）
      if (job.status === JobStatus.WISHLIST || job.status === JobStatus.APPLIED) {
        job.status = JobStatus.INTERVIEWING;
        job.statusUpdatedAt = new Date();
      }
      await this.saveJobs();
    }
  }

  // 更新面试
  async updateInterview(jobId: string, interview: Interview): Promise<void> {
    const job = this._jobs.find(j => j.id === jobId);
    if (job) {
      const index = job.interviews.findIndex(i => i.id === interview.id);
      if (index !== -1) {
        job.interviews[index] = interview;
        await this.saveJobs();
      }
    }
  }

  // 删除面试
  async deleteInterview(jobId: string, interviewId: string): Promise<void> {
    const job = this._jobs.find(j => j.id === jobId);
    if (job) {
      job.interviews = job.interviews.filter(i => i.id !== interviewId);
      await this.saveJobs();
    }
  }

  // ========== 简历相关操作 ==========

  // 获取所有简历
  getResumes(): Resume[] {
    return this._resumes;
  }

  // 获取默认简历
  getDefaultResume(): Resume | undefined {
    return this._resumes.find(r => r.isDefault);
  }

  // 添加简历
  async addResume(resume: Resume): Promise<void> {
    // 如果是第一个简历，设为默认
    if (this._resumes.length === 0) {
      resume.isDefault = true;
    }
    this._resumes.push(resume);
    await this.saveResumes();
  }

  // 更新简历
  async updateResume(resume: Resume): Promise<void> {
    const index = this._resumes.findIndex(r => r.id === resume.id);
    if (index !== -1) {
      this._resumes[index] = resume;
      await this.saveResumes();
    }
  }

  // 删除简历
  async deleteResume(id: string): Promise<void> {
    this._resumes = this._resumes.filter(r => r.id !== id);
    await this.saveResumes();
  }

  // 设置默认简历
  async setDefaultResume(id: string): Promise<void> {
    for (const resume of this._resumes) {
      resume.isDefault = resume.id === id;
    }
    await this.saveResumes();
  }

  // ========== 用户设置相关 ==========

  // 获取是否首次启动
  get isFirstLaunch(): boolean {
    return this._isFirstLaunch;
  }

  // 设置首次启动完成
  async setFirstLaunchComplete(): Promise<void> {
    this._isFirstLaunch = false;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.FIRST_LAUNCH_KEY, false);
      await this.dataPreferences.flush();
    }
  }

  // 获取选中的AI人格
  get selectedPersona(): AIPersonaType {
    return this._selectedPersona;
  }

  // 设置AI人格
  async setSelectedPersona(persona: AIPersonaType): Promise<void> {
    this._selectedPersona = persona;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.SELECTED_PERSONA_KEY, persona);
      await this.dataPreferences.flush();
    }
  }

  // 获取用户名
  get userName(): string {
    return this._userName;
  }

  // 设置用户名
  async setUserName(name: string): Promise<void> {
    this._userName = name;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.USER_NAME_KEY, name);
      await this.dataPreferences.flush();
    }
  }

  // 获取用户头衔
  get userTitle(): string {
    return this._userTitle;
  }

  // 设置用户头衔
  async setUserTitle(title: string): Promise<void> {
    this._userTitle = title;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.USER_TITLE_KEY, title);
      await this.dataPreferences.flush();
    }
  }

  // 获取用户邮箱
  get userEmail(): string {
    return this._userEmail;
  }

  // 设置用户邮箱
  async setUserEmail(email: string): Promise<void> {
    this._userEmail = email;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.USER_EMAIL_KEY, email);
      await this.dataPreferences.flush();
    }
  }

  // 获取用户手机号
  get userPhone(): string {
    return this._userPhone;
  }

  // 设置用户手机号
  async setUserPhone(phone: string): Promise<void> {
    this._userPhone = phone;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.USER_PHONE_KEY, phone);
      await this.dataPreferences.flush();
    }
  }

  // 获取华为openId
  get huaweiOpenId(): string {
    return this._huaweiOpenId;
  }

  // 设置华为openId
  async setHuaweiOpenId(openId: string): Promise<void> {
    this._huaweiOpenId = openId;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.HUAWEI_OPEN_ID_KEY, openId);
      await this.dataPreferences.flush();
    }
  }

  // 获取求职意向
  get jobIntention(): JobIntention | null {
    return this._jobIntention;
  }

  // 设置求职意向
  async setJobIntention(intention: JobIntention): Promise<void> {
    intention.updatedAt = new Date();
    this._jobIntention = intention;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.JOB_INTENTION_KEY, JSON.stringify(intention.toJSON()));
      await this.dataPreferences.flush();
    }
  }

  // 清空求职意向
  async clearJobIntention(): Promise<void> {
    this._jobIntention = null;
    if (this.dataPreferences) {
      await this.dataPreferences.delete(this.JOB_INTENTION_KEY);
      await this.dataPreferences.flush();
    }
  }

  // 获取职业档案
  async getCareerProfile(): Promise<CareerProfile | null> {
    return this._careerProfile;
  }

  // 设置职业档案
  async setCareerProfile(profile: CareerProfile): Promise<void> {
    profile.updatedAt = new Date();
    profile.calculateCompleteness();
    this._careerProfile = profile;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.CAREER_PROFILE_KEY, JSON.stringify(profile.toJSON()));
      await this.dataPreferences.flush();
    }
    // 同步到后端
    await this.syncCareerProfile();
  }

  // 同步职业档案到后端
  async syncCareerProfile(): Promise<boolean> {
    if (!this._careerProfile) return false;
    try {
      const httpRequest = http.createHttp();
      const provider = this._huaweiOpenId ? 'huawei' : 'anonymous';
      const providerId = this._huaweiOpenId || this._anonymousId;

      const payload: Record<string, Object> = {};
      payload['profile'] = this._careerProfile.toJSON();

      // 使用 AuthService 获取认证头，登录后会自动添加 Bearer Token
      const response = await httpRequest.request(
        `${this.API_BASE_URL}/career-profile?provider_user_id=${providerId}&provider=${provider}`,
        {
          method: http.RequestMethod.PUT,
          header: authService.getAuthHeaders(),
          extraData: JSON.stringify(payload),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      httpRequest.destroy();
      return response.responseCode === 200;
    } catch (error) {
      console.error('Sync career profile error:', JSON.stringify(error));
      return false;
    }
  }

  // 从后端加载职业档案
  async loadCareerProfileFromServer(): Promise<boolean> {
    try {
      const provider = this._huaweiOpenId ? 'huawei' : 'anonymous';
      const providerId = this._huaweiOpenId || this._anonymousId;

      const httpRequest = http.createHttp();
      // 使用 AuthService 获取认证头，登录后会自动添加 Bearer Token
      const response = await httpRequest.request(
        `${this.API_BASE_URL}/career-profile?provider_user_id=${providerId}&provider=${provider}`,
        {
          method: http.RequestMethod.GET,
          header: authService.getAuthHeaders(),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as Record<string, Object>;
        if (result.profile) {
          this._careerProfile = CareerProfile.fromJSON(result.profile as Record<string, Object>);
          await this.dataPreferences?.put(this.CAREER_PROFILE_KEY, JSON.stringify(this._careerProfile.toJSON()));
          await this.dataPreferences?.flush();
        }
        httpRequest.destroy();
        return true;
      }
      httpRequest.destroy();
      return false;
    } catch (error) {
      console.error('Load career profile from server error:', JSON.stringify(error));
      return false;
    }
  }

  // 同步用户资料到后端
  async syncUserProfile(): Promise<boolean> {
    try {
      const httpRequest = http.createHttp();
      // 构建求职意向详情数据
      let jobIntentionDetail: JobIntentionDetail | null = null;
      if (this._jobIntention) {
        const detail: JobIntentionDetail = {
          job_type: this._jobIntention.jobType,
          work_cities: this._jobIntention.workCities,
          position: this._jobIntention.position,
          salary_min: this._jobIntention.salaryRange.min,
          salary_max: this._jobIntention.salaryRange.max,
          custom_salary: this._jobIntention.customSalary,
          industry: this._jobIntention.industry,
          custom_industry: this._jobIntention.customIndustry,
          industries: this._jobIntention.industries
        };
        jobIntentionDetail = detail;
      }
      const payload: SyncUserProfilePayload = {
        job_intention_detail: jobIntentionDetail
      };

      const nickname = this._userName.trim();
      if (nickname.length > 0) {
        payload.nickname = nickname;
      }
      const jobIntention = this._userTitle.trim();
      if (jobIntention.length > 0) {
        payload.job_intention = jobIntention;
      }
      const email = this._userEmail.trim();
      if (email.length > 0) {
        payload.email = email;
      }

      const body = JSON.stringify(payload);

      // 登录态下使用 token 用户接口，避免按匿名ID误同步到其他账号
      if (authService.isLoggedIn) {
        const profilePayload: AuthProfilePayload = {
          nickname: this._userName,
          email: this._userEmail
        };

        const profileResponse = await httpRequest.request(
          `${this.API_BASE_URL}/auth/user/profile`,
          {
            method: http.RequestMethod.PUT,
            header: authService.getAuthHeaders(),
            extraData: JSON.stringify(profilePayload),
            connectTimeout: 10000,
            readTimeout: 10000
          }
        );

        if (profileResponse.responseCode !== 200) {
          httpRequest.destroy();
          return false;
        }

        const intentionPayload: JobIntentionDetail = {
          job_type: jobIntentionDetail?.job_type ?? JobType.FULL_TIME,
          work_cities: jobIntentionDetail?.work_cities ?? [],
          position: jobIntentionDetail?.position ?? this._userTitle,
          salary_min: jobIntentionDetail?.salary_min ?? 0,
          salary_max: jobIntentionDetail?.salary_max ?? 0,
          custom_salary: jobIntentionDetail?.custom_salary ?? '',
          industry: jobIntentionDetail?.industry ?? '',
          custom_industry: jobIntentionDetail?.custom_industry ?? '',
          industries: jobIntentionDetail?.industries ?? []
        };

        const intentionResponse = await httpRequest.request(
          `${this.API_BASE_URL}/auth/user/job-intention`,
          {
            method: http.RequestMethod.PUT,
            header: authService.getAuthHeaders(),
            extraData: JSON.stringify(intentionPayload),
            connectTimeout: 10000,
            readTimeout: 10000
          }
        );

        httpRequest.destroy();
        return intentionResponse.responseCode === 200;
      }

      // 根据是否有华为openId决定使用哪个provider
      const provider = this._huaweiOpenId ? 'huawei' : 'anonymous';
      const providerId = this._huaweiOpenId || this._anonymousId;

      // 使用 AuthService 获取认证头，登录后会自动添加 Bearer Token
      const response = await httpRequest.request(
        `${this.API_BASE_URL}/auth/profile?provider_user_id=${providerId}&provider=${provider}`,
        {
          method: http.RequestMethod.PUT,
          header: authService.getAuthHeaders(),
          extraData: body,
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      httpRequest.destroy();
      return response.responseCode === 200;
    } catch (error) {
      console.error('Sync user profile error:', JSON.stringify(error));
      return false;
    }
  }

  // 从后端加载用户资料
  async loadUserProfileFromServer(force: boolean = false): Promise<boolean> {
    // 默认策略：本地已有用户名则不拉取（以本地为准）；force=true时强制刷新
    if (!force && this._userName) {
      return true;
    }

    try {
      const httpRequest = http.createHttp();
      let profileUrl = '';
      if (authService.isLoggedIn) {
        profileUrl = `${this.API_BASE_URL}/auth/user/profile`;
      } else {
        const provider = this._huaweiOpenId ? 'huawei' : 'anonymous';
        const providerId = this._huaweiOpenId || this._anonymousId;
        profileUrl = `${this.API_BASE_URL}/auth/profile?provider_user_id=${providerId}&provider=${provider}`;
      }

      // 使用 AuthService 获取认证头，登录后会自动添加 Bearer Token
      const response = await httpRequest.request(
        profileUrl,
        {
          method: http.RequestMethod.GET,
          header: authService.getAuthHeaders(),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as UserProfileResponse;
        this._userName = result.nickname ?? '';
        this._userTitle = result.job_intention ?? '';
        this._userEmail = result.email ?? '';
        this._userPhone = result.phone ?? '';
        await this.dataPreferences?.put(this.USER_NAME_KEY, this._userName);
        await this.dataPreferences?.put(this.USER_TITLE_KEY, this._userTitle);
        await this.dataPreferences?.put(this.USER_EMAIL_KEY, this._userEmail);
        await this.dataPreferences?.put(this.USER_PHONE_KEY, this._userPhone);

        if (result.job_intention_detail) {
          const detail = result.job_intention_detail;
          const intention = new JobIntention();

          if (detail.job_type) {
            intention.jobType = detail.job_type as JobType;
          }
          if (detail.work_cities) {
            intention.workCities = detail.work_cities.slice();
          }
          if (detail.position !== undefined && detail.position !== null) {
            intention.position = detail.position;
          }
          intention.salaryRange = new SalaryRange(detail.salary_min ?? 0, detail.salary_max ?? 0);
          intention.customSalary = detail.custom_salary ?? '';
          intention.industry = detail.industry ?? '';
          intention.customIndustry = detail.custom_industry ?? '';
          intention.industries = detail.industries ?? [];
          intention.updatedAt = new Date();
          this._jobIntention = intention;
          if (!this._userTitle && intention.position) {
            this._userTitle = intention.position;
            await this.dataPreferences?.put(this.USER_TITLE_KEY, this._userTitle);
          }
          await this.dataPreferences?.put(this.JOB_INTENTION_KEY, JSON.stringify(intention.toJSON()));
        } else {
          this._jobIntention = null;
          await this.dataPreferences?.delete(this.JOB_INTENTION_KEY);
        }

        if (result.is_pro !== undefined) {
          this._isPro = result.is_pro;
          await this.dataPreferences?.put(this.IS_PRO_KEY, result.is_pro);
        }
        if (result.ai_consent !== undefined) {
          await this.applyAIConsentFromServer(result.ai_consent, result.ai_consent_date ?? '');
        }
        await this.dataPreferences?.flush();
        httpRequest.destroy();
        return true;
      }
      httpRequest.destroy();
      return false;
    } catch (error) {
      console.error('Load user profile from server error:', JSON.stringify(error));
      return false;
    }
  }

  // 获取Pro状态
  get isPro(): boolean {
    return this._isPro;
  }

  // 设置Pro状态
  async setIsPro(isPro: boolean): Promise<void> {
    this._isPro = isPro;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.IS_PRO_KEY, isPro);
      await this.dataPreferences.flush();
    }
  }

  // ========== AI 同意相关 ==========

  private async getAIConsentStorageKeys(): Promise<Record<string, string>> {
    let suffix = 'guest';
    if (this.context) {
      try {
        const authPrefs = await preferences.getPreferences(this.context, 'auth_settings');
        const isLoggedIn = await authPrefs.get('isLoggedIn', false) as boolean;
        if (isLoggedIn) {
          const openId = await authPrefs.get('openId', '') as string;
          const phone = await authPrefs.get('phone', '') as string;
          const userId = await authPrefs.get('userId', 0) as number;

          if (openId && openId.length > 0) {
            suffix = `huawei_${openId}`;
          } else if (phone && phone.length > 0) {
            suffix = `phone_${phone}`;
          } else if (userId > 0) {
            suffix = `uid_${userId}`;
          } else {
            suffix = 'logged_in';
          }
        }
      } catch (error) {
        console.error('Resolve AI consent key error:', JSON.stringify(error));
      }
    }

    const keys: Record<string, string> = {};
    keys.consent = `${this.AI_CONSENT_KEY}_${suffix}`;
    keys.date = `${this.AI_CONSENT_DATE_KEY}_${suffix}`;
    return keys;
  }

  async reloadAIConsentForCurrentAccount(): Promise<void> {
    if (!this.dataPreferences) {
      return;
    }

    try {
      const keys = await this.getAIConsentStorageKeys();
      const isGuestScope = keys.consent === `${this.AI_CONSENT_KEY}_guest`;

      const scopedConsentRaw = await this.dataPreferences.get(keys.consent, -1) as boolean | number;
      if (typeof scopedConsentRaw === 'boolean') {
        this._aiConsent = scopedConsentRaw;
      } else if (isGuestScope) {
        // 兼容旧版本设备级存储（仅游客态）
        this._aiConsent = await this.dataPreferences.get(this.AI_CONSENT_KEY, false) as boolean;
      } else {
        this._aiConsent = false;
      }

      const scopedDateRaw = await this.dataPreferences.get(keys.date, '__unset__') as string;
      if (scopedDateRaw !== '__unset__') {
        this._aiConsentDate = scopedDateRaw;
      } else if (isGuestScope) {
        // 兼容旧版本设备级存储（仅游客态）
        this._aiConsentDate = await this.dataPreferences.get(this.AI_CONSENT_DATE_KEY, '') as string;
      } else {
        this._aiConsentDate = '';
      }
    } catch (error) {
      console.error('Reload AI consent error:', JSON.stringify(error));
      this._aiConsent = false;
      this._aiConsentDate = '';
    }
  }

  private async saveAIConsentToCurrentScope(consent: boolean, consentDate: string): Promise<void> {
    this._aiConsent = consent;
    this._aiConsentDate = consent ? consentDate : '';

    if (!this.dataPreferences) {
      return;
    }

    const keys = await this.getAIConsentStorageKeys();
    await this.dataPreferences.put(keys.consent, this._aiConsent);
    await this.dataPreferences.put(keys.date, this._aiConsentDate);
    await this.dataPreferences.flush();
  }

  private async applyAIConsentFromServer(consent: boolean, consentDate: string | null | undefined): Promise<void> {
    const normalizedDate = consentDate ?? '';
    const resolvedDate = consent ? (normalizedDate.length > 0 ? normalizedDate : new Date().toISOString()) : '';
    await this.saveAIConsentToCurrentScope(consent, resolvedDate);
  }

  async syncAIConsentFromServer(): Promise<boolean> {
    if (!authService.isLoggedIn) {
      await this.reloadAIConsentForCurrentAccount();
      return false;
    }

    const httpRequest = http.createHttp();
    try {
      const response = await httpRequest.request(
        `${this.API_BASE_URL}/auth/user/profile`,
        {
          method: http.RequestMethod.GET,
          header: authService.getAuthHeaders(),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode !== 200) {
        return false;
      }

      const result = JSON.parse(response.result as string) as UserProfileResponse;
      if (result.ai_consent === undefined) {
        return false;
      }
      await this.applyAIConsentFromServer(result.ai_consent, result.ai_consent_date);
      return true;
    } catch (error) {
      console.error('Sync AI consent from server error:', JSON.stringify(error));
      return false;
    } finally {
      httpRequest.destroy();
    }
  }

  private async syncAIConsentToServer(consent: boolean, consentDate: string): Promise<boolean> {
    if (!authService.isLoggedIn) {
      return false;
    }

    const httpRequest = http.createHttp();
    try {
      const payload: AIConsentPayload = {
        ai_consent: consent,
        ai_consent_date: consent ? consentDate : null
      };
      const response = await httpRequest.request(
        `${this.API_BASE_URL}/auth/user/profile`,
        {
          method: http.RequestMethod.PUT,
          header: authService.getAuthHeaders(),
          extraData: JSON.stringify(payload),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode !== 200) {
        return false;
      }

      try {
        const result = JSON.parse(response.result as string) as Record<string, Object | null>;
        if (result.ai_consent !== undefined) {
          const rawDate = result.ai_consent_date;
          const serverDate = typeof rawDate === 'string' ? rawDate : null;
          await this.applyAIConsentFromServer(result.ai_consent as boolean, serverDate);
        }
      } catch (parseError) {
        console.error('Parse AI consent update response error:', JSON.stringify(parseError));
      }
      return true;
    } catch (error) {
      console.error('Sync AI consent to server error:', JSON.stringify(error));
      return false;
    } finally {
      httpRequest.destroy();
    }
  }

  // 获取AI同意状态
  get aiConsent(): boolean {
    return this._aiConsent;
  }

  // 获取AI同意日期
  get aiConsentDate(): string {
    return this._aiConsentDate;
  }

  // 设置AI同意状态
  async setAIConsent(consent: boolean): Promise<void> {
    const consentDate = consent ? new Date().toISOString() : '';
    await this.saveAIConsentToCurrentScope(consent, consentDate);

    if (authService.isLoggedIn) {
      const synced = await this.syncAIConsentToServer(consent, consentDate);
      if (!synced) {
        console.error('Sync AI consent to server failed');
      }
    }
  }

  // 检查是否需要显示AI同意弹窗
  shouldShowAIConsent(): boolean {
    return !this._aiConsent;
  }

  // ========== 统计数据 ==========

  // 获取职位统计
  getJobStats(): JobStats {
    const jobs = this.getJobs();
    const stats: JobStats = {
      total: jobs.length,
      byStatus: new Map<JobStatus, number>(),
      interviewCount: 0,
      offerCount: 0,
      interviewRate: 0,
      offerRate: 0
    };

    for (const status of [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER, JobStatus.REJECTED]) {
      stats.byStatus.set(status, 0);
    }

    for (const job of jobs) {
      const count = stats.byStatus.get(job.status) ?? 0;
      stats.byStatus.set(job.status, count + 1);

      if (job.status === JobStatus.INTERVIEWING || job.status === JobStatus.OFFER) {
        stats.interviewCount++;
      }
      if (job.status === JobStatus.OFFER) {
        stats.offerCount++;
      }
    }

    const appliedCount = (stats.byStatus.get(JobStatus.APPLIED) ?? 0) +
      (stats.byStatus.get(JobStatus.INTERVIEWING) ?? 0) +
      (stats.byStatus.get(JobStatus.OFFER) ?? 0) +
      (stats.byStatus.get(JobStatus.REJECTED) ?? 0);

    if (appliedCount > 0) {
      stats.interviewRate = (stats.interviewCount / appliedCount) * 100;
      stats.offerRate = (stats.offerCount / appliedCount) * 100;
    }

    return stats;
  }

  // ========== MBTI 相关操作 ==========

  // 获取所有 MBTI 测试结果
  getMBTIResults(): MBTIResult[] {
    return this._mbtiResults;
  }

  // 保存 MBTI 测试结果
  async saveMBTIResult(result: MBTIResult): Promise<void> {
    this._mbtiResults.unshift(result);
    await this.saveMBTIResults();
  }

  // 删除 MBTI 测试结果
  async deleteMBTIResult(id: string): Promise<void> {
    this._mbtiResults = this._mbtiResults.filter(r => r.id !== id);
    await this.saveMBTIResults();
  }

  // 保存 MBTI 结果到存储
  private async saveMBTIResults(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      // 序列化时将Date转换为时间戳
      const resultsData: MBTIResultSaveData[] = [];
      for (const r of this._mbtiResults) {
        const data = new MBTIResultSaveData();
        data.id = r.id;
        data.type = r.type;
        data.testDate = r.testDate instanceof Date ? r.testDate.getTime() : 0;
        data.scores = r.scores;
        resultsData.push(data);
      }
      const resultsJson = JSON.stringify(resultsData);
      await this.dataPreferences.put(this.MBTI_RESULTS_KEY, resultsJson);
      await this.dataPreferences.flush();
    } catch (error) {
      console.error('Save MBTI results error:', JSON.stringify(error));
    }
  }

  // ========== AI使用统计相关 ==========

  // 获取AI使用次数
  getAIUsageCount(): number {
    return this._aiUsageCount;
  }

  // 获取AI使用限制（免费用户每月5次）
  getAIUsageLimit(): number {
    return this._isPro ? 999 : 5;
  }

  // 获取剩余AI使用次数
  getRemainingAICalls(): number {
    if (this._isPro) return 999;
    return Math.max(0, this.getAIUsageLimit() - this._aiUsageCount);
  }

  // 是否达到AI使用限制
  hasReachedAILimit(): boolean {
    if (this._isPro) return false;
    return this._aiUsageCount >= this.getAIUsageLimit();
  }

  // 增加AI使用次数
  async incrementAIUsage(): Promise<void> {
    this._aiUsageCount++;
    if (this.dataPreferences) {
      await this.dataPreferences.put(this.AI_USAGE_COUNT_KEY, this._aiUsageCount);
      await this.dataPreferences.flush();
    }
  }

  // 检查并重置AI使用次数（按月重置）
  private async checkAndResetAIUsage(): Promise<void> {
    const now = new Date();
    const currentMonth = `${now.getFullYear()}-${(now.getMonth() + 1).toString().padStart(2, '0')}`;
    if (this._aiUsageResetDate !== currentMonth) {
      this._aiUsageCount = 0;
      this._aiUsageResetDate = currentMonth;
      if (this.dataPreferences) {
        await this.dataPreferences.put(this.AI_USAGE_COUNT_KEY, 0);
        await this.dataPreferences.put(this.AI_USAGE_RESET_DATE_KEY, currentMonth);
        await this.dataPreferences.flush();
      }
    }
  }

  // ========== 收藏职位相关操作 ==========

  // 获取收藏的职位
  getSavedJobs(): Job[] {
    return this._jobs.filter(j => j.isFavorite);
  }

  // 检查职位是否已收藏
  isJobSaved(jobId: string): boolean {
    const job = this._jobs.find(j => j.id === jobId);
    return job?.isFavorite ?? false;
  }

  // ========== 数据导入导出 ==========

  // 导出所有数据
  async exportAllData(): Promise<string> {
    // 收集所有面试记录
    const allInterviews: Object[] = [];
    for (const job of this._jobs) {
      if (job.interviews && job.interviews.length > 0) {
        allInterviews.push(...job.interviews.map(i => i.toJSON()));
      }
    }

    // 准备聊天会话数据
    const chatSessionsData: ExportChatSession[] = this._chatSessions.map((s: ChatSession): ExportChatSession => {
      const exportMessages: ExportChatMessage[] = s.messages.map((m: ChatMessage): ExportChatMessage => {
        return {
          id: m.id,
          role: m.role,
          content: m.content,
          timestamp: m.timestamp.toISOString(),
          status: m.status
        };
      });
      return {
        id: s.id,
        title: s.title,
        persona: s.persona,
        createdAt: s.createdAt.toISOString(),
        updatedAt: s.updatedAt.toISOString(),
        messages: exportMessages
      };
    });

    const exportData: ExportData = {
      version: '2.1',
      exportDate: new Date().toISOString(),
      jobs: this._jobs.map(j => j.toJSON()),
      interviews: allInterviews,
      resumes: this._resumes.map(r => r.toJSON()),
      chatSessions: chatSessionsData,
      mbtiResults: this._mbtiResults.map((r: MBTIResult): ExportMBTIResult => {
        return {
          id: r.id,
          type: r.type,
          testDate: r.testDate.toISOString(),
          scores: r.scores
        };
      }),
      settings: {
        userName: this._userName,
        userTitle: this._userTitle,
        selectedPersona: this._selectedPersona
      }
    };
    return JSON.stringify(exportData, null, 2);
  }

  // 导入数据
  async importData(jsonString: string): Promise<boolean> {
    try {
      const importData = JSON.parse(jsonString) as Record<string, Object>;

      // 导入职位
      if (importData.jobs && Array.isArray(importData.jobs)) {
        const jobs = (importData.jobs as Record<string, Object>[]).map(j => Job.fromJSON(j));
        for (const job of jobs) {
          const exists = this._jobs.find(j => j.id === job.id);
          if (!exists) {
            this._jobs.push(job);
          }
        }
        await this.saveJobs();
      }

      // 导入面试记录（独立的interviews数组，iOS格式）
      if (importData.interviews && Array.isArray(importData.interviews)) {
        const interviews = importData.interviews as Record<string, Object>[];
        for (const interviewData of interviews) {
          const jobId = interviewData.jobId as string;
          const job = this._jobs.find(j => j.id === jobId);
          if (job) {
            // 检查面试是否已存在
            const interviewId = interviewData.id as string;
            const exists = job.interviews.find(i => i.id === interviewId);
            if (!exists) {
              // 使用Interview.fromJSON创建面试对象
              const interview = Interview.fromJSON(interviewData);
              job.interviews.push(interview);
            }
          }
        }
        await this.saveJobs();
      }

      // 导入简历
      if (importData.resumes && Array.isArray(importData.resumes)) {
        const resumes = (importData.resumes as Record<string, Object>[]).map(r => Resume.fromJSON(r));
        for (const resume of resumes) {
          const exists = this._resumes.find(r => r.id === resume.id);
          if (!exists) {
            this._resumes.push(resume);
          }
        }
        await this.saveResumes();
      }

      // 导入AI聊天会话
      if (importData.chatSessions && Array.isArray(importData.chatSessions)) {
        const sessions = importData.chatSessions as Record<string, Object>[];
        for (const sessionData of sessions) {
          const sessionId = sessionData.id as string;
          const exists = this._chatSessions.find(s => s.id === sessionId);
          if (!exists) {
            // 创建聊天会话对象
            const messages: ChatMessage[] = [];
            if (sessionData.messages && Array.isArray(sessionData.messages)) {
              for (const msgData of sessionData.messages as Record<string, Object>[]) {
                const msg = new ChatMessage(
                  msgData.role as ChatMessageRole,
                  msgData.content as string,
                  msgData.id as string,
                  new Date(msgData.timestamp as string),
                  msgData.status as ChatMessageStatus
                );
                messages.push(msg);
              }
            }
            
            const session: ChatSession = {
              id: sessionId,
              title: sessionData.title as string,
              persona: (sessionData.persona as AIPersonaType) || AIPersonaType.EUNUCH_MODE,
              createdAt: new Date(sessionData.createdAt as string),
              updatedAt: new Date(sessionData.updatedAt as string),
              messages: messages
            };
            this._chatSessions.push(session);
          }
        }
        await this.saveChatSessions();
      }

      // 导入 MBTI 结果
      if (importData.mbtiResults && Array.isArray(importData.mbtiResults)) {
        const results = importData.mbtiResults as MBTIResult[];
        for (const result of results) {
          const exists = this._mbtiResults.find(r => r.id === result.id);
          if (!exists) {
            this._mbtiResults.push(result);
          }
        }
        await this.saveMBTIResults();
      }

      // 导入设置（可选）
      if (importData.settings) {
        const settings = importData.settings as Record<string, Object>;
        if (settings.userName && typeof settings.userName === 'string') {
          this._userName = settings.userName;
        }
        if (settings.userTitle && typeof settings.userTitle === 'string') {
          this._userTitle = settings.userTitle;
        }
        if (settings.selectedPersona && typeof settings.selectedPersona === 'string') {
          this._selectedPersona = settings.selectedPersona as AIPersonaType;
        }
        await this.syncUserProfile();
      }

      return true;
    } catch (error) {
      console.error('Import data error:', JSON.stringify(error));
      return false;
    }
  }

  // ========== 聊天会话相关操作 ==========

  // 获取所有聊天会话
  getChatSessions(): ChatSession[] {
    return this._chatSessions.sort((a, b) => b.updatedAt.getTime() - a.updatedAt.getTime());
  }

  // 保存聊天会话
  async saveChatSession(session: ChatSession): Promise<void> {
    const index = this._chatSessions.findIndex(s => s.id === session.id);
    if (index !== -1) {
      this._chatSessions[index] = session;
    } else {
      this._chatSessions.unshift(session);
    }
    await this.saveChatSessions();
  }

  // 删除聊天会话
  async deleteChatSession(sessionId: string): Promise<void> {
    this._chatSessions = this._chatSessions.filter(s => s.id !== sessionId);
    await this.saveChatSessions();
  }

  // 保存聊天会话到存储
  private async saveChatSessions(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      const sessionsData: SessionData[] = this._chatSessions.map((s: ChatSession): SessionData => {
        const msgData: MessageData[] = s.messages.map((m: ChatMessage): MessageData => {
          return {
            id: m.id,
            role: m.role,
            content: m.content,
            timestamp: m.timestamp.getTime(),
            status: m.status
          };
        });
        return {
          id: s.id,
          title: s.title,
          messages: msgData,
          persona: s.persona,
          createdAt: s.createdAt.getTime(),
          updatedAt: s.updatedAt.getTime()
        };
      });
      await this.dataPreferences.put(this.CHAT_SESSIONS_KEY, JSON.stringify(sessionsData));
      await this.dataPreferences.flush();
    } catch (error) {
      console.error('Save chat sessions error:', JSON.stringify(error));
    }
  }

  // 加载聊天会话
  private async loadChatSessions(): Promise<void> {
    if (!this.dataPreferences) return;
    try {
      const sessionsJson = await this.dataPreferences.get(this.CHAT_SESSIONS_KEY, '[]') as string;
      const sessionsData = JSON.parse(sessionsJson) as SessionData[];
      this._chatSessions = sessionsData.map((s: SessionData): ChatSession => {
        const messages: ChatMessage[] = s.messages.map((m: MessageData): ChatMessage => {
          return new ChatMessage(
            m.role as ChatMessageRole,
            m.content,
            m.id,
            new Date(m.timestamp),
            m.status as ChatMessageStatus
          );
        });
        const session: ChatSession = {
          id: s.id,
          title: s.title,
          messages: messages,
          persona: s.persona as AIPersonaType,
          createdAt: new Date(s.createdAt),
          updatedAt: new Date(s.updatedAt)
        };
        return session;
      });
    } catch (error) {
      console.error('Load chat sessions error:', JSON.stringify(error));
      this._chatSessions = [];
    }
  }

  // ========== 示例数据相关 ==========

  // 示例公司列表（用于识别示例数据）
  private readonly sampleCompanies: string[] = ['字节跳动', '招商银行', '麦肯锡', '新东方', '宝洁', '蔚来汽车', '腾讯', '阿里巴巴', '美团', '京东', '网易'];

  // 加载示例数据
  async loadSampleData(): Promise<void> {
    const now = new Date();

    // 生成示例职位（时间分布在前后15天内）
    const sampleJobs: Job[] = [
      // 1. 互联网/科技 - 面试中（12天前投递）
      new Job(
        '字节跳动',
        '产品经理',
        '30-50K·16薪',
        undefined,
        JobStatus.INTERVIEWING,
        [],
        new Date(now.getTime() - 12 * 24 * 60 * 60 * 1000),
        '北京·海淀区',
        '负责抖音电商产品线，3-5年产品经验，熟悉电商业务流程',
        'HR态度很好，流程约3轮面试',
        '张经理',
        'hr@bytedance.com'
      ),

      // 2. 金融/银行 - 已投递（3天前投递）
      new Job(
        '招商银行',
        '数据分析师',
        '25-40K',
        undefined,
        JobStatus.APPLIED,
        [],
        new Date(now.getTime() - 3 * 24 * 60 * 60 * 1000),
        '深圳·福田区',
        '金融数据建模与风控分析，需要SQL和Python技能',
        '需要CFA或FRM证书优先'
      ),

      // 3. 咨询 - 意向
      new Job(
        '麦肯锡',
        '咨询顾问',
        '50-80K',
        undefined,
        JobStatus.WISHLIST,
        [],
        undefined,
        '上海·陆家嘴',
        '战略咨询项目，需要MBA背景或顶尖院校本科',
        '内推渠道，下周投递简历'
      ),

      // 4. 教育 - 已获Offer（14天前投递）
      new Job(
        '新东方',
        '英语培训师',
        '15-25K',
        undefined,
        JobStatus.OFFER,
        [],
        new Date(now.getTime() - 14 * 24 * 60 * 60 * 1000),
        '广州·天河区',
        '成人英语口语培训，需要英语专业八级或雅思7.5+',
        'Offer已发，正在考虑中，需要一周内答复'
      ),

      // 5. 市场营销 - 被拒（10天前投递）
      new Job(
        '宝洁',
        '品牌经理',
        '35-50K',
        undefined,
        JobStatus.REJECTED,
        [],
        new Date(now.getTime() - 10 * 24 * 60 * 60 * 1000),
        '广州·天河区',
        '日化品牌营销策划，需要3年以上品牌管理经验',
        '终面后被拒，反馈说行业经验不足，下次可以多准备案例'
      ),

      // 6. 设计/汽车 - 面试中（8天前投递）
      new Job(
        '蔚来汽车',
        'UI/UX设计师',
        '25-40K',
        undefined,
        JobStatus.INTERVIEWING,
        [],
        new Date(now.getTime() - 8 * 24 * 60 * 60 * 1000),
        '上海·嘉定区',
        '车载交互界面设计，需要熟悉Figma和车载HMI设计规范',
        '已完成作品集评审，等待设计主管面试'
      )
    ];

    // ===== 归档数据示例 =====
    const archivedJobs: Job[] = [
      // 7. 腾讯 - 已归档（Offer）
      new Job(
        '腾讯',
        '后端开发工程师',
        '35-55K·16薪',
        undefined,
        JobStatus.OFFER,
        [],
        new Date(now.getTime() - 90 * 24 * 60 * 60 * 1000),
        '深圳·南山区',
        '负责微信支付后台开发，需要Java/Go经验，熟悉分布式系统',
        '已接受Offer并入职，归档留作记录'
      ),

      // 8. 阿里巴巴 - 已归档（被拒）
      new Job(
        '阿里巴巴',
        '算法工程师',
        '40-70K',
        undefined,
        JobStatus.REJECTED,
        [],
        new Date(now.getTime() - 120 * 24 * 60 * 60 * 1000),
        '杭州·余杭区',
        '推荐算法优化，需要机器学习和深度学习经验',
        '三轮面试后被拒，技术深度不够，需要继续学习'
      ),

      // 9. 美团 - 已归档（Offer）
      new Job(
        '美团',
        '产品运营',
        '20-35K',
        undefined,
        JobStatus.OFFER,
        [],
        new Date(now.getTime() - 150 * 24 * 60 * 60 * 1000),
        '北京·朝阳区',
        '外卖业务运营，负责用户增长和活动策划',
        '拿到Offer但最终选择了其他公司'
      ),

      // 10. 京东 - 已归档（被拒）
      new Job(
        '京东',
        '供应链管理',
        '25-40K',
        undefined,
        JobStatus.REJECTED,
        [],
        new Date(now.getTime() - 180 * 24 * 60 * 60 * 1000),
        '北京·亦庄',
        '物流供应链优化，需要供应链管理经验',
        '一面后被拒，专业背景不匹配'
      ),

      // 11. 网易 - 已归档（Offer）
      new Job(
        '网易',
        '游戏策划',
        '28-45K',
        undefined,
        JobStatus.OFFER,
        [],
        new Date(now.getTime() - 200 * 24 * 60 * 60 * 1000),
        '广州·天河区',
        '手游系统策划，需要游戏行业经验和数值设计能力',
        '收到Offer，但薪资未达预期，最终放弃'
      )
    ];

    // 设置归档数据的时间戳和归档状态
    for (const job of archivedJobs) {
      job.isArchived = true;
      job.statusUpdatedAt = new Date(job.applicationDate!.getTime() + 15 * 24 * 60 * 60 * 1000);
      job.createdAt = job.applicationDate!;
    }

    // 添加示例职位（包括归档数据）
    for (const job of sampleJobs) {
      this._jobs.push(job);
    }
    for (const job of archivedJobs) {
      this._jobs.push(job);
    }

    // 为字节跳动添加面试（一面已完成在5天前，二面在3天后）
    const bytedanceJob = this._jobs.find(j => j.companyName === '字节跳动');
    if (bytedanceJob) {
      // 已完成的一面（5天前）
      const interview1 = new Interview(
        bytedanceJob.id,
        bytedanceJob.companyName,
        bytedanceJob.position,
        new Date(now.getTime() - 5 * 24 * 60 * 60 * 1000),
        '14:00',
        '15:00',
        '视频面试 - 飞书会议',
        InterviewType.VIDEO,
        '一面（产品思维）',
        '聊了产品方法论和过往项目经验，面试官是产品总监'
      );
      interview1.status = InterviewStatus.COMPLETED;
      interview1.result = InterviewResult.SUCCESS;
      interview1.feedback = '整体表现不错，逻辑清晰，等待二面通知';
      bytedanceJob.interviews.push(interview1);

      // 即将到来的二面（3天后）
      const interview2 = new Interview(
        bytedanceJob.id,
        bytedanceJob.companyName,
        bytedanceJob.position,
        new Date(now.getTime() + 3 * 24 * 60 * 60 * 1000),
        '10:00',
        '11:30',
        '北京字节跳动总部 - 方恒时尚中心B座',
        InterviewType.ONSITE,
        '二面（业务面）',
        '需要准备产品案例分析，可能会有白板设计环节'
      );
      bytedanceJob.interviews.push(interview2);
    }

    // 为蔚来汽车添加面试（7天后）
    const nioJob = this._jobs.find(j => j.companyName === '蔚来汽车');
    if (nioJob) {
      const interview = new Interview(
        nioJob.id,
        nioJob.companyName,
        nioJob.position,
        new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000),
        '15:00',
        '16:00',
        '腾讯会议 - 会议号稍后发送',
        InterviewType.VIDEO,
        '设计主管面',
        '准备作品集讲解PPT，重点展示车载UI相关项目'
      );
      nioJob.interviews.push(interview);
    }

    // 为宝洁添加已完成的面试（6天前）
    const pgJob = this._jobs.find(j => j.companyName === '宝洁');
    if (pgJob) {
      const interview = new Interview(
        pgJob.id,
        pgJob.companyName,
        pgJob.position,
        new Date(now.getTime() - 6 * 24 * 60 * 60 * 1000),
        '14:00',
        '15:30',
        '广州宝洁总部 - 珠江新城',
        InterviewType.ONSITE,
        '终面（VP面）',
        '与VP聊了品牌战略和职业规划'
      );
      interview.status = InterviewStatus.COMPLETED;
      interview.result = InterviewResult.FAILURE;
      interview.feedback = '行业经验不足，建议先积累快消行业经验';
      pgJob.interviews.push(interview);
    }

    // 为招商银行添加即将到来的面试（10天后）
    const cmbJob = this._jobs.find(j => j.companyName === '招商银行');
    if (cmbJob) {
      const interview = new Interview(
        cmbJob.id,
        cmbJob.companyName,
        cmbJob.position,
        new Date(now.getTime() + 10 * 24 * 60 * 60 * 1000),
        '09:30',
        '10:30',
        '深圳招商银行大厦',
        InterviewType.ONSITE,
        '一面（技术面）',
        '准备SQL和Python相关的技术问题'
      );
      cmbJob.interviews.push(interview);
    }

    // 为新东方添加已完成的面试（2天前）
    const xdfJob = this._jobs.find(j => j.companyName === '新东方');
    if (xdfJob) {
      const interview = new Interview(
        xdfJob.id,
        xdfJob.companyName,
        xdfJob.position,
        new Date(now.getTime() - 2 * 24 * 60 * 60 * 1000),
        '11:00',
        '12:00',
        '广州新东方学校 - 天河校区',
        InterviewType.ONSITE,
        'HR终面',
        '谈薪资和入职时间'
      );
      interview.status = InterviewStatus.COMPLETED;
      interview.result = InterviewResult.SUCCESS;
      interview.feedback = '面试顺利，已发放Offer';
      xdfJob.interviews.push(interview);
    }

    await this.saveJobs();
  }

  // 检查是否有示例数据
  hasSampleData(): boolean {
    return this._jobs.some(j => this.sampleCompanies.includes(j.companyName));
  }

  // 清除示例数据
  async clearSampleData(): Promise<void> {
    // 清除示例职位（面试数据包含在职位中，会一起被清除）
    this._jobs = this._jobs.filter(j => !this.sampleCompanies.includes(j.companyName));
    await this.saveJobs();
  }

  // 检查是否有任何数据
  hasAnyData(): boolean {
    return this._jobs.length > 0;
  }
}

// 会话数据接口（用于序列化）
interface SessionData {
  id: string;
  title: string;
  messages: MessageData[];
  persona: string;
  createdAt: number;
  updatedAt: number;
}

interface MessageData {
  id: string;
  role: string;
  content: string;
  timestamp: number;
  status: string;
}

// 用于saveChatSessions的序列化接口
interface SessionSaveData {
  id: string;
  title: string;
  messages: MessageSaveData[];
  persona: AIPersonaType;
  createdAt: number;
  updatedAt: number;
}

interface MessageSaveData {
  id: string;
  role: ChatMessageRole;
  content: string;
  timestamp: number;
  status: ChatMessageStatus;
}

// 用于loadChatSessions的返回接口
interface ChatSessionData {
  id: string;
  title: string;
  messages: ChatMessage[];
  persona: AIPersonaType;
  createdAt: Date;
  updatedAt: Date;
}

// 职位统计接口
export interface JobStats {
  total: number;
  byStatus: Map<JobStatus, number>;
  interviewCount: number;
  offerCount: number;
  interviewRate: number;
  offerRate: number;
}

interface ExportSettings {
  userName: string;
  userTitle: string;
  selectedPersona: AIPersonaType;
}

interface ExportChatMessage {
  id: string;
  role: ChatMessageRole;
  content: string;
  timestamp: string;
  status: ChatMessageStatus;
}

interface ExportChatSession {
  id: string;
  title: string;
  persona: AIPersonaType;
  createdAt: string;
  updatedAt: string;
  messages: ExportChatMessage[];
}

interface ExportMBTIResult {
  id: string;
  type: string;
  testDate: string;
  scores: MBTIScores;
}

interface ExportData {
  version: string;
  exportDate: string;
  jobs: Object[];
  interviews: Object[];
  resumes: Object[];
  chatSessions: ExportChatSession[];
  mbtiResults: ExportMBTIResult[];
  settings?: ExportSettings;
}

interface UserProfileResponse {
  user_id: number;
  anonymous_id?: string;
  phone?: string;
  phone_verified?: boolean;
  nickname?: string;
  avatar_url?: string;
  email?: string;
  job_intention?: string;
  job_intention_detail?: JobIntentionDetail | null;
  ai_consent?: boolean;
  ai_consent_date?: string | null;
  is_pro?: boolean;
  pro_type?: string;
  pro_expire_at?: string;
  created_at?: string;
}

interface SyncUserProfilePayload {
  nickname?: string;
  job_intention?: string;
  email?: string;
  job_intention_detail: JobIntentionDetail | null;
}

interface AuthProfilePayload {
  nickname: string;
  email: string;
}

interface AIConsentPayload {
  ai_consent: boolean;
  ai_consent_date: string | null;
}

// MBTI结果数据接口（用于反序列化）
interface MBTIResultData {
  id: string;
  type: string;
  testDate: string | number;
  scores: MBTIScores;
}

// MBTI结果保存数据类（用于序列化）
class MBTIResultSaveData {
  id: string = '';
  type: string = '';
  testDate: number = 0;
  scores: MBTIScores = new MBTIScores();
}

// 导出单例
export const dataManager = DataManager.getInstance();
