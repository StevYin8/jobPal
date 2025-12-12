import { http } from '@kit.NetworkKit';
import { ChatRequest, ChatHistoryItem, AIUsageInfo, AIPersonaType, AIPersonaTypeUtil } from '../models/ChatMessage';
import { dataManager } from './DataManager';

// API配置 - 与iOS版本保持一致
const API_BASE_URL = 'http://120.55.96.42:8000/api';

// AI服务类
export class AIService {
  private static instance: AIService;
  private httpRequest: http.HttpRequest;

  private constructor() {
    this.httpRequest = http.createHttp();
  }

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService();
    }
    return AIService.instance;
  }

  // 发送聊天消息
  async sendMessage(
    message: string,
    sceneType: string = 'general',
    history: ChatHistoryItem[] = [],
    onStream?: (chunk: string) => void
  ): Promise<string> {
    const persona = dataManager.selectedPersona;
    const userId = await this.getUserId();

    const request: ChatRequest = {
      userId: userId,
      isPro: dataManager.isPro,
      sceneType: sceneType,
      message: message,
      history: history,
      persona: persona,
      personaPrompt: AIPersonaTypeUtil.getSystemPrompt(persona)
    };

    try {
      // 使用流式请求
      const response = await this.httpRequest.request(
        `${API_BASE_URL}/ai/chat`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream'
          },
          extraData: JSON.stringify(request),
          expectDataType: http.HttpDataType.STRING
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as string;
        // 处理SSE格式的响应
        return this.parseSSEResponse(result, onStream);
      } else {
        throw new Error(`请求失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('AI Service error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 解析SSE响应
  private parseSSEResponse(data: string, onStream?: (chunk: string) => void): string {
    let fullContent = '';
    const lines = data.split('\n');

    for (const line of lines) {
      if (line.startsWith('data: ')) {
        const jsonStr = line.substring(6);
        if (jsonStr === '[DONE]') {
          break;
        }
        try {
          const parsed = JSON.parse(jsonStr) as Record<string, Object>;
          const content = parsed.content as string;
          if (content) {
            fullContent += content;
            if (onStream) {
              onStream(content);
            }
          }
        } catch (e) {
          // 忽略解析错误
        }
      }
    }

    return fullContent;
  }

  // 解析职位描述
  async parseJobDescription(jdText: string): Promise<ParsedJobInfo> {
    const userId = await this.getUserId();

    try {
      const response = await this.httpRequest.request(
        `${API_BASE_URL}/ai/jd/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            jd_text: jdText
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return result as ParsedJobInfo;
      } else {
        throw new Error(`解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 职位匹配分析
  async matchJobWithResume(jdText: string, resumeText: string): Promise<MatchResult> {
    const userId = await this.getUserId();

    try {
      const response = await this.httpRequest.request(
        `${API_BASE_URL}/ai/jd/match`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            jd_text: jdText,
            resume_text: resumeText
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          matchScore: (result.match_score ?? result.matchScore ?? 0) as number,
          strengths: (result.strengths ?? []) as string[],
          weaknesses: (result.weaknesses ?? []) as string[],
          suggestions: (result.suggestions ?? []) as string[],
          analysis: (result.analysis ?? '') as string
        };
      } else {
        throw new Error(`匹配分析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Match JD error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 获取AI使用情况
  async getUsageInfo(): Promise<AIUsageInfo> {
    const userId = await this.getUserId();

    try {
      const response = await this.httpRequest.request(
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

  // 获取用户ID（使用设备ID作为匿名用户标识）
  private async getUserId(): Promise<string> {
    // 在实际应用中，这里应该获取真实的用户ID
    // 暂时使用一个固定的测试ID
    return 'harmony_user_' + Date.now().toString();
  }

  // 从URL解析职位信息
  async parseJobFromURL(url: string): Promise<ParsedJobInfo> {
    const userId = await this.getUserId();

    try {
      const response = await this.httpRequest.request(
        `${API_BASE_URL}/ai/jd/parse-url`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            url: url
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          companyName: result.company_name as string ?? result.companyName as string,
          position: result.job_title as string ?? result.position as string,
          salary: result.salary_range as string ?? result.salary as string,
          location: result.location as string,
          description: result.raw_text_cleaned as string ?? result.description as string,
          sourceUrl: url
        };
      } else {
        throw new Error(`URL解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse URL error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 解析面试信息
  async parseInterviewInfo(text: string): Promise<ParsedInterviewInfo> {
    const userId = await this.getUserId();

    try {
      const response = await this.httpRequest.request(
        `${API_BASE_URL}/ai/interview/parse`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            user_id: userId,
            is_pro: dataManager.isPro,
            text: text
          }),
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      if (response.responseCode === 200) {
        const result = response.result as Record<string, Object>;
        return {
          date: result.date as string,
          startTime: result.start_time as string ?? result.startTime as string,
          endTime: result.end_time as string ?? result.endTime as string,
          interviewType: result.interview_type as string ?? result.interviewType as string,
          interviewForm: result.interview_form as string ?? result.interviewForm as string,
          location: result.location as string,
          onlineUrl: result.online_url as string ?? result.onlineUrl as string,
          notes: result.notes as string
        };
      } else {
        throw new Error(`面试解析失败: ${response.responseCode}`);
      }
    } catch (error) {
      console.error('Parse interview error:', JSON.stringify(error));
      throw new Error(error instanceof Error ? error.message : String(error));
    }
  }

  // 销毁资源
  destroy(): void {
    this.httpRequest.destroy();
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
}

// 解析后的面试信息
export interface ParsedInterviewInfo {
  date?: string;
  startTime?: string;
  endTime?: string;
  interviewType?: string;
  interviewForm?: string;
  location?: string;
  onlineUrl?: string;
  notes?: string;
}

// 匹配结果
export interface MatchResult {
  matchScore: number;
  strengths: string[];
  weaknesses: string[];
  suggestions: string[];
  analysis: string;
}

// 导出单例
export const aiService = AIService.getInstance();
