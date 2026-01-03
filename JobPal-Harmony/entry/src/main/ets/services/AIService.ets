import { http } from '@kit.NetworkKit';
import { ChatHistoryItem, AIUsageInfo, AIPersonaType, AIPersonaTypeUtil } from '../models/ChatMessage';
import { dataManager } from './DataManager';
import { Job } from '../models/Job';
import { Resume } from '../models/Resume';

// API配置 - 与iOS版本保持一致
const API_BASE_URL = 'http://120.55.96.42:8000/api';

// JD匹配模式
export enum JDMatchMode {
  FULL = 'full',     // 完整JD文本匹配
  URL = 'url',       // 通过URL获取JD
  INFER = 'infer'    // 根据基本信息推断匹配
}

// 上下文摘要相关接口
interface RecentJobInfo {
  companyName: string;
  position: string;
  status: string;
  lastInterviewDate?: string;
}

interface ResumeInfo {
  name: string;
  lastUpdated: string;
  content?: string;
}

interface ContextSummary {
  totalJobs: number;
  jobsByStatus: Record<string, number>;
  recentJobs: RecentJobInfo[];
  defaultResume?: ResumeInfo;
  upcomingInterviews: ESObject[];
}

// AI服务类
export class AIService {
  private static instance: AIService;

  private constructor() {
  }

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService();
    }
    return AIService.instance;
  }

  // 构建上下文摘要（类似iOS版本）
  buildContextSummary(): string | undefined {
    try {
      const jobs = dataManager.getJobs();
      const resumes = dataManager.getResumes();
      
      if (jobs.length === 0 && resumes.length === 0) {
        return undefined;
      }
      
      // 统计各状态职位数量
      const statusCounts: Record<string, number> = {};
      jobs.forEach(job => {
        const status = job.status || 'wishlist';
        statusCounts[status] = (statusCounts[status] || 0) + 1;
      });
      
      // 获取最近的5个职位
      const recentJobs: RecentJobInfo[] = jobs
        .sort((a: Job, b: Job) => (b.createdAt?.getTime() || 0) - (a.createdAt?.getTime() || 0))
        .slice(0, 5)
        .map((job: Job): RecentJobInfo => {
          const jobInfo: RecentJobInfo = {
            companyName: job.companyName,
            position: job.position,
            status: job.status,
            lastInterviewDate: job.interviews && job.interviews.length > 0 
              ? this.formatDate(job.interviews[job.interviews.length - 1].date)
              : undefined
          };
          return jobInfo;
        });
      
      // 获取默认简历
      const defaultResume: Resume | undefined = resumes.find((r: Resume) => r.isDefault) || resumes[0];
      const resumeInfo: ResumeInfo | undefined = defaultResume ? {
        name: defaultResume.name,
        lastUpdated: this.formatDate(defaultResume.lastUpdated),
        // 注意：鸿蒙版本暂不提取PDF内容，只提供基本信息
        content: undefined
      } : undefined;
      
      const context: ContextSummary = {
        totalJobs: jobs.length,
        jobsByStatus: statusCounts,
        recentJobs: recentJobs,
        defaultResume: resumeInfo,
        upcomingInterviews: [] as ESObject[] // 暂时为空，后续可以添加
      };
      
      return JSON.stringify(context);
    } catch (error) {
      console.error('Build context summary error:', JSON.stringify(error));
      return undefined;
    }
  }
  
  private formatDate(date: Date): string {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  // 发送聊天消息
  async sendMessage(
    message: string,
    sceneType: string = 'general',
    history: ChatHistoryItem[] = [],
    onStream?: (chunk: string) => void
  ): Promise<string> {
    const persona = dataManager.selectedPersona;
    const userId = this.getUserId();
    
    // 构建上下文摘要
    const contextSummary = this.buildContextSummary();

    // 构建请求体，使用 snake_case 与后端匹配
    const historyData: HistoryItem[] = history.map((h: ChatHistoryItem): HistoryItem => {
      const item: HistoryItem = { role: h.role, content: h.content };
      return item;
    });
    const requestBody: ChatRequestBody = {
      user_id: userId,
      is_pro: dataManager.isPro,
      scene_type: sceneType,
      message: message,
      context_summary: contextSummary,
      history: historyData,
      persona: persona,
      persona_prompt: AIPersonaTypeUtil.getSystemPrompt(persona)
    };

    // 每次请求创建新的 HttpRequest 对象，避免复用导致请求挂起
    const httpRequest = http.createHttp();

    try {
      console.info('AIService sendMessage: starting request to ' + `${API_BASE_URL}/ai/chat`);
      console.info('AIService sendMessage: requestBody=' + JSON.stringify(requestBody).substring(0, 500));

      // 使用流式请求，添加超时设置
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/chat`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
            'X-User-Id': userId
          },
          extraData: JSON.stringify(requestBody),
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 30000,
          readTimeout: 120000
        }
      );

      console.info('AIService sendMessage: response code=' + response.responseCode);

      if (response.responseCode === 200) {
        const result = response.result as string;
        console.info('AIService sendMessage: response length=' + result.length);
        console.info('AIService sendMessage: response preview=' + result.substring(0, 500));
        // 处理SSE格式的响应
        const parsedContent = this.parseSSEResponse(result, onStream);
        console.info('AIService sendMessage: returning parsed content, length=' + parsedContent.length);
        httpRequest.destroy();
        return parsedContent;
      } else {
        console.error('AIService sendMessage: request failed with code=' + response.responseCode);
        httpRequest.destroy();
        throw new Error(`请求失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('AI Service error:', JSON.stringify(error));
      httpRequest.destroy();
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 解析SSE响应
  // 后端格式: "event: message\ndata: {...}\n\n"
  private parseSSEResponse(data: string, onStream?: (chunk: string) => void): string {
    let fullContent: string = '';
    const lines: string[] = data.split(/\r?\n/);

    console.info('AIService parseSSEResponse: total lines=' + lines.length);

    for (const line of lines) {
      // 跳过 event: 行和空行
      if (line.startsWith('event:') || line.trim() === '') {
        continue;
      }

      // 处理 SSE 格式: "data: {...}" 或 "data: [DONE]"
      if (line.startsWith('data:')) {
        const jsonStr: string = line.substring(5).trim();
        if (jsonStr === '[DONE]' || jsonStr === '') {
          continue;
        }
        try {
          const parsed: Record<string, Object> = JSON.parse(jsonStr) as Record<string, Object>;
          // 检查是否有错误
          if (parsed.error) {
            const errorObj: Record<string, string> = parsed.error as Record<string, string>;
            console.error('AI response error:', errorObj.message || JSON.stringify(errorObj));
            continue;
          }
          const content: string = this.extractContentFromParsed(parsed);
          if (content && content.length > 0) {
            fullContent += content;
            if (onStream) {
              onStream(content);
            }
          }
          // 检查是否完成（在提取内容之后）
          if (parsed.done === true) {
            console.info('AIService parseSSEResponse: done received, fullContent length=' + fullContent.length);
            break;
          }
        } catch (e) {
          console.error('AIService parseSSEResponse: JSON parse error for line:', line);
        }
      }
    }

    if (fullContent.length > 0) {
      console.info('AIService parseSSEResponse: final content length=' + fullContent.length);
      return fullContent;
    }

    try {
      const parsed: Record<string, Object> = JSON.parse(data) as Record<string, Object>;
      const content: string = this.extractContentFromParsed(parsed);
      if (content && content.length > 0) {
        return content;
      }
    } catch (_e) {
    }

    return (data ?? '').trim();
  }

  private extractContentFromParsed(parsed: Record<string, Object>): string {
    const direct: string = (parsed.content ?? parsed.text ?? parsed.message ?? parsed.answer) as string;
    if (typeof direct === 'string' && direct.length > 0) {
      return direct;
    }

    const choices: Array<Record<string, Object>> = parsed.choices as Array<Record<string, Object>>;
    if (Array.isArray(choices) && choices.length > 0) {
      const first: Record<string, Object> = choices[0] as Record<string, Object>;
      const delta: Record<string, Object> = first.delta as Record<string, Object>;
      const deltaContent: string = (delta?.content ?? delta?.text) as string;
      if (typeof deltaContent === 'string' && deltaContent.length > 0) {
        return deltaContent;
      }
      const msg: Record<string, Object> = first.message as Record<string, Object>;
      const msgContent: string = (msg?.content ?? msg?.text) as string;
      if (typeof msgContent === 'string' && msgContent.length > 0) {
        return msgContent;
      }
    }

    const dataObj: Record<string, Object> = parsed.data as Record<string, Object>;
    const dataContent: string = (dataObj?.content ?? dataObj?.text ?? dataObj?.message) as string;
    if (typeof dataContent === 'string' && dataContent.length > 0) {
      return dataContent;
    }

    return '';
  }

  // 解析职位描述
  async parseJobDescription(
    jdText?: string,
    jdUrl?: string,
    source?: string
  ): Promise<ParsedJobInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/jd/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          extraData: JSON.stringify({
            jd_text: jdText,
            jd_url: jdUrl,
            source: source
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        const data = result.data as Record<string, Object>;
        return {
          companyName: data.company_name as string,
          position: data.job_title as string,
          salary: data.salary_range as string,
          location: data.location as string,
          description: data.raw_text_cleaned as string,
          requirements: data.requirements as string[],
          benefits: data.tags as string[],
          sourceUrl: data.source_url as string,
          parsedSuccess: data.parsed_success as boolean
        };
      } else {
        throw new Error(`解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    } finally {
      httpRequest.destroy();
    }
  }

  // 职位匹配分析（支持多种模式）
  async matchJobWithResume(
    resumeText: string,
    jdText?: string,
    jdUrl?: string,
    jobTitle?: string,
    companyName?: string,
    location?: string,
    salary?: string,
    matchMode: string = 'full',
    outputLanguage: string = 'zh'
  ): Promise<MatchResult> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/jd/match`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          extraData: JSON.stringify({
            resume_text: resumeText,
            jd_text: jdText,
            jd_url: jdUrl,
            job_title: jobTitle,
            company_name: companyName,
            location: location,
            salary: salary,
            match_mode: matchMode,
            output_language: outputLanguage
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        const data = result.data as Record<string, Object>;
        return {
          score: data.score as number,
          level: data.level as string,
          highlights: data.highlights as string[],
          gaps: data.gaps as string[],
          suggestionsForResume: data.suggestions_for_resume as string[],
          suggestionsForDecision: data.suggestions_for_decision as string,
          summary: data.summary as string
        };
      } else {
        throw new Error(`匹配分析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Match JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    } finally {
      httpRequest.destroy();
    }
  }

  // 获取AI使用情况
  async getUsageInfo(): Promise<AIUsageInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/chat/usage`,
        {
          method: http.RequestMethod.GET,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          callsUsed: result.calls_used as number ?? 0,
          callsLimit: result.calls_limit as number ?? 100,
          callsRemaining: result.calls_remaining as number ?? 100,
          isPro: result.is_pro as boolean ?? false
        };
      } else {
        throw new Error(`获取使用情况失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Get usage error:', JSON.stringify(error));
      // 返回默认值
      return {
        callsUsed: 0,
        callsLimit: 100,
        callsRemaining: 100,
        isPro: false
      };
    }
  }

  // 获取用户ID（使用持久化的匿名ID）
  private getUserId(): string {
    // 使用 DataManager 中持久化的匿名ID
    const anonymousId = dataManager.anonymousId;
    if (anonymousId && anonymousId.length > 0) {
      return anonymousId;
    }
    // 如果还没有初始化，返回临时ID（不应该发生）
    return 'harmony_temp_' + Date.now().toString();
  }

  // 从URL解析职位信息（使用统一的parseJobDescription接口）
  async parseJobFromURL(url: string, source?: string): Promise<ParsedJobInfo> {
    return this.parseJobDescription(undefined, url, source);
  }

  // 解析面试信息
  async parseInterviewInfo(
    rawText: string,
    relatedJobTitle?: string,
    relatedCompanyName?: string,
    outputLanguage: string = 'zh'
  ): Promise<ParsedInterviewInfo> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/interview/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          extraData: JSON.stringify({
            raw_text: rawText,
            related_job_title: relatedJobTitle,
            related_company_name: relatedCompanyName,
            output_language: outputLanguage
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        const data = result.data as Record<string, Object>;
        return {
          companyName: data.company_name as string,
          jobTitle: data.job_title as string,
          round: data.round as string,
          roundNumber: data.round_number as number,
          interviewType: data.interview_type as string,
          startTime: data.start_time as string,
          endTime: data.end_time as string,
          timezone: data.timezone as string,
          location: data.location as string,
          meetingLink: data.meeting_link as string,
          contactPerson: data.contact_person as string,
          contactPhone: data.contact_phone as string,
          contactEmail: data.contact_email as string,
          notes: data.notes as string,
          parsedSuccess: data.parsed_success as boolean
        };
      } else {
        throw new Error(`面试解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse interview error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    } finally {
      httpRequest.destroy();
    }
  }

  // 优化简历
  async optimizeResume(
    resumeText: string,
    targetJobTitle?: string,
    targetJdText?: string,
    language: string = 'zh',
    tone: string = 'professional'
  ): Promise<OptimizedResume> {
    const userId = this.getUserId();
    const httpRequest = http.createHttp();

    try {
      const response = await httpRequest.request(
        `${API_BASE_URL}/ai/resume/optimize`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-User-Id': userId
          },
          extraData: JSON.stringify({
            resume_text: resumeText,
            target_job_title: targetJobTitle,
            target_jd_text: targetJdText,
            language: language,
            tone: tone
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        const data = result.data as Record<string, Object>;
        const optimizedResume = data.optimized_resume as Record<string, Object>;
        return {
          summary: optimizedResume.summary as string,
          projects: optimizedResume.projects as ProjectItem[],
          skills: optimizedResume.skills as string[],
          rawMarkdown: optimizedResume.raw_markdown as string
        };
      } else {
        throw new Error(`简历优化失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Optimize resume error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    } finally {
      httpRequest.destroy();
    }
  }

  // 销毁资源（保留接口兼容性，但不再需要销毁共享的httpRequest）
  destroy(): void {
    // 每次请求都创建新的httpRequest，无需手动销毁
  }
}

// 解析后的职位信息
export interface ParsedJobInfo {
  companyName?: string;
  position?: string;
  salary?: string;
  location?: string;
  description?: string;
  requirements?: string[];
  benefits?: string[];
  sourceUrl?: string;
  parsedSuccess: boolean;
}

// 解析后的面试信息
export interface ParsedInterviewInfo {
  companyName?: string;
  jobTitle?: string;
  round?: string;
  roundNumber?: number;
  interviewType?: string;
  interviewForm?: string;
  date?: string;
  startTime?: string;
  endTime?: string;
  timezone?: string;
  location?: string;
  onlineUrl?: string;
  meetingLink?: string;
  contactPerson?: string;
  contactPhone?: string;
  contactEmail?: string;
  notes?: string;
  parsedSuccess: boolean;
}

// 优化后的简历
export interface OptimizedResume {
  summary?: string;
  projects?: ProjectItem[];
  skills?: string[];
  rawMarkdown?: string;
}

// 项目条目
export interface ProjectItem {
  title: string;
  content: string;
}

// 匹配结果（对齐iOS版本）
export interface MatchResult {
  score: number;
  level: string;
  highlights: string[];
  gaps: string[];
  suggestionsForResume: string[];
  suggestionsForDecision: string;
  summary?: string;
}

// 请求体接口
interface HistoryItem {
  role: string;
  content: string;
}

interface ChatRequestBody {
  user_id: string;
  is_pro: boolean;
  scene_type: string;
  message: string;
  context_summary?: string;
  history: HistoryItem[];
  persona: AIPersonaType;
  persona_prompt: string;
}

// 导出单例
export const aiService = AIService.getInstance();
