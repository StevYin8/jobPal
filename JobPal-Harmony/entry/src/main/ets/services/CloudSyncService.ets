import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { dataManager } from './DataManager';

export enum SyncStatus {
  IDLE = 'idle',
  SYNCING = 'syncing',
  SUCCESS = 'success',
  ERROR = 'error'
}

export class CloudSyncService {
  private static instance: CloudSyncService;
  private context: common.UIAbilityContext | null = null;
  private syncPrefs: preferences.Preferences | null = null;

  private readonly API_BASE = 'http://120.55.96.42:8000/api';
  private readonly LAST_SYNC_KEY = 'lastSyncTime';
  private readonly SYNC_TOKEN_KEY = 'syncToken';

  private _syncStatus: SyncStatus = SyncStatus.IDLE;
  private _lastSyncTime: Date | null = null;
  private _isSyncing: boolean = false;
  private _listeners: Array<(status: SyncStatus) => void> = [];

  private constructor() {}

  static getInstance(): CloudSyncService {
    if (!CloudSyncService.instance) {
      CloudSyncService.instance = new CloudSyncService();
    }
    return CloudSyncService.instance;
  }

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    try {
      this.syncPrefs = await preferences.getPreferences(context, 'cloud_sync');
      await this.loadSyncState();
    } catch (error) {
      console.error('CloudSyncService initialize error:', JSON.stringify(error));
    }
  }

  private async loadSyncState(): Promise<void> {
    if (!this.syncPrefs) return;
    try {
      const lastSyncTimestamp = await this.syncPrefs.get(this.LAST_SYNC_KEY, 0) as number;
      if (lastSyncTimestamp > 0) {
        this._lastSyncTime = new Date(lastSyncTimestamp);
      }
    } catch (error) {
      console.error('Load sync state error:', JSON.stringify(error));
    }
  }

  get syncStatus(): SyncStatus {
    return this._syncStatus;
  }

  get lastSyncTime(): Date | null {
    return this._lastSyncTime;
  }

  get isSyncing(): boolean {
    return this._isSyncing;
  }

  addListener(callback: (status: SyncStatus) => void): void {
    this._listeners.push(callback);
  }

  removeListener(callback: (status: SyncStatus) => void): void {
    const index = this._listeners.indexOf(callback);
    if (index > -1) {
      this._listeners.splice(index, 1);
    }
  }

  private notifyListeners(): void {
    this._listeners.forEach(listener => {
      listener(this._syncStatus);
    });
  }

  private updateStatus(status: SyncStatus): void {
    this._syncStatus = status;
    this.notifyListeners();
  }

  /**
   * 同步所有数据到云端
   */
  async syncToCloud(): Promise<boolean> {
    if (this._isSyncing) {
      console.info('Sync already in progress');
      return false;
    }

    this._isSyncing = true;
    this.updateStatus(SyncStatus.SYNCING);

    try {
      // 获取本地数据
      const syncData = this.collectLocalData();

      // 上传到云端
      const success = await this.uploadData(syncData);

      if (success) {
        this._lastSyncTime = new Date();
        if (this.syncPrefs) {
          await this.syncPrefs.put(this.LAST_SYNC_KEY, this._lastSyncTime.getTime());
          await this.syncPrefs.flush();
        }
        this.updateStatus(SyncStatus.SUCCESS);
        return true;
      } else {
        this.updateStatus(SyncStatus.ERROR);
        return false;
      }
    } catch (error) {
      console.error('Sync to cloud error:', JSON.stringify(error));
      this.updateStatus(SyncStatus.ERROR);
      return false;
    } finally {
      this._isSyncing = false;
    }
  }

  /**
   * 从云端同步数据到本地
   */
  async syncFromCloud(): Promise<boolean> {
    if (this._isSyncing) {
      console.info('Sync already in progress');
      return false;
    }

    this._isSyncing = true;
    this.updateStatus(SyncStatus.SYNCING);

    try {
      // 从云端下载数据
      const cloudData = await this.downloadData();

      if (cloudData) {
        // 合并到本地
        await this.mergeCloudData(cloudData);

        this._lastSyncTime = new Date();
        if (this.syncPrefs) {
          await this.syncPrefs.put(this.LAST_SYNC_KEY, this._lastSyncTime.getTime());
          await this.syncPrefs.flush();
        }
        this.updateStatus(SyncStatus.SUCCESS);
        return true;
      } else {
        this.updateStatus(SyncStatus.ERROR);
        return false;
      }
    } catch (error) {
      console.error('Sync from cloud error:', JSON.stringify(error));
      this.updateStatus(SyncStatus.ERROR);
      return false;
    } finally {
      this._isSyncing = false;
    }
  }

  /**
   * 双向同步
   */
  async sync(): Promise<boolean> {
    if (this._isSyncing) {
      return false;
    }

    this._isSyncing = true;
    this.updateStatus(SyncStatus.SYNCING);

    try {
      // 1. 先从云端拉取最新数据
      const cloudData = await this.downloadData();
      if (cloudData) {
        await this.mergeCloudData(cloudData);
      }

      // 2. 再上传本地数据
      const localData = this.collectLocalData();
      const success = await this.uploadData(localData);

      if (success) {
        this._lastSyncTime = new Date();
        if (this.syncPrefs) {
          await this.syncPrefs.put(this.LAST_SYNC_KEY, this._lastSyncTime.getTime());
          await this.syncPrefs.flush();
        }
        this.updateStatus(SyncStatus.SUCCESS);
        return true;
      } else {
        this.updateStatus(SyncStatus.ERROR);
        return false;
      }
    } catch (error) {
      console.error('Sync error:', JSON.stringify(error));
      this.updateStatus(SyncStatus.ERROR);
      return false;
    } finally {
      this._isSyncing = false;
    }
  }

  private collectLocalData(): SyncData {
    return {
      jobs: dataManager.getJobs().map(j => j.toJSON()),
      resumes: dataManager.getResumes().map(r => r.toJSON()),
      mbtiResults: dataManager.getMBTIResults().map(m => m.toJSON()),
      savedJobIds: dataManager.savedJobIds,
      settings: {
        userName: dataManager.userName,
        userTitle: dataManager.userTitle,
        selectedPersona: dataManager.selectedPersona,
        isPro: dataManager.isPro
      },
      syncTime: new Date().toISOString()
    };
  }

  private async uploadData(data: SyncData): Promise<boolean> {
    try {
      const token = await this.getAuthToken();
      if (!token) {
        console.error('No auth token for sync');
        return false;
      }

      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/sync/upload`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${token}`
          },
          extraData: JSON.stringify(data),
          connectTimeout: 30000,
          readTimeout: 60000
        }
      );

      httpRequest.destroy();
      return response.responseCode === 200;
    } catch (error) {
      console.error('Upload data error:', JSON.stringify(error));
      return false;
    }
  }

  private async downloadData(): Promise<SyncData | null> {
    try {
      const token = await this.getAuthToken();
      if (!token) {
        console.error('No auth token for sync');
        return null;
      }

      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/sync/download`,
        {
          method: http.RequestMethod.GET,
          header: {
            'Authorization': `Bearer ${token}`
          },
          connectTimeout: 30000,
          readTimeout: 60000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        return JSON.parse(response.result as string) as SyncData;
      }
      return null;
    } catch (error) {
      console.error('Download data error:', JSON.stringify(error));
      return null;
    }
  }

  private async mergeCloudData(cloudData: SyncData): Promise<void> {
    // TODO: 实现智能合并逻辑
    // 目前简单地用云端数据覆盖本地（如果云端数据更新）
    console.info('Merging cloud data...');

    // 合并职位数据
    if (cloudData.jobs && cloudData.jobs.length > 0) {
      // 根据updatedAt时间戳决定是否更新
      // 这里需要更复杂的合并逻辑
    }

    // 合并简历数据
    if (cloudData.resumes && cloudData.resumes.length > 0) {
      // 合并简历
    }

    // 合并MBTI结果
    if (cloudData.mbtiResults && cloudData.mbtiResults.length > 0) {
      // 合并MBTI
    }
  }

  private async getAuthToken(): Promise<string | null> {
    if (!this.syncPrefs) return null;
    try {
      const context = getContext() as common.UIAbilityContext;
      const authPrefs = await preferences.getPreferences(context, 'auth_settings');
      return await authPrefs.get('token', '') as string || null;
    } catch (error) {
      return null;
    }
  }

  getLastSyncTimeString(): string {
    if (!this._lastSyncTime) {
      return '从未同步';
    }

    const now = new Date();
    const diff = now.getTime() - this._lastSyncTime.getTime();

    if (diff < 60000) {
      return '刚刚同步';
    } else if (diff < 3600000) {
      return `${Math.floor(diff / 60000)}分钟前同步`;
    } else if (diff < 86400000) {
      return `${Math.floor(diff / 3600000)}小时前同步`;
    } else {
      return `${Math.floor(diff / 86400000)}天前同步`;
    }
  }
}

interface SyncData {
  jobs: Record<string, Object>[];
  resumes: Record<string, Object>[];
  mbtiResults: Record<string, Object>[];
  savedJobIds: string[];
  settings: {
    userName: string;
    userTitle: string;
    selectedPersona: string;
    isPro: boolean;
  };
  syncTime: string;
}

export const cloudSyncService = CloudSyncService.getInstance();
