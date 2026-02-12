// 职位列表API服务 - 对应iOS的JobListingService
import { http } from '@kit.NetworkKit';
import { JobListingItem, JobListingDetail, SavedJobItem, JobSearchFilter, JobListResponse } from '../models/JobListing';
import { JobIntention } from '../models/JobIntention';

// API基础地址（同iOS使用的后端）
const API_BASE = 'http://120.55.96.42:8000/api';

// 城市数据
export interface CitiesData {
  hotCities: string[];
  availableCities: string[];
}

// 收藏列表响应
export interface SavedJobsListResult {
  total: number;
  items: SavedJobItem[];
}

class JobListingServiceClass {
  // 获取职位列表
  async fetchJobs(filter: JobSearchFilter, page: number = 1, pageSize: number = 20,
    excludeIds: number[] = [], intention?: JobIntention): Promise<JobListResponse> {
    let queryParams = `page=${page}&page_size=${pageSize}&days=${filter.days}`;

    if (filter.keyword.length > 0) {
      queryParams += `&keyword=${encodeURIComponent(filter.keyword)}`;
    }
    if (filter.city.length > 0) {
      queryParams += `&city=${encodeURIComponent(filter.city)}`;
    }
    if (filter.source.length > 0) {
      queryParams += `&source=${encodeURIComponent(filter.source)}`;
    }
    if (filter.salaryMin > 0) {
      queryParams += `&salary_min=${filter.salaryMin}`;
    }
    if (filter.salaryMax > 0) {
      queryParams += `&salary_max=${filter.salaryMax}`;
    }
    if (filter.isRemote >= 0) {
      queryParams += `&is_remote=${filter.isRemote === 1 ? 'true' : 'false'}`;
    }
    if (excludeIds.length > 0) {
      queryParams += `&exclude_ids=${excludeIds.join(',')}`;
    }

    // 添加用户求职意向参数
    if (intention) {
      if (intention.position.length > 0) {
        queryParams += `&intention_position=${encodeURIComponent(intention.position)}`;
      }
      if (intention.workCities.length > 0) {
        queryParams += `&intention_cities=${encodeURIComponent(intention.workCities.join(','))}`;
      }
      if (intention.salaryRange.min > 0) {
        queryParams += `&intention_salary_min=${intention.salaryRange.min * 1000}`;
      }
      if (intention.salaryRange.max > 0) {
        queryParams += `&intention_salary_max=${intention.salaryRange.max * 1000}`;
      }
    }

    const url = `${API_BASE}/jobs?${queryParams}`;
    const data = await this.httpGet(url);
    return data as JobListResponse;
  }

  // 获取职位详情
  async fetchJobDetail(id: number): Promise<JobListingDetail> {
    const url = `${API_BASE}/jobs/${id}`;
    const data = await this.httpGet(url);
    return JobListingDetail.fromJSON(data as Record<string, Object>);
  }

  // 获取城市列表
  async fetchCities(): Promise<CitiesData> {
    const url = `${API_BASE}/jobs/cities`;
    const data = await this.httpGet(url) as Record<string, Object>;
    return {
      hotCities: (data['hot_cities'] as string[]) || [],
      availableCities: (data['available_cities'] as string[]) || (data['cities'] as string[]) || []
    };
  }

  // 获取来源列表
  async fetchSources(): Promise<string[]> {
    const url = `${API_BASE}/jobs/sources`;
    const data = await this.httpGet(url) as Record<string, Object>;
    return (data['sources'] as string[]) || [];
  }

  // 记录申请点击
  async trackApplyClick(jobId: number): Promise<string> {
    const url = `${API_BASE}/jobs/${jobId}/apply-click`;
    const data = await this.httpPost(url, '') as Record<string, Object>;
    return (data['redirect_url'] as string) || '';
  }

  // 收藏职位
  async saveJob(jobId: number, token: string): Promise<void> {
    const url = `${API_BASE}/saved-jobs/save`;
    await this.httpPost(url, JSON.stringify({ job_id: jobId }), token);
  }

  // 取消收藏
  async unsaveJob(jobId: number, token: string): Promise<void> {
    const url = `${API_BASE}/saved-jobs/unsave`;
    await this.httpPost(url, JSON.stringify({ job_id: jobId }), token);
  }

  // 获取收藏ID列表
  async fetchSavedIds(token: string): Promise<number[]> {
    const url = `${API_BASE}/saved-jobs/ids`;
    const data = await this.httpGet(url, token) as Record<string, Object>;
    return (data['job_ids'] as number[]) || [];
  }

  // 获取收藏列表
  async fetchSavedJobs(token: string, page: number = 1, pageSize: number = 20): Promise<SavedJobsListResult> {
    const url = `${API_BASE}/saved-jobs/list?page=${page}&page_size=${pageSize}`;
    const data = await this.httpGet(url, token) as Record<string, Object>;
    const items = ((data['items'] as Object[]) || []).map((item: Object) => {
      return SavedJobItem.fromJSON(item as Record<string, Object>);
    });
    const result: SavedJobsListResult = {
      total: (data['total'] as number) || 0,
      items: items
    };
    return result;
  }

  // HTTP GET 请求
  private async httpGet(url: string, token?: string): Promise<Object> {
    return new Promise<Object>((resolve, reject) => {
      const httpRequest = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: {
          'Content-Type': 'application/json'
        } as Record<string, string>,
        connectTimeout: 15000,
        readTimeout: 15000
      };

      if (token) {
        (options.header as Record<string, string>)['Authorization'] = `Bearer ${token}`;
      }

      httpRequest.request(url, options, (err, data) => {
        httpRequest.destroy();
        if (err) {
          console.error(`[JobListingService] HTTP GET error: ${url}`, JSON.stringify(err));
          reject(err);
          return;
        }
        if (data.responseCode !== 200) {
          console.error(`[JobListingService] HTTP ${data.responseCode}: ${url}`);
          reject(new Error(`服务器错误: ${data.responseCode}`));
          return;
        }
        try {
          const result = JSON.parse(data.result as string) as Object;
          resolve(result);
        } catch (e) {
          console.error(`[JobListingService] JSON parse error: ${url}`);
          reject(new Error('数据解析失败'));
        }
      });
    });
  }

  // HTTP POST 请求
  private async httpPost(url: string, body: string, token?: string): Promise<Object> {
    return new Promise<Object>((resolve, reject) => {
      const httpRequest = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json'
        } as Record<string, string>,
        extraData: body,
        connectTimeout: 15000,
        readTimeout: 15000
      };

      if (token) {
        (options.header as Record<string, string>)['Authorization'] = `Bearer ${token}`;
      }

      httpRequest.request(url, options, (err, data) => {
        httpRequest.destroy();
        if (err) {
          console.error(`[JobListingService] HTTP POST error: ${url}`, JSON.stringify(err));
          reject(err);
          return;
        }
        if (data.responseCode !== 200) {
          console.error(`[JobListingService] HTTP ${data.responseCode}: ${url}`);
          reject(new Error(`服务器错误: ${data.responseCode}`));
          return;
        }
        try {
          const result = JSON.parse(data.result as string) as Object;
          resolve(result);
        } catch (e) {
          resolve(new Object());
        }
      });
    });
  }
}

export const jobListingService = new JobListingServiceClass();
