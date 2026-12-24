import { common, bundleManager } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { camera, cameraPicker } from '@kit.CameraKit';
import { calendarManager } from '@kit.CalendarKit';
import { image } from '@kit.ImageKit';
import { i18n } from '@kit.LocalizationKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { pdfService } from '@kit.PDFKit';
import { Commerce, Transaction } from '../model/Membership';
import { Archive, calendarFile, createArchive, importPreview, prepareRestore } from '../model/Backup';
import { BACKUP_LIMIT, FILE_LIMIT, LocalFiles, decode, digest, document, encode, exportFile, fileName, gallery,
  newID, readBytes } from '../model/LocalFiles';
import { Action, CustomStage, Event, Interview, Job, Library, Mail, Resume, SharedItem, STAGES, Stage, Workflow,
  applyProjection, classify, copyLibrary, day, deleteJob, eventFor, eventOrder, interviewStart, jobRank, localDay, pad, shiftDay,
  stageFor, timestamp, validDay, validLink, validTime } from '../model/Tracker';
import { Bin, DIMENSIONS, Group, METRICS, activity, cohort, converted, followups, groups, reviewEnd, reviewStart,
  trend } from '../model/Review';

class Route {
  name: string;
  id: string;
  parent: string;

  constructor(name: string = '', id: string = '', parent: string = '') {
    this.name = name;
    this.id = id;
    this.parent = parent;
  }
}

class Choice {
  label: string;
  value: string;

  constructor(label: string, value: string) {
    this.label = label;
    this.value = value;
  }
}

class AgendaItem {
  id: string;
  jobId: string;
  title: string;
  description: string;
  date: string;
  time: string;
  interview: boolean;

  constructor(id: string, jobId: string, title: string, description: string, date: string, time: string, interview: boolean) {
    this.id = id;
    this.jobId = jobId;
    this.title = title;
    this.description = description;
    this.date = date;
    this.time = time;
    this.interview = interview;
  }
}

const TAB_ICONS: string[] = ['home', 'mail', 'stats', 'profile'];
const INTERVIEW_TYPES: string[] = ['video', 'phone', 'onsite', 'ability', 'culture'];
const INTERVIEW_STATES: string[] = ['scheduled', 'completed', 'canceled', 'rescheduled'];
const RESULTS: string[] = ['none', 'pending', 'success', 'failure'];
const SOURCES: string[] = ['manual', 'companyWebsite', 'ats', 'linkedin', 'indeed', 'referral', 'campus', 'other'];

@Entry
@Component
struct Index {
  @StorageLink('systemDark') systemDark: boolean = false;
  @StorageLink('systemLanguage') systemLanguage: string = 'en';
  @StorageLink('trackerNow') trackerNow: number = Date.now();
  @StorageLink('shareUpdated') @Watch('refreshShares') shareUpdated: number = 0;
  @StorageLink('shareFailed') shareFailed: boolean = false;
  @State shared: SharedItem[] = [];
  @State library: Library = new Library();
  @State privacyMode: string = '';
  @State privacyVisible: boolean = true;
  @State readingPolicy: boolean = false;
  @State loaded: boolean = false;
  @State damaged: boolean = false;
  @State onboarded: boolean = false;
  @State language: string = 'system';
  @State appearance: string = 'system';
  @State availableWidth: number = 0;
  @State availableHeight: number = 0;
  @State @Watch('tabChanged') tab: number = 0;
  @State routes: Route[] = [];
  @State jobQuery: string = '';
  @State jobFilter: string = '';
  @State mailQuery: string = '';
  @State mailSearching: boolean = false;
  @State analysisPanel: string = '';
  @State mailFilter: string = 'recruiting';
  @State archiveQuery: string = '';
  @State segment: string = 'progress';
  @State date: string = day();
  @State month: boolean = false;
  @State period: number = 7;
  @State metric: string = 'applied';
  @State dimension: string = 'location';
  @State reportTitle: string = '';
  @State reportIds: string[] = [];
  @State reportInterviews: string[] = [];
  @State formType: string = '';
  @State jdEditing: boolean = false;
  @State optionIndex: number = -1;
  @State optionQuery: string = '';
  private optionBefore: string = '';
  private originalDescription: string = '';
  @State values: string[] = [];
  @State pictures: string[] = [];
  @State resumeDraft: Resume = new Resume();
  @State error: string = '';
  @State busy: boolean = false;
  @State preview: Archive = new Archive();
  @State restoreProfile: boolean = true;
  @State pageImage: image.PixelMap | undefined = undefined;
  @State pageIndex: number = 0;
  @State pageCount: number = 0;
  @State resumeText: string = '';
  @State version: string = '';
  @State menu: boolean = false;
  @State checkingMembership: boolean = false;
  @State pro: boolean = false;
  @State price: string = '';
  @State membershipResult: string = '';
  private commerce: Commerce = new Commerce();
  private stack: Route[][] = [[], [], [], []];
  private settings?: preferences.Preferences;
  private files?: LocalFiles;
  private originalForm: string = '';
  private pendingAssets: string[] = [];
  private documentView?: pdfService.PdfDocument;

  aboutToAppear(): void {
    this.read();
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.version = info.versionName + ' (' + info.versionCode.toString() + ')';
    } catch (error) {
      this.version = '';
    }
  }

  aboutToDisappear(): void {
    this.closePDF();
  }

  private context(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private read(): void {
    this.loaded = false;
    try {
      this.settings = preferences.getPreferencesSync(this.context(), { name: 'jobpal-settings' });
      this.language = this.settings.getSync('language', 'system') as string;
      this.appearance = this.settings.getSync('appearance', 'system') as string;
      this.privacyMode = this.settings.getSync('privacyV2', '') as string;
      if (this.privacyMode !== 'accepted' && this.privacyMode !== 'offline') {
        this.privacyMode = '';
        this.privacyVisible = true;
        return;
      }
      this.privacyVisible = false;
      this.onboarded = this.settings.getSync('onboarded', false) as boolean;
      this.files = new LocalFiles(this.context());
      this.library = this.files.load();
      this.damaged = false;
      this.refreshShares();
      this.files.reclaim(this.library);
    } catch (error) {
      this.damaged = true;
      this.privacyVisible = !this.privacyMode;
    }
    this.loaded = true;
  }

  private refreshShares(_property: string = ''): void {
    try {
      if (!this.damaged && this.files) {
        this.shared = this.files.pruneQueue(this.library);
      }
    } catch (error) {
      this.shareFailed = true;
    }
  }

  private removeShare(id: string): void {
    try {
      if (this.files) {
        this.files.saveQueue(this.files.shareQueue().filter((item: SharedItem) => item.id !== id));
        this.refreshShares();
        this.files.reclaim(this.library);
      }
    } catch (error) {
      this.toast(this.tr('分享队列保存失败', 'Could not update the share queue'));
    }
  }

  private useShare(item: SharedItem): void {
    if (this.checkJobCapacity()) {
      this.openForm('clip', '', item.id);
      this.values = ['', item.label, item.text, item.link];
      this.pictures = item.image ? [item.image] : [];
      this.originalForm = this.formSignature();
    }
  }

  private async setting(key: string, value: string | boolean): Promise<boolean> {
    try {
      const settings = this.settings;
      if (!settings) {
        throw new Error('settings');
      }
      settings.putSync(key, value);
      await settings.flush();
      return true;
    } catch (error) {
      this.toast(this.tr('设置保存失败', 'Could not save settings'));
      return false;
    }
  }

  private async finishOnboarding(): Promise<void> {
    if (await this.setting('onboarded', true)) {
      this.onboarded = true;
    }
  }

  private change(data: Library, allowRecovery: boolean = false): boolean {
    try {
      if (!this.files || (this.damaged && !allowRecovery)) {
        throw new Error('store');
      }
      if (this.damaged) {
        this.files.preserveUnreadable();
      }
      this.library = this.files.save(data);
      this.files.reclaim(this.library);
      this.damaged = false;
      return true;
    } catch (error) {
      this.error = this.tr('保存失败，原记录已保留。', 'Could not save. Your previous records are intact.');
      this.toast(this.error);
      return false;
    }
  }

  private tr(zh: string, en: string): string {
    return this.language === 'zh' || (this.language === 'system' && this.systemLanguage.toLowerCase().startsWith('zh'))
      ? zh : en;
  }

  private color(light: string, dark: string): string {
    return this.appearance === 'dark' || (this.appearance === 'system' && this.systemDark) ? dark : light;
  }

  private bg(): string { return this.color('#F5F8FD', '#111824'); }
  private card(): string { return this.color('#FFFFFF', '#1B2739'); }
  private line(): string { return this.color('#E0E8F4', '#35435A'); }
  private selected(): string { return this.color('#E5F0FF', '#1C3658'); }
  private control(): string { return this.color('#EAF0F9', '#233145'); }
  private ink(): string { return this.color('#101C33', '#F3F7FF'); }
  private muted(): string { return this.color('#53698B', '#B1C3DA'); }
  private blue(): string { return this.color('#055BDF', '#86BAFF'); }
  private cta(): string { return this.color('#075DDB', '#166DE0'); }
  private red(): string { return this.color('#B82032', '#FFADB6'); }

  private toast(message: string): void {
    promptAction.showToast({ message: message });
  }

  private confirm(title: string, message: string, label: string, action: () => void): void {
    AlertDialog.show({
      title: title, message: message, autoCancel: true,
      primaryButton: { value: this.tr('取消', 'Cancel'), action: () => {} },
      secondaryButton: { value: label, action: action }
    });
  }

  private split(): boolean {
    return this.availableWidth >= 760 && this.availableHeight >= 480;
  }

  private expandedRail(): boolean {
    return this.availableWidth >= 1120;
  }

  private route(): Route {
    return this.routes[this.routes.length - 1] ?? new Route();
  }

  private push(name: string, id: string = '', parent: string = ''): void {
    if (this.busy) {
      return;
    }
    this.menu = false;
    if (name === 'pro' && !this.pro && !this.price) { this.refreshMembership(); }
    this.routes = this.routes.concat([new Route(name, id, parent)]);
  }

  private pop(): void {
    if (this.route().name === 'resume') {
      this.closePDF();
    }
    this.menu = false;
    this.error = '';
    this.routes = this.routes.slice(0, -1);
  }

  private back(): boolean {
    if (this.busy) {
      return true;
    }
    if (this.menu) {
      this.menu = false;
      return true;
    }
    if (!this.routes.length) {
      return false;
    }
    if (this.route().name === 'form') {
      if (this.optionIndex >= 0) {
        this.put(this.optionIndex, this.optionBefore);
        this.optionIndex = -1;
        return true;
      }
      if (this.jdEditing) {
        this.put(8, this.originalDescription);
        this.jdEditing = false;
        return true;
      }
      if (this.formSignature() !== this.originalForm) {
        this.confirm(this.tr('放弃更改？', 'Discard changes?'),
          this.tr('未保存的内容将被丢弃。', 'Your unsaved changes will be lost.'),
          this.tr('放弃', 'Discard'), () => this.closeForm());
      } else {
        this.closeForm();
      }
    } else {
      this.pop();
    }
    return true;
  }

  onBackPress(): boolean {
    if (this.privacyVisible) {
      if (this.busy) { return true; }
      if (this.readingPolicy) { this.readingPolicy = false; return true; }
      if (!this.privacyMode) { return false; }
      this.privacyVisible = false;
      return true;
    }
    return this.back();
  }

  private tabChanged(): void {
    // Restore returning members on demand. Opening the job list must never start IAP.
    if (this.tab === 3 && !this.pro && !this.price) { this.refreshMembership(); }
  }

  private selectTab(index: number): void {
    if (this.tab === index) {
      return;
    }
    this.stack[this.tab] = this.routes;
    this.tab = index;
    this.routes = this.stack[index];
    this.menu = false;
  }

  private tabName(index: number): string {
    return [this.tr('求职', 'Jobs'), this.tr('邮件', 'Mail'), this.tr('统计', 'Stats'), this.tr('我的', 'Profile')][index];
  }

  private stageName(id: string): string {
    const item = stageFor(id);
    return this.tr(item.zh, item.en);
  }

  private lookupName(value: string): string {
    switch (value) {
      case 'video': return this.tr('视频面试', 'Video interview');
      case 'phone': return this.tr('电话面试', 'Phone interview');
      case 'onsite': return this.tr('现场面试', 'On-site interview');
      case 'ability': return this.tr('能力面试', 'Skills interview');
      case 'culture': return this.tr('文化面试', 'Culture interview');
      case 'scheduled': return this.tr('已安排', 'Scheduled');
      case 'completed': return this.tr('已完成', 'Completed');
      case 'canceled': return this.tr('已取消', 'Canceled');
      case 'rescheduled': return this.tr('已改期', 'Rescheduled');
      case 'none': return this.tr('暂无结果', 'No result');
      case 'pending': return this.tr('等结果', 'Awaiting result');
      case 'success': return this.tr('成功', 'Passed');
      case 'failure': return this.tr('未通过', 'Unsuccessful');
      case 'manual': return this.tr('手动添加', 'Manual');
      case 'companyWebsite': return this.tr('公司官网', 'Company website');
      case 'referral': return this.tr('内推', 'Referral');
      case 'campus': return this.tr('校招平台', 'Campus recruiting');
      case 'other': return this.tr('其他', 'Other');
      case 'ats': return 'ATS';
      case 'linkedin': return 'LinkedIn';
      case 'indeed': return 'Indeed';
      case 'international': return this.tr('国际通用', 'International');
      case 'chinaCampus': return this.tr('中国校招', 'China campus');
      default: return value;
    }
  }

  private formatDay(value: string): string {
    if (!value) {
      return '';
    }
    const iso = value.length === 10 ? value : localDay(value);
    const date = new Date(iso + 'T12:00:00');
    return date.toLocaleDateString(this.tr('zh-CN', 'en-US'), { year: 'numeric', month: 'short', day: 'numeric' });
  }

  private job(id: string): Job | undefined {
    return this.library.jobs.find((item: Job) => item.id === id);
  }

  private record(id: string): Interview | undefined {
    return this.library.interviews.find((item: Interview) => item.id === id);
  }

  private mail(id: string): Mail | undefined {
    return this.library.mails.find((item: Mail) => item.id === id);
  }

  private resume(id: string): Resume | undefined {
    return this.library.resumes.find((item: Resume) => item.id === id);
  }

  private activeCount(): number {
    return this.library.jobs.filter((item: Job) => !item.isArchived).length;
  }

  private checkJobCapacity(): boolean {
    if (this.pro || this.activeCount() < 5) {
      return true;
    }
    this.confirm(this.tr('已达到职位额度', 'Job limit reached'),
      this.tr('免费版可保留 5 条未归档职位。', 'Free includes five active jobs.'),
      this.tr('了解终身会员', 'Lifetime membership'), () => this.push('pro'));
    return false;
  }

  private openJob(id: string): void {
    this.segment = 'progress';
    if (this.split() && this.route().name === 'job') {
      this.menu = false;
      this.routes = this.routes.slice(0, -1).concat([new Route('job', id)]);
    } else {
      this.push('job', id);
    }
  }

  private newJob(): void {
    if (this.checkJobCapacity()) {
      this.openForm('job');
    }
  }

  private activeJobs(): Job[] {
    const query = this.jobQuery.trim().toLowerCase();
    return this.library.jobs.filter((item: Job) => !item.isArchived &&
      (!this.jobFilter || item.status === this.jobFilter) &&
      (item.companyName + ' ' + item.position).toLowerCase().includes(query))
      .sort((a: Job, b: Job) => Number(b.isPinned) - Number(a.isPinned) ||
        jobRank(a) - jobRank(b) || Date.parse(a.createdAt) - Date.parse(b.createdAt));
  }

  private archivedJobs(): Job[] {
    const query = this.archiveQuery.trim().toLowerCase();
    return this.library.jobs.filter((item: Job) => item.isArchived &&
      (item.companyName + ' ' + item.position).toLowerCase().includes(query))
      .sort((a: Job, b: Job) => Date.parse(b.applicationDate ?? b.createdAt) - Date.parse(a.applicationDate ?? a.createdAt));
  }

  private setJobFlag(job: Job, flag: string): void {
    if (flag === 'archive' && job.isArchived && !this.checkJobCapacity()) {
      return;
    }
    const data = copyLibrary(this.library);
    const current = data.jobs.find((item: Job) => item.id === job.id);
    if (!current) {
      return;
    }
    if (flag === 'pin') {
      current.isPinned = !current.isPinned;
    } else {
      current.isArchived = !current.isArchived;
    }
    if (this.change(data)) {
      this.menu = false;
      if (flag === 'archive' && current.isArchived && this.route().name === 'job') {
        this.pop();
      } else if (flag === 'archive' && !current.isArchived) {
        this.routes = [];
        this.stack[0] = [];
        this.tab = 0;
      }
    }
  }

  private removeJob(id: string): void {
    this.confirm(this.tr('删除职位？', 'Delete this job?'),
      this.tr('该职位及其面试记录将被删除。', 'This job and its interviews will be deleted.'),
      this.tr('删除', 'Delete'), () => {
        const data = copyLibrary(this.library);
        deleteJob(data, id);
        if (this.change(data) && this.route().name === 'job') {
          this.pop();
        }
      });
  }

  private sample(): void {
    this.confirm(this.tr('体验示例？', 'Load examples?'),
      this.tr('添加虚构职位和面试，稍后可清除。', 'Add fictional jobs and an interview that you can remove later.'),
      this.tr('加载示例', 'Load examples'), () => {
        if (this.library.jobs.length) {
          this.toast(this.tr('仅空库可加载示例', 'Examples require an empty job list'));
          return;
        }
        const data = copyLibrary(this.library);
        const names = ['字节跳动', '招商银行', '麦肯锡', '新东方', '宝洁', '蔚来汽车'];
        const namesEN = ['ByteDance', 'CMB', 'McKinsey', 'New Oriental', 'P&G', 'NIO'];
        const roles = ['产品经理', '数据分析师', '咨询顾问', '英语培训师', '品牌经理', 'UI/UX 设计师'];
        const rolesEN = ['Product Manager', 'Data Analyst', 'Consultant', 'English Teacher', 'Brand Manager', 'UI/UX Designer'];
        const stages = ['interview', 'applied', 'saved', 'offer', 'rejected', 'rejected'];
        const offsets = [-12, -3, 0, -14, -10, -8];
        const locations = ['北京 · 海淀区', '深圳 · 福田区', '上海 · 陆家嘴', '广州 · 天河区', '广州 · 天河区', '上海 · 嘉定区'];
        const cities = ['Beijing', 'Shenzhen', 'Shanghai', 'Guangzhou', 'Guangzhou', 'Shanghai'];
        const salaries = ['30-50K·16薪', '25-40K', '50-80K', '15-25K', '35-50K', '25-40K'];
        for (let index = 0; index < names.length; index++) {
          const job = new Job();
          job.id = newID();
          job.companyName = this.tr(names[index], namesEN[index]);
          job.position = this.tr(roles[index], rolesEN[index]);
          job.salary = salaries[index];
          job.location = this.tr(locations[index], cities[index]);
          job.createdAt = timestamp(shiftDay(day(), offsets[index]));
          job.sample = true;
          job.isArchived = index >= 4;
          job.detailedStage = stages[index];
          job.status = stageFor(job.detailedStage).status;
          if (offsets[index]) { job.applicationDate = job.createdAt; }
          if (index === 3) { job.statusUpdatedAt = timestamp(shiftDay(day(), -2)); }
          data.jobs.push(job);
        }
        const labels = ['二面 (业务面)', '一面 (技术面)', '一面 (产品思维)', '终面', '一面'];
        const rounds = ['Business round', 'Technical round', 'Product round', 'Final round', 'First interview'];
        const days = [3, 10, -5, -2, -4];
        const ids = [0, 1, 0, 3, 3];
        for (let i = 0; i < days.length; i++) {
          const job = data.jobs[ids[i]];
          const interview = new Interview();
          interview.id = newID();
          interview.jobId = job.id;
          interview.jobTitle = job.position;
          interview.companyName = job.companyName;
          interview.customTypeName = this.tr(labels[i], rounds[i]);
          interview.date = timestamp(shiftDay(day(), days[i]));
          interview.startTime = i < 2 ? '10:00' : '14:00';
          interview.endTime = i < 2 ? '11:00' : '15:00';
          if (i > 1) { interview.status = 'completed'; interview.result = i === 2 ? 'pending' : i === 3 ? 'success' : 'failure'; }
          data.interviews.push(interview);
        }
        if (this.change(data)) {
          this.finishOnboarding();
        }
      });
  }

  private clearSample(): void {
    this.confirm(this.tr('清除示例？', 'Remove examples?'), this.tr('已添加的真实职位会保留。', 'Your own jobs will stay.'),
      this.tr('清除', 'Remove'), () => {
        const data = copyLibrary(this.library);
        this.library.jobs.filter((job: Job) => job.sample).forEach((job: Job) => deleteJob(data, job.id));
        this.change(data);
      });
  }

  private pending(): Mail[] {
    return this.library.mails.filter((item: Mail) => item.state === 'pending')
      .sort((a: Mail, b: Mail) => Date.parse(b.received) - Date.parse(a.received));
  }

  private inbox(): Mail[] {
    const query = this.mailQuery.trim().toLowerCase();
    return this.library.mails.filter((item: Mail) =>
      (this.mailFilter === 'all' || (item.proposed && item.state !== 'nonJob')) &&
      (item.sender + ' ' + item.subject).toLowerCase().includes(query))
      .sort((a: Mail, b: Mail) => Date.parse(b.received) - Date.parse(a.received));
  }

  private mailState(mail: Mail, state: string): void {
    const data = copyLibrary(this.library);
    const current = data.mails.find((item: Mail) => item.id === mail.id);
    if (current?.state === 'pending') {
      current.state = state;
      if (this.change(data)) {
        this.pop();
      }
    }
  }

  private suggest(mail: Mail): Job[] {
    const message = (mail.sender + ' ' + mail.subject + ' ' + mail.body).toLowerCase();
    return this.library.jobs.filter((job: Job) => !job.isArchived && message.includes(job.companyName.toLowerCase()));
  }

  private agenda(): AgendaItem[] {
    const entries: AgendaItem[] = [];
    for (const job of this.library.jobs) {
      if (job.isArchived) {
        continue;
      }
      this.library.interviews.filter((item: Interview) => item.jobId === job.id && item.status !== 'canceled')
        .forEach((item: Interview) => entries.push(new AgendaItem(item.id, job.id, job.companyName,
          item.customTypeName || this.lookupName(item.type), localDay(item.date), item.startTime, true)));
      if (job.nextAction && !job.nextAction.isCompleted) {
        const due = job.nextAction.dueAt;
        const time = due ? new Date(due) : new Date(0);
        entries.push(new AgendaItem(job.nextAction.id, job.id, job.companyName, job.nextAction.title,
          due ? localDay(due) : '', due ? pad(time.getHours()) + ':' + pad(time.getMinutes()) : '', false));
      }
    }
    return entries.sort((a: AgendaItem, b: AgendaItem) => (a.date + a.time).localeCompare(b.date + b.time));
  }

  private nextInterview(): Interview | undefined {
    return this.library.interviews.filter((item: Interview) => (item.status === 'scheduled' || item.status === 'rescheduled') &&
      this.job(item.jobId)?.isArchived === false && interviewStart(item) >= this.trackerNow)
      .sort((a: Interview, b: Interview) => interviewStart(a) - interviewStart(b))[0];
  }

  private openForm(type: string, id: string = '', parent: string = ''): void {
    const job = this.job(type === 'interview' ? parent : id);
    const interview = this.record(id);
    this.formType = type;
    this.jdEditing = false;
    this.optionIndex = -1;
    this.pictures = [];
    this.pendingAssets = [];
    this.resumeDraft = new Resume();
    this.error = '';
    switch (type) {
      case 'job':
        this.values = [job?.companyName ?? '', job?.position ?? '', job?.detailedStage ?? 'saved',
          job?.applicationDate ? localDay(job.applicationDate) : '', job?.salary ?? '', job?.location ?? '',
          job?.sourceType ?? 'manual', job?.jobUrl ?? '', job?.description ?? '', job?.notes ?? '',
          job?.contactPerson ?? '', job?.contactEmail ?? '', job?.contactPhone ?? '',
          job?.customWorkflowID ?? job?.workflowTemplateID ?? 'international', job ? (job.resumeVersionID ?? job.selectedResumeId ?? '') :
            (this.library.resumes.find((item: Resume) => item.isDefault)?.id ?? ''),
          job?.customStageID ?? ''];
        this.pictures = job?.descriptionImagePaths.slice() ?? [];
        break;
      case 'stage':
        this.values = [job?.customStageID ?? job?.detailedStage ?? 'saved', day(), ''];
        break;
      case 'action':
        this.values = [job?.nextAction?.title ?? '', job?.nextAction?.dueAt ? localDay(job.nextAction.dueAt) : '',
          job?.nextAction?.dueAt ? this.localTime(job.nextAction.dueAt) : '09:00',
          (job?.nextAction?.reminderOffsetsSeconds[0] ?? 0).toString(), job?.nextAction?.isCompleted ? 'yes' : 'no'];
        break;
      case 'interview':
        this.values = [interview ? localDay(interview.date) : (parent === job?.id ? this.date : day()),
          interview?.startTime ?? '09:00', interview?.endTime ?? '10:00', interview?.type ?? 'video',
          interview?.customTypeName ?? '', interview?.location ?? '', interview?.notes ?? ''];
        break;
      case 'review':
        this.values = [interview?.feedback ?? '', interview?.reflectionQuestions ?? '', interview?.reflectionPreparation ?? ''];
        break;
      case 'interviewState':
        this.values = [interview?.status ?? 'scheduled', interview?.result ?? 'none'];
        break;
      case 'mail':
        this.values = ['', '', '', day()];
        break;
      case 'confirmMail':
        this.values = [this.suggest(this.mail(id) ?? new Mail())[0]?.id ?? '', '', '', '', '', '09:00', '10:00'];
        break;
      case 'profile':
        this.values = [this.library.profile.name, this.library.profile.headline];
        break;
      case 'intention':
        this.values = [this.library.profile.intention.titles.join(', '), this.library.profile.intention.cities.join(', '),
          this.library.profile.intention.salaryMinimum, this.library.profile.intention.salaryMaximum,
          this.library.profile.intention.state, this.library.profile.intention.industries.join(', '),
          this.library.profile.intention.employmentTypes.join(', '), this.library.profile.intention.experience,
          this.library.profile.intention.education, this.library.profile.avatar];
        break;
      case 'resume':
        this.resumeDraft = this.resume(id) ?? new Resume();
        this.values = [this.resumeDraft.name];
        break;
      case 'workflow':
        this.values = [this.library.workflows.find((item: Workflow) => item.id === id)?.name ?? '',
          this.library.workflows.find((item: Workflow) => item.id === id)?.stages.map((item: CustomStage) =>
            item.name + '|' + item.baseStage).join('\n') ?? ''];
        break;
      case 'clip':
        this.values = ['', '', '', ''];
        break;
      default:
        this.values = [];
    }
    this.originalForm = this.formSignature();
    this.push('form', id, parent);
  }

  private formSignature(): string {
    return JSON.stringify(this.values) + JSON.stringify(this.pictures) + this.resumeDraft.filePath;
  }

  private closeForm(): void {
    this.pendingAssets.forEach((path: string) => this.files?.removeAsset(path));
    this.pendingAssets = [];
    this.formType = '';
    this.pop();
  }

  private val(index: number): string {
    return this.values[index] ?? '';
  }

  private put(index: number, value: string): void {
    const next = this.values.slice();
    next[index] = value;
    this.values = next;
  }

  private localTime(value: string): string {
    const date = new Date(value);
    return pad(date.getHours()) + ':' + pad(date.getMinutes());
  }

  private need(test: boolean, zh: string, en: string): void {
    if (!test) {
      this.error = this.tr(zh, en);
      throw new Error('input');
    }
  }

  private choices(values: string[]): Choice[] {
    return values.map((value: string) => new Choice(this.lookupName(value), value));
  }

  private stageChoices(flow: string = ''): Choice[] {
    const custom = this.library.workflows.find((item: Workflow) => item.id === flow);
    if (custom) {
      return custom.stages.map((item: CustomStage) => new Choice(item.name, item.id));
    }
    return STAGES.filter((item: Stage) => flow === 'chinaCampus' || item.id !== 'groupInterview')
      .map((item: Stage) => new Choice(this.stageName(item.id), item.id));
  }

  private changedStage(job: Job, choice: string, data: Library, date: string, notes: string): void {
    const flow = data.workflows.find((item: Workflow) => item.id === job.customWorkflowID);
    const stage = flow?.stages.find((item: CustomStage) => item.id === choice);
    job.customStageID = stage?.id;
    job.applicationEvents.push(eventFor(job, newID(), data.deviceId, 'manualStageSet', date, notes, stage?.baseStage ?? choice));
    applyProjection(job);
  }

  private async saveForm(): Promise<void> {
    if (this.busy) {
      return;
    }
    const route = this.route();
    this.error = '';
    this.busy = true;
    const data = copyLibrary(this.library);
    let job = data.jobs.find((item: Job) => item.id === route.id);
    let newJobID = '';
    try {
      if (this.formType === 'job' || this.formType === 'clip') {
        const clip = this.formType === 'clip';
        this.need(!!this.val(0).trim() && !!this.val(1).trim(), '请填写公司和职位。', 'Enter a company and a job title.');
        this.need(validLink(this.val(clip ? 3 : 7).trim()), '链接须为 HTTP 或 HTTPS。', 'Enter an HTTP or HTTPS link.');
        if (!job) {
          this.need(this.pro || this.activeCount() < 5, '职位额度已满。', 'The active job limit is reached.');
          job = new Job();
          job.id = newID();
          job.createdAt = new Date().toISOString();
          job.selectedResumeId = data.resumes.find((item: Resume) => item.isDefault)?.id;
          data.jobs.push(job);
          newJobID = job.id;
        }
        job.companyName = this.val(0).trim();
        job.position = this.val(1).trim();
        if (clip) {
          job.sourceType = 'other';
          job.jobUrl = this.val(3).trim();
          job.sourceURL = job.jobUrl || undefined;
          job.description = this.val(2);
          job.jobDescriptionSnapshot = this.val(2);
          job.snapshotCapturedAt = new Date().toISOString();
          job.shareID = route.parent || undefined;
          job.descriptionImagePaths = this.pictures.slice();
          job.descriptionType = this.pictures.length && !job.description ? 'images' : 'text';
        } else {
          this.need(!this.val(3) || validDay(this.val(3)), '投递日期格式为 YYYY-MM-DD。', 'Use YYYY-MM-DD for the application date.');
          job.applicationDate = this.val(3) ? timestamp(this.val(3)) : undefined;
          job.salary = this.val(4);
          job.location = this.val(5);
          job.sourceType = this.val(6);
          job.jobUrl = this.val(7).trim();
          job.sourceURL = job.jobUrl || undefined;
          job.description = this.val(8);
          job.descriptionImagePaths = this.pictures.slice();
          job.descriptionType = this.pictures.length && !job.description ? 'images' : 'text';
          job.notes = this.val(9);
          job.contactPerson = this.val(10);
          job.contactEmail = this.val(11);
          job.contactPhone = this.val(12);
          const flow = data.workflows.find((item: Workflow) => item.id === this.val(13));
          const choice = flow ? this.val(15) || flow.stages[0].id : this.val(2);
          const workflowChanged = (job.customWorkflowID ?? job.workflowTemplateID) !== this.val(13);
          job.customWorkflowID = flow?.id;
          if (!flow) {
            job.workflowTemplateID = this.val(13);
          }
          if (workflowChanged || (flow ? choice !== job.customStageID : choice !== job.detailedStage)) {
            this.changedStage(job, choice, data, new Date().toISOString(), '');
          }
          job.selectedResumeId = this.val(14) || undefined;
          job.resumeVersionID = job.selectedResumeId;
        }
      } else if (this.formType === 'stage' && job) {
        this.need(validDay(this.val(1)), '请填写有效日期。', 'Enter a valid date.');
        const now = new Date();
        const effective = this.val(1) === day(now) ? now.toISOString() : timestamp(this.val(1));
        this.changedStage(job, this.val(0), data, effective, this.val(2));
        if (!job.applicationDate && job.detailedStage === 'applied') {
          job.applicationDate = timestamp(this.val(1));
        }
      } else if (this.formType === 'action' && job) {
        this.need(!!this.val(0).trim(), '请填写下一步行动。', 'Enter the next action.');
        this.need(!this.val(1) || (validDay(this.val(1)) && validTime(this.val(2))), '请填写有效的截止日期及时间。',
          'Enter a valid due date and time.');
        const action = job.nextAction ?? new Action();
        const wasCompleted = action.isCompleted;
        const created = !action.id;
        action.id = action.id || newID();
        action.applicationID = job.id;
        action.title = this.val(0).trim();
        action.dueAt = this.val(1) ? timestamp(this.val(1), this.val(2)) : undefined;
        action.timeZoneIdentifier = i18n.getTimeZone().getID();
        action.reminderOffsetsSeconds = this.val(1) && this.val(3) !== '0' ? [Number(this.val(3))] : [];
        action.notificationIDs = [];
        action.isCompleted = this.val(4) === 'yes';
        action.completedAt = action.isCompleted ? action.completedAt ?? new Date().toISOString() : undefined;
        if (created || (action.isCompleted && !wasCompleted)) {
          const kind = action.isCompleted ? 'nextActionCompleted' : 'nextActionCreated';
          job.applicationEvents.push(eventFor(job, newID(), data.deviceId, kind, new Date().toISOString(), action.title));
        }
        job.nextAction = action;
        job.nextActionID = action.id;
      } else if (this.formType === 'interview') {
        const parent = data.jobs.find((item: Job) => item.id === route.parent);
        this.need(!!parent && !parent?.isArchived, '职位不可用。', 'The job is unavailable.');
        if (!parent) {
          throw new Error('parent');
        }
        this.checkSchedule(this.val(0), this.val(1), this.val(2));
        let interview = data.interviews.find((item: Interview) => item.id === route.id);
        if (!interview) {
          interview = new Interview();
          interview.id = newID();
          interview.jobId = parent.id;
          data.interviews.push(interview);
        } else if (localDay(interview.date) !== this.val(0) || interview.startTime !== this.val(1) ||
          interview.endTime !== this.val(2)) {
          interview.status = 'rescheduled';
          interview.isAddedToCalendar = false;
        }
        interview.companyName = parent.companyName;
        interview.jobTitle = parent.position;
        interview.date = timestamp(this.val(0));
        interview.startTime = this.val(1);
        interview.endTime = this.val(2);
        interview.type = this.val(3);
        interview.customTypeName = this.val(4);
        interview.location = this.val(5);
        interview.notes = this.val(6);
      } else if (this.formType === 'review' || this.formType === 'interviewState') {
        const interview = data.interviews.find((item: Interview) => item.id === route.id);
        if (!interview) {
          throw new Error('interview');
        }
        if (this.formType === 'review') {
          interview.feedback = this.val(0);
          interview.reflectionQuestions = this.val(1);
          interview.reflectionPreparation = this.val(2);
        } else {
          interview.status = this.val(0);
          interview.result = this.val(1);
        }
      } else if (this.formType === 'mail') {
        const mail = new Mail();
        mail.id = newID();
        mail.sender = this.val(0).trim();
        mail.subject = this.val(1).trim();
        mail.body = this.val(2).trim();
        this.need(!!mail.sender && !!mail.subject && !!mail.body, '发件人、主题和正文必填。', 'Sender, subject and body are required.');
        this.need(encode(mail.sender).length <= 1024 && encode(mail.subject).length <= 4096 &&
          encode(mail.body).length <= 1048576, '邮件超过大小限制。', 'The email exceeds the size limit.');
        this.need(validDay(this.val(3)), '请填写有效的收件日期。', 'Enter a valid received date.');
        mail.received = this.val(3) === day() ? new Date().toISOString() : timestamp(this.val(3));
        mail.fingerprint = await digest(encode(JSON.stringify([mail.sender, mail.subject, mail.body])));
        this.need(!data.mails.some((item: Mail) => item.fingerprint === mail.fingerprint),
          '这封邮件已经导入。', 'This email is already in the inbox.');
        classify(mail);
        data.mails.push(mail);
        this.mailFilter = 'all';
      } else if (this.formType === 'confirmMail') {
        const mail = data.mails.find((item: Mail) => item.id === route.id);
        if (!mail || mail.state !== 'pending') {
          throw new Error('candidate');
        }
        const target = this.val(0);
        job = data.jobs.find((item: Job) => item.id === target && !item.isArchived);
        if (target === 'new') {
          this.need(!mail.reschedule, '改期需要选择现有面试。', 'Rescheduling requires an existing interview.');
          this.need(this.pro || this.activeCount() < 5, '职位额度已满，可关联已有职位。', 'Limit reached. Choose an existing job.');
          this.need(!!this.val(1).trim() && !!this.val(2).trim(), '请填写公司和职位。', 'Enter a company and a job title.');
          job = new Job();
          job.id = newID();
          job.companyName = this.val(1).trim();
          job.position = this.val(2).trim();
          job.createdAt = new Date().toISOString();
          data.jobs.push(job);
        }
        if (!job) {
          this.need(false, '请选择关联职位。', 'Choose a job to link.');
          return;
        }
        if (mail.reschedule) {
          const item = data.interviews.find((record: Interview) => record.id === this.val(3) && record.jobId === target);
          this.need(!!item, '请选择要改期的面试。', 'Choose the interview to reschedule.');
          this.checkSchedule(this.val(4), this.val(5), this.val(6));
          if (item) {
            item.date = timestamp(this.val(4));
            item.startTime = this.val(5);
            item.endTime = this.val(6);
            item.status = 'rescheduled';
            item.isAddedToCalendar = false;
          }
        }
        if (!job.applicationEvents.some((event: Event) => event.sourceMessageHash === mail.fingerprint)) {
          job.applicationEvents.push(eventFor(job, newID(), data.deviceId, mail.reschedule ? 'interviewRescheduled' : mail.proposed,
            mail.received, mail.subject, mail.reschedule ? undefined : mail.proposed, mail.fingerprint));
          applyProjection(job);
          if (mail.proposed === 'applied' && !job.applicationDate) {
            job.applicationDate = mail.received;
          }
        }
        mail.jobId = job.id;
        mail.state = 'confirmed';
      } else if (this.formType === 'profile') {
        data.profile.name = this.val(0).trim();
        data.profile.headline = this.val(1).trim();
      } else if (this.formType === 'intention') {
        const minimum = this.val(2).trim();
        const maximum = this.val(3).trim();
        this.need((!minimum || /^\d+$/.test(minimum)) && (!maximum || /^\d+$/.test(maximum)) &&
          (!minimum || !maximum || Number(maximum) >= Number(minimum)), '请输入有效的非负薪资范围。', 'Enter a valid nonnegative salary range.');
        data.profile.intention.titles = this.options(this.val(0), 1);
        data.profile.intention.cities = this.options(this.val(1), 3);
        data.profile.intention.salaryMinimum = minimum;
        data.profile.intention.salaryMaximum = maximum;
        data.profile.intention.state = this.val(4);
        data.profile.intention.industries = this.options(this.val(5), 2);
        data.profile.intention.employmentTypes = this.options(this.val(6), 1);
        data.profile.intention.experience = this.val(7);
        data.profile.intention.education = this.val(8);
        data.profile.avatar = this.val(9);
      } else if (this.formType === 'resume') {
        this.need(!!this.val(0).trim() && !!this.resumeDraft.filePath, '请填写名称并选择文件。', 'Enter a name and choose a file.');
        const item = JSON.parse(JSON.stringify(this.resumeDraft)) as Resume;
        item.name = this.val(0).trim();
        item.versionName = item.name;
        item.lastUpdated = new Date().toISOString();
        if (!route.id) {
          this.need(this.pro || data.resumes.length < 1, '免费版可保留一份简历。', 'Free includes one resume.');
          item.id = newID();
          item.createdAt = item.lastUpdated;
          item.isDefault = !data.resumes.length;
          data.resumes.push(item);
        } else {
          data.resumes = data.resumes.map((resume: Resume) => resume.id === route.id ? item : resume);
        }
      } else if (this.formType === 'workflow') {
        let workflow = data.workflows.find((item: Workflow) => item.id === route.id);
        if (!workflow) {
          this.need(!route.id && this.pro, '新建流程需要 Pro。', 'Creating a workflow requires Pro.');
          workflow = new Workflow();
          workflow.id = newID();
          data.workflows.push(workflow);
        }
        this.need(!!this.val(0).trim(), '请填写流程名称。', 'Enter a workflow name.');
        const seen = new Set<string>();
        const next: CustomStage[] = [];
        for (const line of this.val(1).split('\n').filter((line: string) => !!line.trim())) {
          const parts = line.split('|');
          const name = parts[0].trim();
          const base = parts[1]?.trim() ?? '';
          this.need(!!name && STAGES.some((stage: Stage) => stage.id === base) && !seen.has(name),
            '每行需要唯一名称和内建阶段值。', 'Use a unique name and a built-in stage per line.');
          seen.add(name);
          const stage = new CustomStage();
          stage.id = workflow.stages.find((item: CustomStage) => item.name === name)?.id ?? newID();
          stage.name = name;
          stage.baseStage = base;
          next.push(stage);
        }
        this.need(next.length > 0, '至少需要一个阶段。', 'Add at least one stage.');
        workflow.name = this.val(0).trim();
        workflow.stages = next;
        const workflowID = workflow.id;
        for (const item of data.jobs.filter((entry: Job) => entry.customWorkflowID === workflowID)) {
          const stage = next.find((entry: CustomStage) => entry.id === item.customStageID);
          if (!stage) {
            item.customStageID = undefined;
          }
        }
      } else {
        throw new Error('missing-record');
      }
      if (this.change(data)) {
        this.pendingAssets = [];
        const finishType = this.formType;
        this.closeForm();
        if (finishType === 'job' && !this.onboarded) {
          await this.finishOnboarding();
        }
        if (finishType === 'clip' && route.parent) {
          this.removeShare(route.parent);
        }
        if (finishType === 'confirmMail') {
          this.pop();
        }
        this.busy = false;
        if (newJobID) {
          this.openJob(newJobID);
        } else if (finishType === 'resume' && route.id && this.route().name === 'resume') {
          this.pop();
          const updated = this.resume(route.id);
          if (updated) {
            this.openResume(updated);
          }
        }
      }
    } catch (error) {
      if (!this.error) {
        this.error = this.tr('无法保存，请检查记录后重试。', 'Could not save. Check the record and try again.');
      }
    } finally {
      this.busy = false;
    }
  }

  private options(value: string, maximum: number): string[] {
    const unique = Array.from(new Set(value.split(/[,，]/).map((item: string) => item.trim()).filter((item: string) => !!item)));
    this.need(unique.length <= maximum, '选项数量超出上限。', 'Too many selections.');
    return unique;
  }

  private checkSchedule(date: string, start: string, end: string): void {
    this.need(validDay(date) && validTime(start) && validTime(end) && start < end,
      '请输入同一天的有效起止时间，结束要晚于开始。', 'Enter valid same-day times. End must be after start.');
  }

  private async addPicture(method: string, avatar: boolean): Promise<void> {
    if (this.busy || !this.files || (!avatar && this.pictures.length >= 5)) {
      return;
    }
    this.busy = true;
    try {
      let uri = '';
      if (method === 'camera') {
        const result = await cameraPicker.pick(this.context(), [cameraPicker.PickerMediaType.PHOTO],
          { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK });
        uri = result.resultCode === 0 ? result.resultUri : '';
      } else {
        uri = method === 'gallery' ? await gallery(this.context()) :
          await document(this.context(), ['Images|.png,.jpg,.jpeg,.webp,.heic']);
      }
      if (uri) {
        const path = this.files.addImage(readBytes(uri, FILE_LIMIT));
        this.pendingAssets.push(path);
        if (avatar) {
          this.put(9, path);
        } else {
          this.pictures = this.pictures.concat([path]);
        }
      }
    } catch (error) {
      this.error = this.tr('无法读取图片。请选择有效且不超过 25 MiB 的图片。', 'Choose a readable image up to 25 MiB.');
    } finally {
      this.busy = false;
    }
  }

  private movePicture(index: number, step: number): void {
    const next = this.pictures.slice();
    if (index + step >= 0 && index + step < next.length) {
      const name = next[index];
      next[index] = next[index + step];
      next[index + step] = name;
      this.pictures = next;
    }
  }

  private async chooseResume(): Promise<void> {
    if (this.busy || !this.files) {
      return;
    }
    this.busy = true;
    this.error = '';
    try {
      const uri = await document(this.context(), ['PDF|.pdf', 'Text|.txt']);
      if (uri) {
        this.resumeDraft = await this.files.addResume(readBytes(uri, FILE_LIMIT), fileName(uri), this.resumeDraft);
        this.pendingAssets.push(this.resumeDraft.filePath);
        if (!this.val(0)) {
          this.put(0, this.resumeDraft.originalFileName.replace(/\.[^.]+$/, ''));
        }
      }
    } catch (error) {
      this.error = this.tr('无法读取文件。请选择有效且不超过 25 MiB 的 PDF 或 TXT。', 'Choose a readable PDF or TXT up to 25 MiB.');
    } finally {
      this.busy = false;
    }
  }

  private closePDF(): void {
    this.pageImage?.release().catch(() => {});
    this.pageImage = undefined;
    this.documentView?.releaseDocument();
    this.documentView = undefined;
  }

  private renderPage(index: number): void {
    if (!this.documentView || index < 0 || index >= this.pageCount) {
      return;
    }
    try {
      const next = this.documentView.getPage(index).getPagePixelMap();
      this.pageImage?.release().catch(() => {});
      this.pageImage = next;
      this.pageIndex = index;
    } catch (error) {
      this.error = this.tr('无法渲染这一页。', 'Could not render this page.');
    }
  }

  private openResume(item: Resume): void {
    this.closePDF();
    this.error = '';
    this.resumeText = '';
    this.pageCount = 0;
    this.pageIndex = 0;
    try {
      if (!this.files || !item.filePath) {
        throw new Error('file');
      }
      if (item.fileType === 'pdf') {
        this.documentView = this.files.pdf(item.filePath);
        this.pageCount = this.documentView.getPageCount();
        this.renderPage(0);
      } else {
        this.resumeText = decode(readBytes(this.files.path(item.filePath), FILE_LIMIT));
      }
    } catch (error) {
      this.error = this.tr('简历文件缺失或无法预览。', 'The resume is missing or could not be previewed.');
    }
    this.push('resume', item.id);
  }

  private resumeDefault(id: string): void {
    const data = copyLibrary(this.library);
    data.resumes.forEach((item: Resume) => { item.isDefault = item.id === id; });
    this.change(data);
  }

  private removeResume(id: string): void {
    this.confirm(this.tr('删除简历？', 'Delete this resume?'), this.tr('关联职位中的简历引用也会移除。', 'Linked jobs will lose this resume.'),
      this.tr('删除', 'Delete'), () => {
        const data = copyLibrary(this.library);
        data.resumes = data.resumes.filter((item: Resume) => item.id !== id);
        data.jobs.forEach((job: Job) => {
          if (job.selectedResumeId === id) {
            job.selectedResumeId = undefined;
          }
          if (job.resumeVersionID === id) {
            job.resumeVersionID = undefined;
          }
        });
        if (this.change(data)) {
          this.pop();
        }
      });
  }

  private async saveExternal(name: string, bytes: Uint8Array): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      if (await exportFile(this.context(), name, bytes)) {
        this.toast(this.tr('文件已导出', 'File exported'));
      }
    } catch (error) {
      this.toast(this.tr('无法导出文件', 'Could not export the file'));
    } finally {
      this.busy = false;
    }
  }

  private exportBackup(): void {
    try {
      if (this.files) {
        const bytes = createArchive(this.files, this.library);
        if (bytes.length > BACKUP_LIMIT) {
          throw new Error('backup-size');
        }
        this.saveExternal('JobPal-' + day() + '.json', bytes);
      }
    } catch (error) {
      this.toast(this.tr('备份失败。请检查附件是否可读及备份大小。', 'Backup failed. Check attachment availability and size.'));
    }
  }

  private exportOriginal(current: boolean): void {
    try {
      if (this.files) {
        this.saveExternal('JobPal-original.json', this.files.original(current));
      }
    } catch (error) {
      this.toast(this.tr('没有可导出的原始副本', 'No original copy is available'));
    }
  }

  private exportResume(record: Resume): void {
    try {
      if (this.files) {
        this.saveExternal(record.originalFileName, readBytes(this.files.path(record.filePath), FILE_LIMIT));
      }
    } catch (error) {
      this.toast(this.tr('简历文件不可读', 'Could not read the resume file'));
    }
  }

  private async chooseBackup(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = '';
    try {
      const uri = await document(this.context(), ['JSON|.json']);
      if (uri) {
        this.preview = importPreview(readBytes(uri, BACKUP_LIMIT));
        this.restoreProfile = true;
        this.busy = false;
        this.push('restore');
      }
    } catch (error) {
      this.toast(this.tr('备份无法读取，或内容不符合格式。', 'The backup could not be read or validated.'));
    } finally {
      this.busy = false;
    }
  }

  private async restore(replace: boolean): Promise<void> {
    const files = this.files;
    if (!files || this.busy || (this.damaged && !replace)) {
      return;
    }
    this.busy = true;
    const damaged = this.damaged;
    try {
      const result = await prepareRestore(files, this.library, this.preview, replace, this.restoreProfile);
      if (this.change(result.data, replace)) {
        if (damaged) {
          this.finishOnboarding();
        }
        this.pop();
        this.toast(this.tr('恢复完成，跳过 ', 'Restore complete. Skipped ') + result.skipped.toString());
      } else {
        result.attachments.forEach((path: string) => files.removeAsset(path));
      }
    } catch (error) {
      this.toast(this.tr('恢复失败，原记录已保留。', 'Restore failed. Your previous records are intact.'));
    } finally {
      this.busy = false;
    }
  }

  private async copyText(value: string): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
      this.toast(this.tr('已复制', 'Copied'));
    } catch (error) {
      this.toast(this.tr('无法复制', 'Could not copy'));
    }
  }

  private async openLink(value: string): Promise<void> {
    if (!value || (!validLink(value) && !/^mailto:[^\s]+$/.test(value))) {
      this.toast(this.tr('链接无效', 'Invalid link'));
      return;
    }
    try {
      await this.context().startAbility({ action: 'ohos.want.action.viewData', uri: value,
        entities: ['entity.system.browsable'] });
    } catch (error) {
      this.toast(this.tr('找不到可打开该链接的应用', 'No app is available for this link'));
    }
  }


  private icon(name: string, selected: boolean = false): Resource {
    const index = ['home', 'mail', 'stats', 'profile', 'calendar', 'add', 'back', 'edit', 'more', 'search', 'video', 'file', 'box', 'system', 'clock', 'info', 'pro', 'backup', 'close', 'flow'].indexOf(name);
    const normal: Resource[] = [$r('app.media.ic_home_ink'), $r('app.media.ic_mail_ink'), $r('app.media.ic_stats_ink'), $r('app.media.ic_profile_ink'), $r('app.media.ic_calendar_ink'), $r('app.media.ic_add_ink'), $r('app.media.ic_back_ink'), $r('app.media.ic_edit_ink'), $r('app.media.ic_more_ink'), $r('app.media.ic_search_blue'), $r('app.media.ic_video_blue'), $r('app.media.ic_file_blue'), $r('app.media.ic_box_blue'), $r('app.media.ic_system_blue'), $r('app.media.ic_clock_blue'), $r('app.media.ic_info_blue'), $r('app.media.ic_pro_blue'), $r('app.media.ic_backup_blue'), $r('app.media.ic_close_blue'), $r('app.media.ic_flow_blue')];
    const active: Resource[] = [$r('app.media.ic_home_blue'), $r('app.media.ic_mail_blue'), $r('app.media.ic_stats_blue'), $r('app.media.ic_profile_blue'), $r('app.media.ic_calendar_blue'), $r('app.media.ic_add_blue'), $r('app.media.ic_back_blue'), $r('app.media.ic_edit_blue'), $r('app.media.ic_more_blue'), $r('app.media.ic_search_blue'), $r('app.media.ic_video_blue'), $r('app.media.ic_file_blue'), $r('app.media.ic_box_blue'), $r('app.media.ic_system_blue'), $r('app.media.ic_clock_blue'), $r('app.media.ic_info_blue'), $r('app.media.ic_pro_blue'), $r('app.media.ic_backup_blue'), $r('app.media.ic_close_blue'), $r('app.media.ic_flow_blue')];
    const light: Resource[] = [$r('app.media.ic_home_light'), $r('app.media.ic_mail_light'), $r('app.media.ic_stats_light'), $r('app.media.ic_profile_light'), $r('app.media.ic_calendar_light'), $r('app.media.ic_add_light'), $r('app.media.ic_back_light'), $r('app.media.ic_edit_light'), $r('app.media.ic_more_light'), $r('app.media.ic_search_light'), $r('app.media.ic_video_light'), $r('app.media.ic_file_light'), $r('app.media.ic_box_light'), $r('app.media.ic_system_light'), $r('app.media.ic_clock_light'), $r('app.media.ic_info_light'), $r('app.media.ic_pro_light'), $r('app.media.ic_backup_light'), $r('app.media.ic_close_light'), $r('app.media.ic_flow_light')];
    const safeIndex = Math.max(0, index);
    if (this.color('light', 'dark') === 'dark') {
      return light[safeIndex];
    }
    return selected ? active[safeIndex] : normal[safeIndex];
  }

  @Builder
  glyph(name: string, label: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      Image(this.icon(name, true)).width(22).height(22).accessibilityLevel('no')
    }
    .width(44).height(44).backgroundColor(this.card()).border({ width: 1, color: this.line() }).accessibilityText(label)
    .onClick(action)
  }

  @Builder
  label(text: string, size: number = 15, muted: boolean = false) {
    Text(text).fontSize(size).fontColor(muted ? this.muted() : this.ink())
  }

  @Builder
  section(title: string) {
    Text(title).fontSize(14).fontColor(this.muted()).width('100%')
      .padding({ left: 4, top: 8, bottom: 1 })
  }

  @Builder
  heading(title: string) {
    Text(title).fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%')
  }

  @Builder
  primary(title: string, action: () => void) {
    Button(title).type(ButtonType.Capsule).fontSize(16).fontWeight(FontWeight.Medium)
      .fontColor(Color.White).backgroundColor(this.cta()).width('100%')
      .constraintSize({ minHeight: 48 }).enabled(!this.busy).onClick(action)
  }

  @Builder
  link(title: string, action: () => void, destructive: boolean = false) {
    Button(title, { type: ButtonType.Normal }).fontSize(15)
      .fontColor(destructive ? this.red() : this.blue()).backgroundColor(Color.Transparent)
      .constraintSize({ minHeight: 44 }).padding({ left: 10, right: 10 }).onClick(action).enabled(!this.busy)
  }

  @Builder
  row(title: string, note: string, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%')
          if (note) {
            Text(note).fontSize(13).fontColor(this.muted()).width('100%')
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('›').fontSize(23).fontColor(this.muted()).accessibilityLevel('no')
      }.width('100%').padding({ left: 14, right: 14, top: 8, bottom: 8 })
    }.backgroundColor(Color.Transparent).padding(0).width('100%').constraintSize({ minHeight: 55 }).onClick(action)
  }

  @Builder
  info(title: string, value: string) {
    Row({ space: 12 }) {
      Text(title).fontSize(15).fontColor(this.ink()).layoutWeight(1)
      Text(value).fontSize(14).fontColor(this.muted()).layoutWeight(1).textAlign(TextAlign.End)
    }.constraintSize({ minHeight: 48 }).width('100%').padding({ left: 14, right: 14, top: 8, bottom: 8 })
  }

  @Builder
  divider() {
    Divider().color(this.line()).margin({ left: 14, right: 14 })
  }

  @Builder
  chip(title: string, on: boolean, action: () => void) {
    Button(title, { type: ButtonType.Capsule }).fontSize(14)
      .constraintSize({ minHeight: 44 }).backgroundColor(on ? this.selected() : this.control())
      .fontColor(on ? this.blue() : this.muted()).onClick(action)
  }

  @Builder
  chips(items: Choice[], selected: () => string, action: (next: string) => void) {
    Scroll() {
      Row({ space: 6 }) {
        ForEach(items, (item: Choice) => {
          this.chip(item.label, selected() === item.value, () => action(item.value))
        }, (item: Choice) => item.value + (selected() === item.value ? '-active' : ''))
      }.padding({ bottom: 2 })
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }

  @Builder
  search(value: string, placeholder: string, action: (next: string) => void) {
    Search({ value: value, placeholder: placeholder }).fontColor(this.ink()).placeholderColor(this.muted())
      .backgroundColor(this.control()).borderRadius(14).height(42).width('100%').margin({ bottom: -10, top: -6 }).onChange(action)
  }

  @Builder
  segments(items: Choice[], selected: () => string, action: (next: string) => void) {
    Row() {
      ForEach(items, (item: Choice) => {
        Button(item.label, { type: ButtonType.Normal }).padding({ left: 2, right: 2 }).height(42)
          .layoutWeight(1).fontSize(13).fontWeight(FontWeight.Medium).borderRadius(12)
          .backgroundColor(selected() === item.value ? this.card() : Color.Transparent)
          .accessibilitySelected(selected() === item.value)
          .fontColor(selected() === item.value ? this.blue() : this.muted()).onClick(() => action(item.value))
      }, (item: Choice) => item.value + (selected() === item.value ? '-active' : ''))
    }.width('100%').padding(3).backgroundColor(this.control()).borderRadius(15)
  }

  @Builder
  smallIcon(name: string) {
    Row() {
      Image(this.icon(name, true)).width(19).height(19).accessibilityLevel('no')
    }.width(34).height(34).justifyContent(FlexAlign.Center).backgroundColor(this.color('#EFF6FF', '#233956')).borderRadius(11)
  }

  @Builder
  optionRow(icon: string, title: string, note: string, action: () => void, detail: string = '') {
    Row({ space: 10 }) {
      this.smallIcon(icon)
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%')
        if (detail) { this.label(detail, 13, true) }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (note) { this.label(note, 13, true) }
      this.label('›', 23, true)
    }.width('100%').constraintSize({ minHeight: this.split() ? 62 : 44 })
      .padding({ left: this.split() ? 15 : 10, right: this.split() ? 15 : 10, top: 6, bottom: 6 }).onClick(action)
  }

  @Builder
  rootTitle(index: number) {
    Column({ space: 4 }) {
      if (index === 0) {
        Row({ space: 8 }) {
          Image($r('app.media.jojo_brand')).width(25).height(25).borderRadius(7)
          Text('JobPal').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.muted())
        }.width('100%')
      }
      Row({ space: 6 }) {
        Text(index === 0 ? this.tr('我的求职', 'My jobs') : index === 2 ?
          this.tr('求职回顾', 'Job review') : this.tabName(index)).fontSize(32).fontWeight(FontWeight.Bold)
          .fontColor(this.ink()).layoutWeight(1)
        if (index === 0 || index === 2) {
          Stack({ alignContent: Alignment.TopEnd }) {
            this.glyph('calendar', this.tr('日程', 'Calendar'), () => this.openCalendar())
            if (index === 0 && this.nextInterview()) {
              Circle().width(8).height(8).fill('#FF9600').margin(7).hitTestBehavior(HitTestMode.None)
            }
          }
        }
        if (index === 0) {
          Button({ type: ButtonType.Circle }) {
            Text('+').fontSize(29).fontColor(Color.White)
          }.width(44).height(44).backgroundColor(this.cta()).accessibilityText(this.tr('添加岗位', 'Add job'))
            .onClick(() => this.newJob())
        } else if (index === 1) {
          this.glyph('search', this.tr('搜索', 'Search'), () => { this.mailSearching = !this.mailSearching; this.mailQuery = ''; })
        } else if (index === 3) {
          this.glyph('edit', this.tr('编辑资料', 'Edit profile'), () => this.openForm('profile'))
        }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: index === 0 ? 12 : index === 3 ? 3 : 10 })
  }

  @Builder
  tabs() {
    Row({ space: 3 }) {
      ForEach(TAB_ICONS, (item: string, index: number) => {
        Button({ type: ButtonType.Normal }) {
          Column({ space: 1 }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image(this.icon(item, this.tab === index)).width(25).height(25).accessibilityLevel('no')
              if (index === 1 && this.pending().length > 0) {
                Circle().width(7).height(7).fill('#E64551')
              }
            }
            Text(this.tabName(index)).fontSize(11).fontColor(this.tab === index ? this.blue() : this.muted())
          }.padding({ top: 5, bottom: 5 })
        }
        .padding(0).layoutWeight(1).constraintSize({ minHeight: 53 }).borderRadius(24)
        .backgroundColor(this.tab === index ? this.selected() : Color.Transparent)
        .accessibilityText(this.tabName(index) + (index === 1 && this.pending().length ?
          this.tr('，待确认 ', ', pending ') + this.pending().length.toString() : ''))
        .onClick(() => this.selectTab(index))
      }, (item: string) => item)
    }.padding(4).borderRadius(29).backgroundColor(this.card()).width('100%')
      .shadow({ radius: 14, color: '#220B2955', offsetY: 5 })
  }

  @Builder
  empty(title: string, message: string, picture: Resource) {
    Column({ space: 8 }) {
      Image(picture).width(106).height(94).objectFit(ImageFit.Contain).accessibilityLevel('no')
      Text(title).fontSize(19).fontWeight(FontWeight.Medium).fontColor(this.ink()).textAlign(TextAlign.Center)
      Text(message).fontSize(14).fontColor(this.muted()).textAlign(TextAlign.Center)
    }.width('100%').padding(18).borderRadius(20).backgroundColor(this.card())
  }

  @Builder
  onboarding() {
    Column() {
      Row({ space: 10 }) {
        Image($r('app.media.jojo_brand')).width(32).height(32).borderRadius(8)
        Text('JobPal').fontWeight(FontWeight.Bold).fontSize(18).layoutWeight(1).fontColor(this.ink())
        this.link(this.tr('跳过', 'Skip'), () => this.finishOnboarding())
      }.width('100%')
      Scroll() {
        Column({ space: 14 }) {
          Stack() {
            Circle().width(200).height(200).fill('#AAFFFFFF')
            Image($r('app.media.jojo_welcome')).width(220).height(210).objectFit(ImageFit.Contain)
          }.width('100%').height(264).borderRadius(26)
            .linearGradient({ angle: 140, colors: [['#EAF6FF', 0], ['#CEE4FF', 1]] })
          Text(this.tr('求职的每一步，\n都好好记录', 'Track every step of your job search'))
            .fontSize(36).fontWeight(FontWeight.Bold).fontColor(this.ink())
          this.label(this.tr('收藏想投的岗位，跟进投递和面试。', 'Save roles, track applications and interviews.'), 16, true)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off).margin({ top: 44 })
      this.link(this.tr('体验示例', 'Try examples'), () => this.sample())
      Row() {
        Text(this.tr('添加第一个岗位', 'Add your first job')).fontSize(16).fontColor(Color.White).layoutWeight(1)
        Text('→').fontSize(24).fontColor(Color.White)
      }.width('100%').padding(16).borderRadius(18).backgroundColor(this.cta()).onClick(() => this.newJob())
    }.padding({ left: 22, right: 22, top: 24, bottom: 24 }).width('100%').height('100%')
  }

  private shortDay(value: string): string {
    const date = value.length === 10 ? value : localDay(value);
    return this.tr(Number(date.slice(5, 7)).toString() + '月' + Number(date.slice(8)).toString() + '日', date.slice(5).replace('-', '/'));
  }

  @Builder
  windowCard(record?: Interview) {
    Row() {
      Column({ space: 7 }) {
        Row({ space: 7 }) {
          Image($r('app.media.ic_calendar_light')).width(16).height(16)
          Text(record ? this.tr('下一场面试', 'Next interview') : this.tr('求职窗景', 'Job search window'))
            .fontSize(13).fontColor('#DBECFF')
        }
        if (record) {
          Text(record.startTime).fontSize(50).fontFamily('serif').fontWeight(FontWeight.Medium).fontColor(Color.White)
          Text(this.shortDay(record.date) + ' · ' + (this.job(record.jobId)?.companyName ?? record.companyName) +
            ' · ' + (record.customTypeName || this.lookupName(record.type))).fontSize(14).fontColor('#EAF5FF').maxLines(3)
          Text(this.tr('↗  查看面试', '↗  View interview')).fontColor(Color.White).fontWeight(FontWeight.Medium).fontSize(13)
        } else {
          Text(this.tr('一步一步来', 'One step at a time')).fontSize(24).fontWeight(FontWeight.Bold).fontColor(Color.White)
          Text(this.tr('暂无即将开始的面试', 'No upcoming interview')).fontSize(14).fontColor('#EAF5FF')
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Stack({ alignContent: Alignment.Bottom }) {
        Stack() {
          Circle().width(27).height(27).fill('#FFF8DC').position({ x: 52, y: 22 })
          Circle().width(108).height(108).fill('#557EBCE9').position({ x: -18, y: 64 })
          Circle().width(130).height(130).fill('#55588AB4').position({ x: 29, y: 80 })
        }.width(89).height(122).linearGradient({ angle: 172, colors: [['#AED8F3', 0], ['#356597', 1]] })
          .borderRadius({ topLeft: 45, topRight: 45 }).clip(true)
        Divider().width(108).color('#80FFFFFF')
        Image(record ? $r('app.media.jojo_welcome') : $r('app.media.jojo_rest'))
          .width(83).height(77).objectFit(ImageFit.Contain).translate({ y: 11 }).accessibilityLevel('no')
      }.width(109).scale({ x: this.split() ? 1.18 : 1, y: this.split() ? 1.18 : 1 }).margin({ bottom: 10, right: this.split() ? 12 : 0 })
    }.width('100%').padding(this.split() ? 23 : 16).constraintSize({ minHeight: this.split() ? 200 : 182 }).borderRadius(22)
      .linearGradient({ angle: 115, colors: [['#142E53', 0], ['#23598B', 1]] })
      .onClick(() => { if (record) { this.push('interview', record.id); } })
  }

  @Builder
  initial(job: Job, size: number) {
    Text(job.companyName.slice(0, 1)).fontWeight(FontWeight.Bold).fontSize(size * 0.33)
      .fontColor(job.status === 'offer' ? this.blue() : this.muted()).textAlign(TextAlign.Center)
      .width(size).height(size).backgroundColor(job.status === 'offer' ? this.selected() : this.color('#EFF2F6', '#25364B'))
      .borderRadius(size * 0.29)
  }

  @Builder
  badge(job: Job) {
    Text(job.detailedStage === 'saved' ? this.tr('收藏', 'Saved') : this.stageName(job.detailedStage))
      .fontSize(12).fontWeight(FontWeight.Medium)
      .fontColor(job.status === 'offer' ? this.color('#13796F', '#8DE6D8') : job.status === 'rejected' ?
        this.color('#AA5412', '#FFC692') : job.status === 'interviewing' ? this.color('#3855BB', '#AEBEFF') : this.blue())
      .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(7)
      .backgroundColor(this.color(job.status === 'offer' ? '#E0F4F1' : job.status === 'rejected' ?
        '#FFECD9' : job.status === 'interviewing' ? '#EBEFFF' : '#E8F2FF', '#263A54'))
  }

  @Builder
  jobRow(job: Job) {
    Row({ space: 9 }) {
      this.initial(job, this.split() ? 44 : 35)
      Column({ space: 3 }) {
        Text((job.isPinned ? '↑ ' : '') + job.companyName).fontSize(15).fontColor(this.ink()).fontWeight(FontWeight.Bold).maxLines(1)
        Text(job.position + (job.location ? ' · ' + job.location : '')).fontSize(12).fontColor(this.muted())
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Column({ space: 3 }) {
        this.badge(job)
        this.label(this.shortDay(job.statusUpdatedAt || job.applicationDate || job.createdAt), 12, true)
      }.alignItems(HorizontalAlign.End)
    }.width('100%').padding({ left: this.split() ? 16 : 10, right: this.split() ? 16 : 10,
      top: this.split() ? 14 : 8, bottom: this.split() ? 14 : 8 })
      .backgroundColor(this.split() && this.route().name === 'job' && this.route().id === job.id ? this.selected() : Color.Transparent)
      .borderRadius(14).onClick(() => this.openJob(job.id))
  }

  @Builder
  jobsRoot() {
    if (!this.split()) { this.rootTitle(0) }
    if (this.library.jobs.some((job: Job) => job.sample)) {
      Row({ space: 8 }) {
        Text('ⓘ').fontColor('#F08400').fontSize(16)
        Text(this.tr('您正在查看示例数据', 'Viewing examples')).fontSize(13).fontColor(this.ink()).layoutWeight(1)
        Button(this.tr('清除', 'Clear')).backgroundColor(Color.Transparent).fontColor(this.blue())
          .fontSize(13).height(34).onClick(() => this.clearSample())
      }.width('100%').padding({ left: 14 }).borderRadius(9).backgroundColor(this.color('#FAECD9', '#4D3829'))
        .margin({ bottom: -10 })
    }
    if (this.shared.length || this.shareFailed) {
      Column() {
        if (this.shareFailed) {
          this.info(this.tr('部分分享未导入，可粘贴内容或选图。', 'Some shares failed. Paste content or select a file.'), '')
        }
        ForEach(this.shared, (item: SharedItem) => {
          this.row(this.tr('待导入分享', 'Shared item awaiting import'), item.label || item.link ||
            item.text.slice(0, 90) || this.tr('图片', 'Image'), () => this.useShare(item))
          this.link(this.tr('忽略此分享', 'Ignore share'), () => this.removeShare(item.id))
          this.divider()
        }, (item: SharedItem) => item.id)
      }.width('100%').borderRadius(18).backgroundColor(this.card())
    }
    this.windowCard(this.nextInterview())
    if (this.pending().length) {
      Column() {
        this.row(this.tr('待确认邮件', 'Pending email'), this.pending().length.toString(), () => this.push('pending'))
      }.backgroundColor(this.card()).width('100%').borderRadius(18)
    }
    Row() {
      Text(this.tr('岗位记录', 'Applications')).fontWeight(FontWeight.Bold).fontSize(18).fontColor(this.ink()).layoutWeight(1)
      if (this.split()) {
        this.label(this.activeJobs().length.toString() + this.tr(' 个岗位', ' roles'), 14, true)
      } else {
        this.link(this.tr('查看回顾', 'Review'), () => this.selectTab(2))
      }
    }.width('100%').margin({ bottom: -10 })
    this.search(this.jobQuery, this.tr('搜索公司或职位', 'Search company or role'), (next: string) => { this.jobQuery = next; })
    this.segments([new Choice(this.tr('全部', 'All'), ''), new Choice(this.stageName('interview'), 'interviewing'),
      new Choice(this.stageName('applied'), 'applied'), new Choice(this.tr('收藏', 'Saved'), 'wishlist'),
      new Choice('Offer', 'offer')], () => this.jobFilter, (next: string) => { this.jobFilter = next; })
    if (this.activeJobs().length) {
      Column() {
        ForEach(this.activeJobs(), (job: Job, index: number) => {
          if (index > 0) {
            this.divider()
          }
          this.jobRow(job)
        }, (job: Job) => JSON.stringify(job))
      }.backgroundColor(this.card()).borderRadius(20).width('100%')
    } else {
      this.empty(this.tr('暂无职位', 'No jobs here'),
        this.tr('添加职位，或清除筛选后再试。', 'Add a job or clear the search and filters.'), $r('app.media.jojo_search'))
    }
    if (this.split()) {
      this.optionRow('box', this.tr('求职归档', 'Archive'), this.archivedJobs().length.toString(), () => this.push('archive'))
    }
    this.link(this.jobFilter === 'rejected' ? this.tr('显示全部', 'Show all') : this.tr('查看已拒绝', 'View rejected'),
      () => { this.jobFilter = this.jobFilter === 'rejected' ? '' : 'rejected'; })
    this.link(this.tr('粘贴职位或 JD', 'Paste a job or description'), () => {
      if (this.checkJobCapacity()) { this.openForm('clip'); }
    })
  }

  @Builder
  mailRoot() {
    if (!this.split()) { this.rootTitle(1) }
    if (this.mailSearching) {
      this.search(this.mailQuery, this.tr('搜索发件人或主题', 'Search sender or subject'), (next: string) => { this.mailQuery = next; })
    }
    if (this.pending().length) {
      this.optionRow('mail', this.tr('待确认', 'Pending review'), this.pending().length.toString(), () => this.push('pending'))
    } else {
      this.label(this.tr('✓  没有待确认更新', '✓  All updates reviewed'), 13, true)
    }
    Row() {
      Text(this.tr('收件箱', 'Inbox')).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
      this.link(this.tr('导入邮件', 'Import email'), () => this.openForm('mail'))
    }.width('100%').margin({ top: 14 })
    this.segments([new Choice(this.tr('求职相关', 'Job related'), 'recruiting'), new Choice(this.tr('全部邮件', 'All email'), 'all')],
      () => this.mailFilter, (next: string) => { this.mailFilter = next; })
    if (this.inbox().length) {
      Column() {
        ForEach(this.inbox(), (mail: Mail, index: number) => {
          if (index > 0) {
            this.divider()
          }
          this.row(mail.subject, mail.sender + ' · ' + this.formatDay(mail.received), () => this.push('mail', mail.id))
        }, (mail: Mail) => mail.id)
      }.width('100%').borderRadius(20).backgroundColor(this.card())
    } else {
      Column({ space: 12 }) {
        Image($r('app.media.jojo_rest')).width(119).height(119).objectFit(ImageFit.Contain)
        Text(this.tr('暂无邮件', 'No email')).fontWeight(FontWeight.Bold).fontColor(this.ink()).fontSize(16)
        this.label(this.tr('粘贴邮件内容，在本机识别并整理求职进度。', 'Paste email to organize your job updates locally.'), 14, true)
        Button(this.tr('导入邮件', 'Import email')).backgroundColor(this.cta()).fontColor(Color.White)
          .fontSize(16).height(34).onClick(() => this.openForm('mail'))
      }.width('100%').padding({ top: 20 })
    }
  }


  private monthLabel(): string {
    return new Date(this.date + 'T12:00:00').toLocaleDateString(this.tr('zh-CN', 'en-US'), { month: 'long' });
  }

  private calendarRows(): string[][] {
    const selected = new Date(this.date + 'T12:00:00');
    if (!this.month) {
      const start = shiftDay(this.date, -((selected.getDay() + 6) % 7));
      return [[0, 1, 2, 3, 4, 5, 6].map((index: number) => shiftDay(start, index))];
    }
    const first = this.date.slice(0, 7) + '-01';
    const weekday = (new Date(first + 'T12:00:00').getDay() + 6) % 7;
    const start = shiftDay(first, -weekday);
    const weeks: string[][] = [];
    for (let begin = 0; begin < 42; begin += 7) {
      weeks.push([0, 1, 2, 3, 4, 5, 6].map((index: number) => shiftDay(start, begin + index)));
    }
    return weeks;
  }

  private moveCalendar(step: number): void {
    if (this.month) {
      const value = new Date(this.date.slice(0, 7) + '-01T12:00:00');
      value.setMonth(value.getMonth() + step);
      this.date = day(value);
    } else {
      this.date = shiftDay(this.date, 7 * step);
    }
  }

  private openCalendar(): void {
    this.date = day();
    this.month = this.split();
    this.push('calendar');
  }

  private removeInterview(id: string): void {
    this.confirm(this.tr('删除面试？', 'Delete interview?'),
      this.tr('已导出的系统日历副本请在系统中处理。', 'Manage any exported calendar copy in your calendar app.'),
      this.tr('删除', 'Delete'), () => {
        const data = copyLibrary(this.library);
        data.interviews = data.interviews.filter((item: Interview) => item.id !== id);
        if (this.change(data)) {
          this.pop();
        }
      });
  }

  private removeAction(id: string): void {
    this.confirm(this.tr('删除下一步？', 'Remove next action?'), this.tr('该事项将从日程移除。', 'This action will leave the calendar.'),
      this.tr('删除', 'Remove'), () => {
        const data = copyLibrary(this.library);
        const job = data.jobs.find((item: Job) => item.id === id);
        if (job) {
          job.nextAction = undefined;
          job.nextActionID = undefined;
          if (this.change(data)) {
            this.closeForm();
          }
        }
      });
  }

  @Builder
  agendaRow(item: AgendaItem) {
    this.optionRow(item.interview ? 'video' : 'clock', item.description, '', () => {
      if (item.interview) { this.push('interview', item.id); } else { this.openJob(item.jobId); }
    }, (item.date ? this.shortDay(item.date) + ' · ' : '') + item.title + (item.date === this.date && item.time ? ' · ' + item.time : ''))
  }

  @Builder
  calendarPage() {
    this.dateGrid()
    this.dayAgenda()
  }

  @Builder
  dateGrid() {
    Text(this.date.slice(0, 4)).fontColor(this.blue()).fontSize(15).fontWeight(FontWeight.Medium)
    Text(this.monthLabel()).fontSize(50).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%')
      .margin({ top: -8, bottom: -6 })
    this.segments([new Choice(this.tr('周视图', 'Week'), 'week'), new Choice(this.tr('月视图', 'Month'), 'month')],
      () => this.month ? 'month' : 'week', (next: string) => { this.month = next === 'month'; })
    Column({ space: 2 }) {
      Row() {
        this.glyph('back', this.tr('上一页', 'Previous'), () => this.moveCalendar(-1))
        Text(this.month ? this.monthLabel() : this.shortDay(this.calendarRows()[0][0]) + this.tr('至', ' – ') +
          this.shortDay(this.calendarRows()[0][6])).fontColor(this.muted()).layoutWeight(1)
          .textAlign(TextAlign.Center).fontSize(13).fontWeight(FontWeight.Medium)
        Button('›', { type: ButtonType.Circle }).fontSize(29).fontColor(this.blue()).backgroundColor(this.card())
          .width(44).height(44).border({ width: 1, color: this.line() })
          .accessibilityText(this.tr('下一页', 'Next')).onClick(() => this.moveCalendar(1))
      }.width('100%')
      Row() {
        ForEach(this.tr('一,二,三,四,五,六,日', 'Mon,Tue,Wed,Thu,Fri,Sat,Sun').split(','), (value: string) => {
          Text(value).fontSize(12).fontColor(this.muted()).textAlign(TextAlign.Center).layoutWeight(1)
        }, (value: string) => value)
      }.width('100%')
      ForEach(this.calendarRows(), (week: string[]) => {
        Row() {
          ForEach(week, (value: string) => {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 3 }) {
                Text(Number(value.slice(8)).toString()).fontWeight(FontWeight.Medium).fontSize(15).fontColor(this.date === value ? Color.White : this.ink())
                if (this.agenda().some((item: AgendaItem) => item.date === value)) {
                  Circle().width(4).height(4).fill(this.date === value ? Color.White : this.blue())
                }
              }
            }.layoutWeight(1).constraintSize({ minHeight: this.split() ? 61 : 44 }).padding(0).borderRadius(14)
              .backgroundColor(this.date === value ? this.cta() : Color.Transparent)
              .accessibilityText(this.formatDay(value)).onClick(() => { this.date = value; })
          }, (value: string) => value)
        }.width('100%')
      }, (week: string[]) => week[0])
    }.padding(9).backgroundColor(this.card()).borderRadius(20).width('100%')
      .border({ color: this.line(), width: 1 }).margin({ top: -5, bottom: 7 })
  }

  @Builder
  dayAgenda() {
    Row() {
      Text((this.date === day() ? this.tr('今天，', 'Today, ') : '') + this.shortDay(this.date))
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
      this.link(this.tr('回到今天', 'Today'), () => { this.date = day(); })
    }.width('100%')
    if (!this.agenda().some((item: AgendaItem) => item.date === this.date)) {
      this.label(this.tr('这段时间没有安排', 'No events scheduled'), 14, true)
    }
    Column() {
      ForEach(this.agenda().filter((item: AgendaItem) => item.date === this.date), (item: AgendaItem) => {
        this.agendaRow(item)
      }, (item: AgendaItem) => item.id)
    }.width('100%').borderRadius(20).backgroundColor(this.card())
    Text(this.tr('接下来', 'Up next')).fontWeight(FontWeight.Bold).fontSize(18).fontColor(this.ink())
    Column() {
      ForEach(this.agenda().filter((item: AgendaItem) => item.date > this.date), (item: AgendaItem) => {
        this.agendaRow(item)
      }, (item: AgendaItem) => item.id)
      if (!this.agenda().some((item: AgendaItem) => item.date > this.date)) {
        this.info(this.tr('暂无后续安排', 'No upcoming items'), '')
      }
    }.width('100%').borderRadius(20).backgroundColor(this.card())
    if (this.agenda().some((item: AgendaItem) => !item.date)) {
      this.section(this.tr('未排期', 'Unscheduled'))
      Column() {
        ForEach(this.agenda().filter((item: AgendaItem) => !item.date), (item: AgendaItem) => {
          this.agendaRow(item)
        }, (item: AgendaItem) => item.id)
      }.width('100%').borderRadius(20).backgroundColor(this.card())
    }
  }

  @Builder
  progressStrip(job: Job) {
    Row() {
      ForEach(['wishlist', 'applied', 'interviewing', 'offer'], (key: string, i: number) => {
        Column({ space: 4 }) {
          Stack() {
            Row() {
              Divider().layoutWeight(1).strokeWidth(1.5).color(i === 0 ? Color.Transparent :
                jobRank(job) <= 3 - i ? this.blue() : this.line())
              Divider().layoutWeight(1).strokeWidth(1.5).color(i === 3 ? Color.Transparent :
                jobRank(job) < 3 - i ? this.blue() : this.line())
            }.width('100%')
            Text(job.status === key ? '●' : jobRank(job) < 3 - i ? '✓' : '').fontSize(13)
              .textAlign(TextAlign.Center).fontColor(job.status === key ? Color.White : this.blue())
              .backgroundColor(job.status === key ? this.cta() : jobRank(job) < 3 - i ? this.selected() : this.bg())
              .border({ width: 1, color: this.line() }).width(22).height(22).borderRadius(11)
          }.width('100%')
          Text(this.tr(['收藏', '已投递', '面试中', 'Offer'][i], ['Saved', 'Applied', 'Interview', 'Offer'][i]))
            .fontSize(12).fontColor(job.status === key ? this.blue() : this.muted())
        }.layoutWeight(1)
      }, (key: string) => key)
    }.width('100%')
  }

  @Builder
  jobPage(job: Job) {
    Row({ space: 11 }) {
      this.initial(job, 57)
      Column({ space: 3 }) {
        Text(job.companyName).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.blue())
        Text(job.position).fontSize(21).fontWeight(FontWeight.Bold).fontColor(this.ink())
        this.label([job.location, job.salary].filter((item: string) => item.length > 0).join(' · '), 13, true)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }.width('100%')
    Column({ space: 13 }) {
      Row() {
        Text(this.tr('投递进度', 'Progress')).fontSize(15).fontColor(this.ink()).fontWeight(FontWeight.Medium).layoutWeight(1)
        this.badge(job)
      }.width('100%')
      this.progressStrip(job)
      if (job.isArchived) {
        this.label(this.tr('已归档', 'Archived'), 13, true)
      } else {
        Button(this.tr('更新进度', 'Update progress'), { type: ButtonType.Normal }).fontSize(15)
          .backgroundColor(this.cta()).fontColor(Color.White).borderRadius(14).height(43).width('100%')
          .onClick(() => this.openForm('stage', job.id))
      }
    }.width('100%').padding(13).backgroundColor(this.card()).borderRadius(20).border({ width: 1, color: this.line() })
    if (this.menu) {
      Column() {
        if (!job.isArchived) {
          this.row(this.tr('编辑职位', 'Edit job'), '', () => this.openForm('job', job.id))
          this.divider()
          this.row(job.isPinned ? this.tr('取消置顶', 'Unpin') : this.tr('置顶', 'Pin'), '', () => this.setJobFlag(job, 'pin'))
          this.divider()
        }
        this.row(job.isArchived ? this.tr('恢复职位', 'Restore job') : this.tr('归档职位', 'Archive job'), '',
          () => this.setJobFlag(job, 'archive'))
        this.divider()
        this.link(this.tr('删除职位', 'Delete job'), () => this.removeJob(job.id), true)
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
    }
    this.segments([new Choice(this.tr('进展', 'Progress'), 'progress'), new Choice(this.tr('岗位资料', 'Materials'), 'materials'),
      new Choice(this.tr('备注', 'Notes'), 'notes')], () => this.segment, (next: string) => { this.segment = next; })
    if (this.segment === 'progress') {
      this.jobProgress(job)
    } else if (this.segment === 'materials') {
      this.jobMaterials(job)
    } else {
      Column({ space: 8 }) {
        this.label(job.notes || this.tr('暂无备注', 'No notes'))
        if (!job.isArchived) {
          this.link(this.tr('编辑备注', 'Edit notes'), () => this.openForm('job', job.id))
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(this.card()).borderRadius(20)
    }
  }

  private future(job: Job): Interview[] {
    return this.library.interviews.filter((item: Interview) => item.jobId === job.id &&
      (item.status === 'scheduled' || item.status === 'rescheduled') && interviewStart(item) >= this.trackerNow)
      .sort((a: Interview, b: Interview) => interviewStart(a) - interviewStart(b));
  }

  @Builder
  jobProgress(job: Job) {
    Text(this.tr('下一步', 'Next action')).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink())
    Column() {
      ForEach(this.future(job), (item: Interview) => {
        this.optionRow('video', item.customTypeName || this.lookupName(item.type), '', () => this.push('interview', item.id),
          this.shortDay(item.date) + ' · ' + item.startTime)
      }, (item: Interview) => item.id)
    }.width('100%').borderRadius(17).backgroundColor(this.card())
    if (!job.isArchived || job.nextAction) {
      this.optionRow('clock', job.nextAction?.title || this.tr('给自己留一个具体的小目标', 'Set a next step'), '',
        () => { if (!job.isArchived) { this.openForm('action', job.id); } },
        job.nextAction?.isCompleted ? this.tr('已完成', 'Completed') : job.nextAction?.dueAt ?
          (Date.parse(job.nextAction.dueAt) < Date.now() ? this.tr('已逾期 · ', 'Overdue · ') : '') +
          this.formatDay(job.nextAction.dueAt) + ' · ' + this.localTime(job.nextAction.dueAt) : '')
    }
    this.divider()
    Row() {
      Text(this.tr('进展记录', 'History')).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
      if (!job.isArchived) {
        this.link(this.tr('添加面试', 'Add interview'), () => {
          this.date = day();
          this.openForm('interview', '', job.id);
        })
      }
    }.width('100%')
    Column({ space: 8 }) {
      if (!job.applicationEvents.length) {
        this.optionRow('clock', this.stageName(job.detailedStage), '', () => this.openCalendar(),
          this.formatDay(job.statusUpdatedAt || job.applicationDate || job.createdAt))
      }
      ForEach(this.library.interviews.filter((item: Interview) => item.jobId === job.id &&
        !this.future(job).some((next: Interview) => next.id === item.id))
        .sort((a: Interview, b: Interview) => interviewStart(b) - interviewStart(a)), (item: Interview) => {
        this.optionRow('calendar', item.customTypeName || this.lookupName(item.type), this.lookupName(item.status),
          () => this.push('interview', item.id), this.formatDay(item.date) + ' · ' + item.startTime)
        this.divider()
      }, (item: Interview) => JSON.stringify(item))
      ForEach(job.applicationEvents.slice().sort((a: Event, b: Event) => eventOrder(b, a)), (event: Event) => {
        this.info(event.stage ? this.stageName(event.stage) : event.summary ?? this.tr('记录更新', 'Activity'),
          this.formatDay(event.occurredAt))
        if (event.stage && event.summary) {
          Text(event.summary).fontSize(13).fontColor(this.muted()).padding({ left: 14, right: 14, bottom: 12 })
        }
        this.divider()
      }, (event: Event) => event.id)
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.card()).borderRadius(20)
  }

  @Builder
  jobMaterials(job: Job) {
    Column() {
      if (job.selectedResumeId || job.resumeVersionID) {
        this.row(this.tr('已关联简历', 'Linked resume'), this.resume(job.resumeVersionID ?? job.selectedResumeId ?? '')?.name ??
          this.tr('文件缺失', 'Missing file'), () => this.showJobResume(job))
      } else {
        this.info(this.tr('简历', 'Resume'), this.tr('暂无关联', 'Unlinked'))
      }
      if (!job.isArchived) {
        this.link(this.tr('管理关联', 'Manage link'), () => this.openForm('job', job.id))
      }
      this.divider()
      this.info(this.tr('职位来源', 'Source'), this.lookupName(job.sourceType))
      if (job.jobUrl) {
        this.row(this.tr('打开职位链接', 'Open job link'), job.jobUrl, () => this.openLink(job.jobUrl))
      }
      if (job.contactPerson || job.contactEmail || job.contactPhone) {
        this.info(this.tr('联系人', 'Contact'), [job.contactPerson, job.contactEmail, job.contactPhone].filter((part: string) => !!part).join('\n'))
      }
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    this.section(this.tr('职位描述', 'Job description'))
    Column({ space: 9 }) {
      this.label(job.description || this.tr('暂无文本', 'No description'), 15)
      ForEach(job.descriptionImagePaths, (path: string, index: number) => {
        this.row(this.tr('图片 ', 'Image ') + (index + 1).toString(), '', () => this.push('image', path))
        Image(this.files?.uri(path) ?? '').width('100%').height(130).objectFit(ImageFit.Contain)
          .accessibilityText(this.tr('职位描述图片', 'Job description image')).onClick(() => this.push('image', path))
      }, (path: string) => path)
      if (!job.isArchived) {
        this.link(this.tr('编辑职位描述', 'Edit description'), () => this.openForm('job', job.id))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(this.card()).borderRadius(20)
    if (job.jobDescriptionSnapshot) {
      this.section(this.tr('导入快照', 'Imported snapshot'))
      Column({ space: 8 }) {
        this.label(job.jobDescriptionSnapshot ?? '')
        if (!job.isArchived) {
          this.link(this.tr('删除快照', 'Remove snapshot'), () => this.removeSnapshot(job.id), true)
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(this.card()).borderRadius(20)
    }
  }

  private showJobResume(job: Job): void {
    const resume = this.resume(job.resumeVersionID ?? job.selectedResumeId ?? '');
    if (resume) {
      this.openResume(resume);
    } else {
      this.toast(this.tr('简历文件缺失', 'Resume file is missing'));
    }
  }

  private removeSnapshot(id: string): void {
    this.confirm(this.tr('删除导入快照？', 'Delete imported snapshot?'), this.tr('当前职位描述会保留。', 'The current job description will stay.'),
      this.tr('删除', 'Delete'), () => {
        const data = copyLibrary(this.library);
        const job = data.jobs.find((item: Job) => item.id === id);
        if (job) {
          job.jobDescriptionSnapshot = undefined;
          job.snapshotCapturedAt = undefined;
          this.change(data);
        }
      });
  }

  private async addToCalendar(item: Interview): Promise<void> {
    const job = this.job(item.jobId);
    if (!job || this.busy) {
      return;
    }
    if (item.isAddedToCalendar) {
      this.toast(this.tr('此面试已添加到系统日历，请到日历查看。', 'This interview is already in your calendar.'));
      return;
    }
    this.busy = true;
    try {
      const date = localDay(item.date);
      const event: calendarManager.Event = {
        type: calendarManager.EventType.NORMAL,
        title: job.companyName + ' · ' + job.position,
        startTime: Date.parse(timestamp(date, item.startTime)),
        endTime: Date.parse(timestamp(date, item.endTime)),
        location: { location: item.location },
        description: item.notes
      };
      const id = await calendarManager.getCalendarManager(this.context()).editEvent(event);
      if (id > 0) {
        const next = copyLibrary(this.library);
        const saved = next.interviews.find((record: Interview) => record.id === item.id);
        if (saved) {
          saved.isAddedToCalendar = true;
          if (!this.change(next)) {
            this.toast(this.tr('系统日历已保存，请检查日历后再添加。', 'The system calendar saved this event. Check it before adding again.'));
          }
        }
      }
    } catch (error) {
      this.toast(this.tr('系统日历不可用，可导出 .ics 文件。', 'Calendar is unavailable. Export an .ics file instead.'));
    } finally {
      this.busy = false;
    }
  }

  private exportInterview(item: Interview): void {
    const job = this.job(item.jobId);
    if (job) {
      this.saveExternal('Interview-' + localDay(item.date) + '.ics', calendarFile(item, job));
    }
  }

  @Builder
  interviewPage(item: Interview) {
    Column({ space: 7 }) {
      Text(this.formatDay(item.date)).fontColor('#EAF5FF').fontSize(15)
      Text(item.startTime).fontColor(Color.White).fontSize(53).fontWeight(FontWeight.Bold)
      Text(item.startTime + '–' + item.endTime).fontColor('#EAF5FF').fontSize(16)
      Text((this.job(item.jobId)?.companyName ?? item.companyName) + ' · ' + (this.job(item.jobId)?.position ?? item.jobTitle))
        .fontColor(Color.White).fontSize(17)
    }.width('100%').alignItems(HorizontalAlign.Start).padding(20).borderRadius(22)
      .linearGradient({ angle: 120, colors: [['#0E2D66', 0], ['#1769D0', 1]] })
    Column() {
      this.info(this.tr('面试形式', 'Format'), item.customTypeName || this.lookupName(item.type))
      if (item.location) {
        this.row(this.tr('地点或会议链接', 'Location or meeting link'), item.location, () => {
          if (validLink(item.location)) { this.openLink(item.location); } else { this.copyText(item.location); }
        })
      }
      this.divider()
      this.info(this.tr('面试状态', 'Status'), this.lookupName(item.status))
      if (!this.job(item.jobId)?.isArchived) {
        this.link(item.isAddedToCalendar ? this.tr('已加入系统日历', 'Added to calendar') :
          this.tr('加入系统日历', 'Add to system calendar'), () => this.addToCalendar(item))
      }
      this.link(this.tr('导出到日历文件', 'Export calendar file'), () => this.exportInterview(item))
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.card()).borderRadius(20)
    this.section(this.tr('准备事项与备注', 'Preparation and notes'))
    Column() {
      this.label(item.notes || this.tr('暂无备注', 'No notes'))
    }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(this.card()).borderRadius(17)
    this.section(this.tr('复盘与反馈', 'Reflection and feedback'))
    Column() {
      if (item.feedback) { this.info(this.tr('反馈', 'Feedback'), item.feedback) }
      if (item.reflectionQuestions) { this.info(this.tr('问题', 'Questions'), item.reflectionQuestions) }
      if (item.reflectionPreparation) { this.info(this.tr('下次准备', 'Prepare for next time'), item.reflectionPreparation) }
      if (!this.job(item.jobId)?.isArchived) {
        this.link(this.tr('记录或编辑反馈', 'Write or edit reflection'), () => this.openForm('review', item.id))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.card()).borderRadius(17)
    this.section(this.tr('面试结果', 'Interview result'))
    Column() {
      this.info(this.tr('结果', 'Result'), this.lookupName(item.result))
      if (!this.job(item.jobId)?.isArchived) {
        this.link(this.tr('更新面试状态与结果', 'Update status and result'), () => this.openForm('interviewState', item.id))
        this.divider()
        this.link(this.tr('删除这场面试', 'Delete interview'), () => this.removeInterview(item.id), true)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.card()).borderRadius(17)
  }

  @Builder
  mailPage(mail: Mail, candidate: boolean) {
    Column({ space: 8 }) {
      this.heading(mail.subject)
      this.label(mail.sender, 14)
      this.label(this.formatDay(mail.received) + ' · ' + this.localTime(mail.received), 13, true)
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.card()).borderRadius(20).padding(16)
    if (candidate) {
      Column() {
        this.info(this.tr('建议事件', 'Suggested update'), mail.reschedule ? this.tr('面试改期', 'Reschedule interview') : this.stageName(mail.proposed))
        this.info(this.tr('建议匹配', 'Suggested match'), this.suggest(mail).map((job: Job) => job.companyName + ' · ' + job.position).join('\n') ||
          this.tr('暂无匹配', 'No match'))
        this.row(this.tr('查看邮件原文', 'Read original email'), '', () => this.push('mail', mail.id))
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
      if (mail.state === 'pending') {
        this.primary(this.tr('选择职位并确认', 'Choose a job and confirm'), () => this.openForm('confirmMail', mail.id))
        this.link(this.tr('忽略建议', 'Ignore suggestion'), () => this.mailState(mail, 'ignored'))
        this.link(this.tr('标记为非求职邮件', 'Mark as unrelated'), () => this.mailState(mail, 'nonJob'))
      }
    } else {
      Column() {
        Text(mail.body).fontSize(16).fontColor(this.ink()).width('100%').copyOption(CopyOptions.LocalDevice)
      }.width('100%').padding(16).backgroundColor(this.card()).borderRadius(20)
      if (mail.state === 'pending') {
        this.primary(this.tr('确认建议', 'Review suggestion'), () => this.push('candidate', mail.id))
      }
    }
  }


  private chooseDate(index: number): void {
    const raw = this.val(index);
    DatePickerDialog.show({
      selected: validDay(raw) ? new Date(raw + 'T12:00:00') : new Date(),
      onDateAccept: (value: Date) => this.put(index, day(value))
    });
  }

  private chooseTime(index: number): void {
    const time = validTime(this.val(index)) ? this.val(index) : '09:00';
    TimePickerDialog.show({
      selected: new Date('2000-01-01T' + time + ':00'),
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult) => this.put(index, pad(value.hour) + ':' + pad(value.minute))
    });
  }

  @Builder
  dateField(index: number, title: string, optionalDate: boolean = false) {
    Row() {
      Text(title).fontColor(this.muted()).fontSize(14).layoutWeight(1)
      this.link(this.val(index) ? this.formatDay(this.val(index)) : this.tr('选择日期', 'Choose date'),
        () => this.chooseDate(index))
      if (optionalDate && this.val(index)) {
        this.link(this.tr('清除', 'Clear'), () => this.put(index, ''))
      }
    }.width('100%').constraintSize({ minHeight: 55 }).padding({ left: 12, right: 5 })
      .backgroundColor(this.card()).borderRadius(16)
  }

  @Builder
  timeField(index: number, title: string) {
    Row() {
      Text(title).fontColor(this.muted()).fontSize(14).layoutWeight(1)
      this.link(this.val(index), () => this.chooseTime(index))
    }.width('100%').constraintSize({ minHeight: 55 }).padding({ left: 12, right: 5 })
      .backgroundColor(this.card()).borderRadius(16)
  }

  @Builder
  field(index: number, title: string, hint: string = '', multiline: boolean = false) {
    Column({ space: 4 }) {
      Text(title).fontColor(this.muted()).fontSize(13).width('100%')
      if (multiline) {
        TextArea({ text: this.val(index), placeholder: hint }).fontSize(16).fontColor(this.ink())
          .placeholderColor(this.muted()).width('100%').constraintSize({ minHeight: 114 })
          .maxLength(index === 2 && this.formType === 'mail' ? 1048576 : 65536)
          .backgroundColor(this.control()).onChange((value: string) => this.put(index, value))
      } else {
        TextInput({ text: this.val(index), placeholder: hint }).fontSize(16).fontColor(this.ink())
          .placeholderColor(this.muted()).width('100%').constraintSize({ minHeight: 44 })
          .backgroundColor(this.control()).onChange((value: string) => this.put(index, value))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  private chooseIndex(items: Choice[], current: string): number {
    return Math.max(0, items.findIndex((item: Choice) => item.value === current));
  }

  @Builder
  selectField(title: string, options: Choice[], current: string, action: (choice: string) => void) {
    Column({ space: 5 }) {
      Text(title).fontSize(13).fontColor(this.muted()).width('100%')
      if (options.length) {
        Select(options.map((item: Choice) => ({ value: item.label } as SelectOption)))
          .selected(this.chooseIndex(options, current))
          .value(options[this.chooseIndex(options, current)].label)
          .font({ size: 15 }).fontColor(this.ink()).backgroundColor(this.control())
          .constraintSize({ minHeight: 44 }).width('100%')
          .onSelect((index: number) => action(options[index].value))
      }
    }.alignItems(HorizontalAlign.Start).width('100%')
  }

  private workflowChoices(): Choice[] {
    return this.choices(['international', 'chinaCampus']).concat(this.library.workflows.map((item: Workflow) =>
      new Choice(item.name, item.id)));
  }

  private resumeChoices(): Choice[] {
    return [new Choice(this.tr('不关联', 'Unlinked'), '')].concat(this.library.resumes.map((item: Resume) => new Choice(item.name, item.id)));
  }

  private mailJobChoices(): Choice[] {
    const choices = [new Choice(this.tr('请选择职位', 'Choose job'), '')];
    if (!this.mail(this.route().id)?.reschedule) {
      choices.push(new Choice(this.tr('确认创建新职位', 'Create new job'), 'new'));
    }
    return choices.concat(this.library.jobs.filter((item: Job) => !item.isArchived)
      .map((item: Job) => new Choice(item.companyName + ' · ' + item.position, item.id)));
  }

  private mailInterviewChoices(): Choice[] {
    return [new Choice(this.tr('请选择面试', 'Choose interview'), '')].concat(this.library.interviews
      .filter((item: Interview) => item.jobId === this.val(0) && item.status !== 'canceled')
      .map((item: Interview) => new Choice(this.formatDay(item.date) + ' · ' + item.startTime + '–' + item.endTime, item.id)));
  }

  @Builder
  roleBasics() {
      if (!this.route().id) {
        this.smallIcon('home')
        Text(this.tr('添加岗位', 'Add job')).fontSize(25).fontWeight(FontWeight.Bold).fontColor(this.ink())
        this.label(this.tr('记录职位信息并跟进进度。', 'Save a role and track progress.'), 14, true)
      }
      this.section(this.tr('基本信息', 'Basics'))
      Column({ space: 16 }) {
        this.field(0, this.tr('公司名称', 'Company'), this.tr('请输入公司名称', 'Company name'))
        this.divider()
        this.field(1, this.tr('职位名称', 'Job title'), this.tr('请输入职位名称', 'Job title'))
      }.width('100%').padding(15).backgroundColor(this.card()).borderRadius(22)
      this.label(this.tr('公司名称和职位为必填项，其他信息可以稍后补充。', 'Company and job title are required.'), 12, true)
      this.section(this.tr('申请进度', 'Progress'))
      this.selectField(this.tr('流程', 'Workflow'), this.workflowChoices(), this.val(13), (value: string) => {
        this.put(13, value);
        this.put(15, this.library.workflows.find((item: Workflow) => item.id === value)?.stages[0]?.id ?? '');
        if (!this.stageChoices(value).some((item: Choice) => item.value === this.val(2))) {
          this.put(2, 'saved');
        }
      })
      this.selectField(this.tr('阶段', 'Stage'), this.stageChoices(this.val(13)),
        this.val(15) || this.val(2), (value: string) => {
          if (this.library.workflows.some((item: Workflow) => item.id === this.val(13))) { this.put(15, value); } else { this.put(2, value); }
        })
      this.dateField(3, this.tr('投递日期（可选）', 'Application date (optional)'), true)
      this.section(this.tr('薪资与地点', 'Salary and location'))
      this.field(4, this.tr('薪资', 'Salary'))
      this.field(5, this.tr('地点', 'Location'))
  }

  @Builder
  roleDetails() {
      this.section(this.tr('来源与材料', 'Source and materials'))
      this.selectField(this.tr('来源', 'Source'), this.choices(SOURCES), this.val(6), (value: string) => this.put(6, value))
      this.selectField(this.tr('简历', 'Resume'), this.resumeChoices(), this.val(14), (value: string) => this.put(14, value))
      this.field(7, this.tr('职位链接', 'Job link'), 'https://')
      this.row(this.tr('编辑 JD 文本', 'Edit job description'), this.val(8).slice(0, 110), () => {
        this.originalDescription = this.val(8);
        this.jdEditing = true;
      })
      ForEach(this.pictures, (path: string, index: number) => {
        Column() {
          Image(this.files?.uri(path) ?? '').width('100%').height(160).objectFit(ImageFit.Contain)
            .accessibilityText(this.tr('职位描述图片', 'Job description image'))
          Flex({ wrap: FlexWrap.Wrap }) {
            this.link(this.tr('前移', 'Move earlier'), () => this.movePicture(index, -1))
            this.link(this.tr('后移', 'Move later'), () => this.movePicture(index, 1))
            this.link(this.tr('移除', 'Remove'), () => { this.pictures = this.pictures.filter((name: string) => name !== path); }, true)
          }
        }.width('100%')
      }, (path: string) => path)
      if (this.pictures.length < 5) {
        Flex({ wrap: FlexWrap.Wrap }) {
          this.link(this.tr('从相册选图', 'Choose from gallery'), () => this.addPicture('gallery', false))
          this.link(this.tr('从文件选图', 'Choose image file'), () => this.addPicture('file', false))
        }
      }
      this.field(9, this.tr('备注', 'Notes'), '', true)
      this.section(this.tr('联系人', 'Contact'))
      this.field(10, this.tr('姓名', 'Name'))
      this.field(11, this.tr('电子邮箱', 'Email'))
      this.field(12, this.tr('电话', 'Phone'))
  }

  @Builder
  formFields() {
    if (this.formType === 'job') {
      if (this.split() && this.availableWidth >= 940) {
        Row({ space: 26 }) {
          Column({ space: 12 }) {
            this.roleBasics()
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Column({ space: 12 }) {
            this.roleDetails()
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        this.roleBasics()
        this.roleDetails()
      }
    } else if (this.formType === 'clip') {
      this.field(0, this.tr('公司', 'Company'))
      this.field(1, this.tr('职位', 'Job title'))
      this.field(2, this.tr('粘贴职位描述', 'Paste job description'), '', true)
      this.field(3, this.tr('来源链接（可选）', 'Source link (optional)'), 'https://')
      if (this.pictures.length < 5) {
        this.link(this.tr('选择图片文件', 'Choose image file'), () => this.addPicture('file', false))
      }
      ForEach(this.pictures, (picture: string) => {
        Image(this.files?.uri(picture) ?? '').width('100%').height(160).objectFit(ImageFit.Contain)
          .accessibilityText(this.tr('分享图片', 'Shared image'))
      }, (picture: string) => picture)
    } else if (this.formType === 'stage') {
      this.selectField(this.tr('更新到', 'Change to'), this.stageChoices(this.job(this.route().id)?.customWorkflowID ??
        this.job(this.route().id)?.workflowTemplateID), this.val(0), (value: string) => this.put(0, value))
      this.dateField(1, this.tr('生效日期', 'Effective date'))
      this.field(2, this.tr('进度备注', 'Progress note'), '', true)
    } else if (this.formType === 'action') {
      this.field(0, this.tr('行动内容', 'Action'), '', true)
      this.dateField(1, this.tr('截止日期（可选）', 'Due date (optional)'), true)
      if (this.val(1)) {
        this.timeField(2, this.tr('截止时间', 'Due time'))
        this.selectField(this.tr('提前提醒', 'Reminder lead time'), [new Choice(this.tr('无', 'None'), '0'),
          new Choice(this.tr('提前 1 小时', '1 hour before'), '3600'), new Choice(this.tr('提前 1 天', '1 day before'), '86400')],
          this.val(3), (value: string) => this.put(3, value))
        this.label(this.tr('此设备仅在应用内显示截止时间。', 'Due dates appear in the app.'), 13, true)
      }
      Row() {
        Text(this.tr('已完成', 'Completed')).fontColor(this.ink()).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.val(4) === 'yes' })
          .selectedColor(this.cta()).onChange((on: boolean) => this.put(4, on ? 'yes' : 'no'))
      }.width('100%').constraintSize({ minHeight: 48 })
      if (this.job(this.route().id)?.nextAction) {
        this.link(this.tr('删除下一步', 'Remove next action'), () => this.removeAction(this.route().id), true)
      }
    } else if (this.formType === 'interview') {
      this.info(this.tr('公司', 'Company'), this.job(this.route().parent)?.companyName ?? '')
      this.info(this.tr('职位', 'Job title'), this.job(this.route().parent)?.position ?? '')
      this.section(this.tr('面试时间', 'Schedule'))
      this.dateField(0, this.tr('日期', 'Date'))
      this.timeField(1, this.tr('开始时间', 'Start time'))
      this.timeField(2, this.tr('结束时间', 'End time'))
      this.section(this.tr('面试形式', 'Format'))
      this.selectField(this.tr('类型', 'Type'), this.choices(INTERVIEW_TYPES), this.val(3), (value: string) => this.put(3, value))
      this.field(4, this.tr('自定义形式（可选）', 'Custom format (optional)'))
      this.field(5, this.tr('地点或会议链接', 'Location or meeting link'))
      this.field(6, this.tr('准备事项与备注', 'Preparation and notes'), '', true)
    } else if (this.formType === 'interviewState') {
      this.selectField(this.tr('面试状态', 'Status'), this.choices(INTERVIEW_STATES), this.val(0), (value: string) => this.put(0, value))
      this.selectField(this.tr('面试结果', 'Result'), this.choices(RESULTS), this.val(1), (value: string) => this.put(1, value))
    } else if (this.formType === 'review') {
      this.field(0, this.tr('反馈', 'Feedback'), '', true)
      this.field(1, this.tr('面试问题', 'Interview questions'), '', true)
      this.field(2, this.tr('下次准备', 'Prepare for next time'), '', true)
    } else if (this.formType === 'mail') {
      this.field(0, this.tr('发件人', 'Sender'))
      this.field(1, this.tr('主题', 'Subject'))
      this.field(2, this.tr('正文', 'Body'), this.tr('在此粘贴邮件正文', 'Paste the email body'), true)
      this.dateField(3, this.tr('收到日期', 'Received date'))
    } else if (this.formType === 'confirmMail') {
      this.selectField(this.tr('关联职位', 'Link to job'), this.mailJobChoices(), this.val(0), (value: string) => {
        this.put(0, value);
        this.put(3, '');
      })
      if (this.val(0) === 'new') {
        this.field(1, this.tr('公司', 'Company'))
        this.field(2, this.tr('职位', 'Job title'))
      }
      if (this.mail(this.route().id)?.reschedule && this.val(0)) {
        this.selectField(this.tr('需要改期的面试', 'Interview to reschedule'), this.mailInterviewChoices(), this.val(3),
          (value: string) => this.put(3, value))
        if (this.record(this.val(3))) {
          this.info(this.tr('原面试时间', 'Original time'), this.formatDay(this.record(this.val(3))?.date ?? '') + ' · ' +
            (this.record(this.val(3))?.startTime ?? '') + '–' + (this.record(this.val(3))?.endTime ?? ''))
        }
        this.dateField(4, this.tr('新日期', 'New date'))
        this.timeField(5, this.tr('新开始时间', 'New start time'))
        this.timeField(6, this.tr('新结束时间', 'New end time'))
      }
    } else if (this.formType === 'profile') {
      this.field(0, this.tr('姓名', 'Name'))
      this.field(1, this.tr('个人简介', 'Headline'), '', true)
    } else if (this.formType === 'intention') {
      if (this.val(9)) {
        Image(this.files?.uri(this.val(9)) ?? '').width(100).height(100).borderRadius(50).objectFit(ImageFit.Cover)
          .accessibilityText(this.tr('头像', 'Avatar'))
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        this.link(this.tr('拍照', 'Take photo'), () => this.addPicture('camera', true))
        this.link(this.tr('从相册选择', 'Choose from gallery'), () => this.addPicture('gallery', true))
        if (this.val(9)) { this.link(this.tr('移除头像', 'Remove avatar'), () => this.put(9, ''), true) }
      }
      this.field(0, this.tr('意向职位', 'Target role'))
      this.row(this.tr('意向城市', 'Target cities'), this.val(1), () => this.editOptions(1))
      this.selectField(this.tr('薪资预设', 'Salary preset'), [new Choice(this.tr('自定义', 'Custom'), ''),
        new Choice(this.tr('面议', 'Negotiable'), '0–0')].concat(['3–5', '5–10', '10–15', '15–20', '20–25',
          '25–30', '30–40', '40–50', '50–100'].map((range: string) => new Choice(range + 'K', range))),
        this.val(2) + '–' + this.val(3), (value: string) => {
          if (value) {
            const range = value.split('–');
            this.put(2, range[0]);
            this.put(3, range[1]);
          }
        })
      this.field(2, this.tr('最低薪资（K）', 'Minimum salary (K)'))
      this.field(3, this.tr('最高薪资（K）', 'Maximum salary (K)'))
      this.selectField(this.tr('求职状态', 'Availability'), [new Choice(this.tr('未设置', 'Unset'), ''),
        new Choice(this.tr('积极求职', 'Looking'), 'looking'), new Choice(this.tr('考虑机会', 'Open'), 'open'),
        new Choice(this.tr('暂缓求职', 'Paused'), 'paused')], this.val(4), (value: string) => this.put(4, value))
      this.section(this.tr('高级意向', 'More preferences'))
      this.row(this.tr('行业', 'Industries'), this.val(5), () => this.editOptions(5))
      this.selectField(this.tr('工作类型', 'Work type'), [new Choice(this.tr('未设置', 'Unset'), ''),
        new Choice(this.tr('全职', 'Full time'), 'full_time'), new Choice(this.tr('兼职', 'Part time'), 'part_time'),
        new Choice(this.tr('实习', 'Internship'), 'internship'), new Choice(this.tr('自由职业', 'Freelance'), 'freelance')],
        this.val(6), (value: string) => this.put(6, value))
      this.selectField(this.tr('工作经验', 'Experience'), [new Choice(this.tr('未设置', 'Unset'), ''),
        new Choice(this.tr('在校生', 'Student'), 'student'), new Choice(this.tr('应届生', 'New graduate'), 'fresh'),
        new Choice(this.tr('1–3 年', '1–3 years'), 'junior'), new Choice(this.tr('3–5 年', '3–5 years'), 'mid'),
        new Choice(this.tr('5–10 年', '5–10 years'), 'senior'), new Choice(this.tr('10 年以上', '10+ years'), 'expert')],
        this.val(7), (value: string) => this.put(7, value))
      this.selectField(this.tr('学历', 'Education'), [new Choice(this.tr('未设置', 'Unset'), ''),
        new Choice(this.tr('高中', 'High school'), 'high_school'), new Choice(this.tr('大专', 'Associate'), 'associate'),
        new Choice(this.tr('本科', 'Bachelor'), 'bachelor'), new Choice(this.tr('硕士', 'Master'), 'master'),
        new Choice(this.tr('博士', 'Doctorate'), 'phd'), new Choice(this.tr('不限', 'Any'), 'unlimited')],
        this.val(8), (value: string) => this.put(8, value))
    } else if (this.formType === 'resume') {
      this.field(0, this.tr('简历名称', 'Resume name'))
      this.row(this.resumeDraft.filePath ? this.tr('替换文件', 'Replace file') : this.tr('选择 PDF 或 TXT', 'Choose a PDF or TXT'),
        this.resumeDraft.originalFileName, () => this.chooseResume())
    } else if (this.formType === 'workflow') {
      this.field(0, this.tr('流程名称', 'Workflow name'))
      this.field(1, this.tr('阶段（每行：名称|内建阶段）', 'Stages (one per line: name|built-in stage)'), '', true)
      this.label(STAGES.map((stage: Stage) => stage.id).join(' · '), 13, true)
    }
  }

  private editOptions(index: number): void {
    this.optionBefore = this.val(index);
    this.optionQuery = '';
    this.optionIndex = index;
  }

  private optionTitle(): string {
    return this.optionIndex === 1 ? this.tr('选择意向城市', 'Choose target cities') : this.tr('选择行业', 'Choose industries');
  }

  private chosenOptions(): string[] {
    return this.val(this.optionIndex).split(/[,，]/).map((value: string) => value.trim()).filter((value: string) => !!value);
  }

  private visibleOptions(): string[] {
    const defaults = this.optionIndex === 1 ? this.tr('远程,北京,上海,广州,深圳,杭州,成都,南京,武汉,西安,苏州',
      'Remote,Beijing,Shanghai,Guangzhou,Shenzhen,Hangzhou,Chengdu,Nanjing,Wuhan,Xi’an,Suzhou')
      : this.tr('互联网,软件,金融,教育,制造,医疗,消费品,设计', 'Internet,Software,Finance,Education,Manufacturing,Healthcare,Consumer goods,Design');
    const search = this.optionQuery.trim().toLowerCase();
    return Array.from(new Set(defaults.split(',').concat(this.chosenOptions())))
      .filter((option: string) => option.toLowerCase().includes(search));
  }

  private toggleOption(item: string): void {
    const chosen = this.chosenOptions();
    if (chosen.includes(item)) {
      this.put(this.optionIndex, chosen.filter((value: string) => value !== item).join(', '));
    } else if (chosen.length < (this.optionIndex === 1 ? 3 : 2)) {
      this.put(this.optionIndex, chosen.concat([item]).join(', '));
      this.optionQuery = '';
    } else {
      this.toast(this.tr('已达到选择上限', 'Selection limit reached'));
    }
  }

  @Builder
  optionPage() {
    Search({ value: this.optionQuery, placeholder: this.tr('搜索或输入自定义选项', 'Search or enter a custom option') })
      .fontColor(this.ink()).placeholderColor(this.muted()).backgroundColor(this.control())
      .borderRadius(14).height(42).width('100%').margin({ bottom: -10, top: -6 })
      .onChange((value: string) => { this.optionQuery = value; })
    Text(this.chosenOptions().length.toString() + ' / ' + (this.optionIndex === 1 ? '3' : '2'))
      .fontSize(13).fontColor(this.muted())
    Column() {
      ForEach(this.visibleOptions(), (item: string) => {
        Row({ space: 10 }) {
          Text(item).fontColor(this.ink()).fontSize(16).layoutWeight(1)
          if (this.chosenOptions().includes(item)) {
            Text(this.tr('已选中', 'Selected')).fontSize(14).fontColor(this.blue())
          }
        }.width('100%').constraintSize({ minHeight: 50 }).padding({ left: 16, right: 16 })
          .backgroundColor(this.chosenOptions().includes(item) ? this.selected() : this.card())
          .accessibilitySelected(this.chosenOptions().includes(item)).onClick(() => this.toggleOption(item))
        this.divider()
      }, (item: string) => item + ':' + String(this.chosenOptions().includes(item)))
      if (this.optionQuery.trim() && !/[,，]/.test(this.optionQuery) && !this.visibleOptions().includes(this.optionQuery.trim())) {
        Text(this.tr('添加自定义选项 ', 'Add custom option ') + this.optionQuery.trim()).fontSize(16).fontColor(this.blue())
          .width('100%').padding(16).onClick(() => this.toggleOption(this.optionQuery.trim()))
      }
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  private saveOrReturnDraft(): void {
    if (this.jdEditing) {
      this.jdEditing = false;
    } else if (this.optionIndex >= 0) {
      this.optionIndex = -1;
    } else {
      this.saveForm();
    }
  }

  private formTitle(): string {
    switch (this.formType) {
      case 'job': return this.route().id ? this.tr('编辑职位', 'Edit job') : this.tr('添加岗位', 'Add job');
      case 'clip': return this.tr('粘贴职位', 'Paste a job');
      case 'stage': return this.tr('更新求职进度', 'Update progress');
      case 'action': return this.tr('下一步', 'Next action');
      case 'interview': return this.route().id ? this.tr('编辑面试', 'Edit interview') : this.tr('添加面试', 'Add interview');
      case 'review': return this.tr('面试复盘', 'Interview reflection');
      case 'interviewState': return this.tr('面试状态与结果', 'Interview status and result');
      case 'mail': return this.tr('粘贴邮件', 'Paste email');
      case 'confirmMail': return this.tr('确认邮件建议', 'Confirm email update');
      case 'profile': return this.tr('编辑资料', 'Edit profile');
      case 'intention': return this.tr('求职意向', 'Job preferences');
      case 'resume': return this.route().id ? this.tr('编辑简历', 'Edit resume') : this.tr('添加简历', 'Add resume');
      case 'workflow': return this.route().id ? this.tr('编辑流程', 'Edit workflow') : this.tr('添加流程', 'Add workflow');
      default: return '';
    }
  }

  private adding(): boolean {
    return this.formType === 'job' && !this.route().id && !this.jdEditing && this.optionIndex < 0;
  }

  @Builder
  formPage() {
    Column() {
      if (this.adding()) {
        Row() {
          Text(this.formTitle()).fontWeight(FontWeight.Bold).fontSize(18).fontColor(this.ink()).layoutWeight(1)
          this.glyph('close', this.tr('取消', 'Cancel'), () => this.back())
        }.width('100%').padding({ left: 20, right: 20, top: 12, bottom: 26 })
      } else {
      Row({ space: 6 }) {
        this.link(this.tr('取消', 'Cancel'), () => this.back())
        Text(this.jdEditing ? this.tr('职位描述', 'Job description') : this.optionIndex >= 0 ? this.optionTitle() : this.formTitle()).fontWeight(FontWeight.Bold).fontSize(17).fontColor(this.ink())
          .textAlign(TextAlign.Center).layoutWeight(1)
        if (this.jdEditing || this.optionIndex >= 0) {
          this.link(this.tr('完成', 'Done'), () => this.saveOrReturnDraft())
        } else {
          this.link(this.tr('保存', 'Save'), () => this.saveOrReturnDraft())
        }
      }.width('100%').constraintSize({ minHeight: 53 }).padding({ left: 10, right: 10 })
      }
      Scroll() {
        Column({ space: 13 }) {
          if (this.jdEditing) {
            this.field(8, this.tr('职位描述', 'Job description'), '', true)
          } else if (this.optionIndex >= 0) {
            this.optionPage()
          } else {
            this.formFields()
          }
          if (this.error) {
            Text(this.error).fontSize(14).fontColor(this.red()).width('100%')
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 20, right: 20, top: 6, bottom: 14 })
      }.layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off).width('100%')
      Column() {
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(this.red()).width('100%')
        }
        if (this.adding()) {
          Button(this.tr('添加记录', 'Add record'), { type: ButtonType.Normal }).backgroundColor(this.cta())
            .fontColor(Color.White).fontSize(15).height(44).width('100%').borderRadius(15)
            .enabled(!this.busy && !!this.val(0).trim() && !!this.val(1).trim()).onClick(() => this.saveOrReturnDraft())
        } else if (this.jdEditing || this.optionIndex >= 0) {
          this.primary(this.tr('完成', 'Done'), () => this.saveOrReturnDraft())
        } else {
          this.primary(this.tr('保存', 'Save'), () => this.saveOrReturnDraft())
        }
      }.width('100%').padding({ left: 20, right: 20, top: 8, bottom: 12 }).backgroundColor(this.bg())
    }.width('100%').height('100%').backgroundColor(this.bg())
  }


  private metricName(metric: string): string {
    switch (metric) {
      case 'applied': return this.tr('投递', 'Applied');
      case 'replied': return this.tr('回复', 'Replies');
      case 'interview': return this.tr('面试', 'Interviews');
      case 'offer': return 'Offer';
      default: return '';
    }
  }

  private dimensionName(value: string): string {
    switch (value) {
      case 'location': return this.tr('地点', 'Location');
      case 'position': return this.tr('职位', 'Role');
      case 'source': return this.tr('来源', 'Source');
      default: return this.tr('简历', 'Resume');
    }
  }

  private report(title: string, jobs: string[], interviews: string[] = []): void {
    this.reportTitle = title;
    this.reportIds = jobs;
    this.reportInterviews = interviews;
    this.push('report');
  }

  private metricJobs(metric: string): string[] {
    return this.library.jobs.filter((job: Job) => !job.isArchived &&
      activity(this.library, job, metric, reviewStart(this.period), reviewEnd())).map((job: Job) => job.id);
  }

  private metricInterviews(start: string, end: string, jobs: string[]): string[] {
    return this.library.interviews.filter((item: Interview) => item.status !== 'canceled' && jobs.includes(item.jobId) &&
      localDay(item.date) >= start && localDay(item.date) < end).map((item: Interview) => item.id);
  }

  private metricReport(metric: string): void {
    const ids = this.metricJobs(metric);
    if (metric === 'interview') {
      this.report(this.metricName(metric), [], this.metricInterviews(reviewStart(this.period), reviewEnd(), ids));
    } else {
      this.report(this.metricName(metric), ids);
    }
  }

  private binReport(bin: Bin): void {
    const title = this.metricName(this.metric) + ' · ' + bin.start.slice(5) + '–' + shiftDay(bin.end, -1).slice(5);
    if (this.metric === 'interview') {
      this.report(title, [], this.metricInterviews(bin.start, bin.end, bin.ids));
    } else {
      this.report(title, bin.ids);
    }
  }

  private trendCount(bin: Bin): number {
    return this.metric === 'interview' ? this.metricInterviews(bin.start, bin.end, bin.ids).length : bin.ids.length;
  }

  private barHeight(bin: Bin): number {
    const maximum = Math.max(1, ...trend(this.library, this.period, this.metric).map((item: Bin) => this.trendCount(item)));
    return Math.round((this.split() ? 178 : 57) * this.trendCount(bin) / Math.max(2, maximum));
  }

  private rate(count: number, whole: number): string {
    return whole ? Math.round(100 * count / whole).toString() + '%' : '0%';
  }

  private totalMetric(metric: string): number {
    return metric === 'interview' ? this.metricInterviews(reviewStart(this.period), reviewEnd(), this.metricJobs(metric)).length :
      this.metricJobs(metric).length;
  }

  private rangeName(): string {
    return reviewStart(this.period).slice(5).replace('-', '/') + ' – ' + day().slice(5).replace('-', '/');
  }

  @Builder
  statsRoot() {
    if (!this.split()) { this.rootTitle(2) }
    if (!this.library.jobs.some((item: Job) => !item.isArchived && item.detailedStage !== 'saved') &&
      !this.library.interviews.some((item: Interview) => this.job(item.jobId)?.isArchived === false)) {
      this.empty(this.tr('求职回顾', 'Job search review'), this.tr('目前有 ', 'Saved jobs: ') + this.activeCount().toString(),
        $r('app.media.jojo_rest'))
      this.primary(this.tr('返回求职', 'Back to jobs'), () => this.selectTab(0))
      this.row(this.tr('更多统计', 'More stats'), '', () => this.push('moreStats'))
    } else {
      this.segments([new Choice(this.tr('近 7 天', 'Last 7 days'), '7'), new Choice(this.tr('近 30 天', 'Last 30 days'), '30')],
        () => this.period.toString(), (value: string) => { this.period = Number(value); })
      Column({ space: 9 }) {
        Row() {
          Text(this.tr('近期进展', 'Recent progress')).fontSize(14).fontColor(Color.White).layoutWeight(1)
          Text(this.rangeName()).fontSize(12).fontColor('#D3E5FF')
        }.width('100%')
        Row() {
          ForEach(METRICS.slice(0, 3), (metric: string) => {
            Column({ space: 5 }) {
              Text(this.totalMetric(metric).toString()).fontWeight(FontWeight.Bold).fontSize(38).fontColor(Color.White)
              Text(metric === 'replied' ? this.tr('收到回复', 'Replies') : this.metricName(metric)).fontSize(12).fontColor('#DAE6FF')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start).onClick(() => this.metricReport(metric))
          }, (metric: string) => metric)
        }.width('100%')
      }.width('100%').padding(14).borderRadius(22).margin({ top: -3, bottom: 9 })
        .linearGradient({ angle: 116, colors: [['#102148', 0], ['#154E9C', 1]] })
      Text(this.tr('活动趋势', 'Activity trend')).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink())
      Column({ space: 10 }) {
        this.segments(METRICS.slice(0, 3).map((item: string) => new Choice(this.metricName(item), item)), () => this.metric,
          (next: string) => { this.metric = next; })
        Row() {
          ForEach(trend(this.library, this.period, this.metric), (bin: Bin) => {
            Column({ space: 3 }) {
              Column() {
                if (this.split()) {
                  Text(this.trendCount(bin).toString()).fontSize(13).fontColor(this.muted()).margin({ bottom: 5 })
                }
                Rect().width('42%').height(this.barHeight(bin)).radius(4).fill(this.cta())
              }.width('92%').height(this.split() ? 205 : 60).justifyContent(FlexAlign.End)
                .border({ width: { top: 1, bottom: 1 }, color: this.line() })
              Text(bin.start.slice(5).replace('-', '/')).fontSize(11).fontColor(this.muted())
            }.layoutWeight(1).onClick(() => this.binReport(bin))
              .accessibilityText(this.formatDay(bin.start) + ' · ' + this.trendCount(bin).toString())
          }, (bin: Bin) => this.metric + ':' + bin.start + ':' + bin.end + ':' + bin.ids.join(','))
        }.width('100%')
        Row() {
          Column({ space: 2 }) {
            Text(this.metricName(this.metric) + ' ' + this.totalMetric(this.metric).toString())
              .fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.ink())
            Text(this.rangeName()).fontSize(12).fontColor(this.muted())
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Text(this.tr('查看记录  ›', 'Records  ›')).fontSize(13).fontColor(this.blue())
        }.width('100%').onClick(() => this.metricReport(this.metric))
      }.width('100%').padding(10).borderRadius(19).border({ width: 1, color: this.line() }).backgroundColor(this.card())
      if (!this.split()) { this.statisticsDetails() }
    }
  }

  @Builder
  statisticsDetails() {
      Text(this.tr('投递分析', 'Analysis')).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).margin({ top: 8 })
      Column() {
        this.optionRow('stats', this.tr('阶段转化', 'Conversion'), '', () => {
          this.analysisPanel = this.analysisPanel === 'conversion' ? '' : 'conversion';
        }, this.tr('回复、面试与 Offer 的比例', 'Replies, interviews and offers'))
        this.divider()
        this.optionRow('flow', this.tr('按维度比较', 'Compare by'), '', () => {
          this.analysisPanel = this.analysisPanel === 'groups' ? '' : 'groups';
        }, this.tr('渠道、城市、岗位分类与简历', 'Source, city, role and resume'))
      }.width('100%').borderRadius(19).border({ width: 1, color: this.line() }).backgroundColor(this.card())
      if (this.analysisPanel === 'conversion') {
      this.heading(this.tr('投递转化', 'Application conversion'))
      Column() {
        ForEach(METRICS, (metric: string) => {
          this.row(this.metricName(metric), cohort(this.library, this.period)
            .filter((job: Job) => converted(this.library, job, metric)).length.toString() + ' / ' +
            cohort(this.library, this.period).length.toString(), () => {
            this.report(this.metricName(metric), cohort(this.library, this.period)
              .filter((job: Job) => converted(this.library, job, metric)).map((job: Job) => job.id));
          })
        }, (metric: string) => metric + ':' + this.period.toString())
      }.width('100%').borderRadius(20).backgroundColor(this.card())
      } else if (this.analysisPanel === 'groups') {
      this.heading(this.tr('维度对比', 'Compare dimensions'))
      this.chips(DIMENSIONS.map((value: string) => new Choice(this.dimensionName(value), value)), () => this.dimension,
        (value: string) => { this.dimension = value; })
      Column() {
        if (!this.pro && (this.dimension === 'source' || this.dimension === 'resume')) {
          this.row(this.tr('解锁高级维度', 'Unlock advanced dimensions'), 'Pro', () => this.push('pro'))
        } else if (groups(this.library, this.period, this.dimension).length === 0) {
          this.info(this.tr('暂无投递样本', 'No applications in this period'), '')
        } else {
          ForEach(groups(this.library, this.period, this.dimension), (group: Group) => {
            this.row(group.label || this.tr('未填写', 'Unspecified'), group.jobs.length.toString() +
              ' · ' + this.tr('面试率 ', 'Interview rate ') + this.rate(group.converted, group.jobs.length), () => {
              this.report(group.label, group.jobs.map((job: Job) => job.id));
            })
          }, (group: Group) => this.dimension + ':' + this.period.toString() + ':' + group.id)
        }
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
      }
      if (this.nextInterview()) {
        this.optionRow('calendar', this.tr('下一场面试', 'Next interview'), this.nextInterview()?.startTime || '',
          () => this.openCalendar(), this.nextInterview()?.companyName || '')
      }
      this.optionRow('home', 'Offer', this.totalMetric('offer').toString(), () => this.metricReport('offer'))
      this.heading(this.tr('待跟进', 'Follow up'))
      Column() {
        if (!followups(this.library).length) {
          this.info(this.tr('暂无待跟进职位', 'No jobs to follow up'), '')
        }
        ForEach(followups(this.library), (job: Job) => { this.jobRow(job) }, (job: Job) => job.id)
      }.width('100%').backgroundColor(this.card()).borderRadius(20)

      Column() {
        this.row(this.tr('面试统计', 'Interview stats'), '', () => this.push('interviewStats'))
        this.divider()
        this.row(this.tr('更多统计', 'More stats'), '', () => this.push('moreStats'))
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  @Builder
  moreStats() {
    this.section(this.tr('职位总览', 'Job overview'))
    Column() {
      this.row(this.tr('未归档职位', 'Active jobs'), this.activeCount().toString(), () =>
        this.report(this.tr('未归档职位', 'Active jobs'), this.library.jobs.filter((job: Job) => !job.isArchived).map((job: Job) => job.id)))
      this.divider()
      ForEach(STAGES, (stage: Stage) => {
        this.row(this.stageName(stage.id), this.library.jobs.filter((job: Job) => !job.isArchived &&
          job.detailedStage === stage.id).length.toString(), () => this.report(this.stageName(stage.id),
          this.library.jobs.filter((job: Job) => !job.isArchived && job.detailedStage === stage.id).map((job: Job) => job.id)))
      }, (stage: Stage) => stage.id)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    this.section(this.tr('近 7 天', 'Last 7 days'))
    Column() {
      ForEach(trend(this.library, 7, 'applied'), (bin: Bin) => {
        this.row(this.formatDay(bin.start), this.tr('投递 ', 'Applied ') + bin.ids.length.toString(),
          () => this.report(this.formatDay(bin.start), bin.ids))
      }, (bin: Bin) => bin.start)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    Column() {
      ForEach(trend(this.library, 7, 'interview'), (bin: Bin) => {
        this.row(this.formatDay(bin.start), this.tr('面试 ', 'Interviews ') +
          this.metricInterviews(bin.start, bin.end, bin.ids).length.toString(),
          () => this.report(this.formatDay(bin.start), [], this.metricInterviews(bin.start, bin.end, bin.ids)))
      }, (bin: Bin) => bin.start)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    this.row(this.tr('高级维度', 'Advanced dimensions'), 'Pro', () => {
      if (this.pro) { this.dimension = 'source'; this.routes = []; } else { this.push('pro'); }
    })
  }

  private interviewStat(key: string, byResult: boolean): string[] {
    return this.library.interviews.filter((item: Interview) => this.job(item.jobId)?.isArchived === false &&
      (byResult ? item.result : item.status) === key).map((item: Interview) => item.id);
  }

  @Builder
  interviewStats() {
    this.section(this.tr('按状态', 'By status'))
    Column() {
      ForEach(INTERVIEW_STATES, (key: string) => {
        this.row(this.lookupName(key), this.interviewStat(key, false).length.toString(),
          () => this.report(this.lookupName(key), [], this.interviewStat(key, false)))
      }, (key: string) => key)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    this.section(this.tr('按结果', 'By result'))
    Column() {
      ForEach(RESULTS, (key: string) => {
        this.row(this.lookupName(key), this.interviewStat(key, true).length.toString(),
          () => this.report(this.lookupName(key), [], this.interviewStat(key, true)))
      }, (key: string) => key)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  @Builder
  profileRoot() {
    if (!this.split()) { this.rootTitle(3) }
    Row({ space: 10 }) {
      Column({ space: 6 }) {
        Text(this.tr('求职名片', 'Job profile')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.blue())
          .padding({ left: 8, right: 8, top: 4, bottom: 4 }).backgroundColor(this.selected()).borderRadius(8)
        Text(this.library.profile.name || this.tr('未名', 'Unnamed')).fontSize(25).fontWeight(FontWeight.Bold).fontColor(this.ink())
        this.label(this.library.profile.headline || this.library.profile.intention.cities.join(' · ') ||
          this.tr('下一站，一起出发', 'On to the next step'), 13, true)
        Text(this.tr('〉查看求职意向', '› Job preferences')).fontSize(13).fontColor(this.blue()).fontWeight(FontWeight.Medium)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (this.library.profile.avatar) {
        Image(this.files?.uri(this.library.profile.avatar) ?? '').width(88).height(88).borderRadius(44).objectFit(ImageFit.Cover)
          .accessibilityText(this.tr('头像', 'Avatar'))
      } else {
        Image($r('app.media.jojo_search')).width(111).height(111).objectFit(ImageFit.Contain).accessibilityLevel('no')
      }
    }.width('100%').constraintSize({ minHeight: 152 }).padding(14).borderRadius(22)
      .linearGradient({ angle: 116, colors: [[this.card(), 0], [this.control(), 1]] })
      .border({ width: 1, color: this.line() }).onClick(() => this.openForm('intention'))
    Text(this.tr('求职工具', 'Tools')).fontSize(18).fontColor(this.ink()).fontWeight(FontWeight.Bold).margin({ top: 9, bottom: -5 })
    Column() {
      ForEach([this.checkingMembership ? '…' : this.pro ? 'Pro' : this.tr('免费版', 'Free')], (status: string) => {
        this.optionRow('pro', this.tr('终身会员', 'Lifetime membership'), status, () => this.push('pro'))
      }, (status: string) => status)
      this.divider()
      this.optionRow('file', this.tr('简历管理', 'Resumes'), this.library.resumes.length.toString(), () => this.push('resumes'))
      this.divider()
      this.optionRow('box', this.tr('求职归档', 'Archive'), '', () => this.push('archive'))
      this.divider()
      this.optionRow('flow', this.tr('自定义求职流程', 'Custom workflows'), '', () => this.push('workflows'))
    }.width('100%').backgroundColor(this.card()).borderRadius(19).border({ width: 1, color: this.line() })
    if (!this.split()) { this.profileSettings() }
  }

  @Builder
  profileSettings() {
    Text(this.tr('设置', 'Settings')).fontSize(18).fontColor(this.ink()).fontWeight(FontWeight.Bold).margin({ top: 9, bottom: -5 })
    Column() {
      this.optionRow('backup', this.tr('数据备份与恢复', 'Backup and restore'), '', () => this.push('backup'))
      this.divider()
      this.optionRow('system', this.tr('语言设置', 'Language'), '', () => this.push('language'))
      this.divider()
      this.optionRow('profile', this.tr('外观设置', 'Appearance'), '', () => this.push('appearance'))
      this.divider()
      this.optionRow('info', this.tr('隐私设置', 'Privacy settings'), '', () => { this.privacyVisible = true; })
      this.divider()
      this.optionRow('info', this.tr('关于我们', 'About JobPal'), '', () => this.push('about'))
    }.width('100%').backgroundColor(this.card()).borderRadius(19).border({ width: 1, color: this.line() })
  }

  private settingName(key: string, value: string): string {
    if (value === 'system') { return this.tr('跟随系统', 'Follow system'); }
    if (key === 'language') { return value === 'zh' ? '简体中文' : 'English'; }
    return value === 'dark' ? this.tr('深色', 'Dark') : this.tr('浅色', 'Light');
  }

  @Builder
  settingsPage(key: string, value: string) {
    Column() {
      ForEach(key === 'language' ? ['system', 'zh', 'en'] : ['system', 'light', 'dark'], (choice: string) => {
        this.row(this.settingName(key, choice), value === choice ? this.tr('已选中', 'Selected') : '', async () => {
          if (await this.setting(key, choice)) {
            if (key === 'language') { this.language = choice; } else { this.appearance = choice; }
          }
        })
        this.divider()
      }, (choice: string) => choice + (choice === value ? '-active' : ''))
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  private showOverview(index: number): void {
    if (index === 0) {
      this.jobFilter = '';
      this.jobQuery = '';
    } else {
      this.analysisPanel = '';
    }
    this.stack[index] = [];
    this.selectTab(index);
    this.routes = [];
  }

  @Builder
  aboutPage() {
    Column({ space: 9 }) {
      Image($r('app.media.jojo_welcome')).width(145).height(136).objectFit(ImageFit.Contain).accessibilityLevel('no')
      Image($r('app.media.jojo_brand')).width(46).height(46).objectFit(ImageFit.Contain).accessibilityLevel('no')
      Text(this.tr('JobPal 求职记', 'JobPal')).fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.ink())
      this.label(this.version, 14, true)
      Text(this.tr('管理职位、面试、求职邮件和下一步。', 'Track jobs, interviews, recruiting emails and next actions.'))
        .fontSize(16).fontColor(this.muted()).textAlign(TextAlign.Center)
    }.width('100%').padding(18).backgroundColor(this.card()).borderRadius(20)
    Column() {
      this.optionRow('home', this.tr('求职记录', 'Job applications'), '', () => this.showOverview(0))
      this.divider()
      this.optionRow('calendar', this.tr('面试安排', 'Interview schedule'), '', () => this.openCalendar())
      this.divider()
      this.optionRow('file', this.tr('简历管理', 'Resumes'), '', () => this.push('resumes'))
      this.divider()
      this.optionRow('stats', this.tr('数据可视化', 'Data visualization'), '', () => this.showOverview(2))
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    Column() {
      this.row(this.tr('隐私政策', 'Privacy policy'), '', () => this.policy('privacy'))
      this.divider()
      this.row(this.tr('用户协议', 'Terms of use'), '', () => this.policy('terms'))
      this.divider()
      this.row(this.tr('反馈邮箱', 'Email feedback'), 'contact@stevyin.com', () => this.openLink('mailto:contact@stevyin.com'))
      this.divider()
      this.row(this.tr('复制邮箱', 'Copy email address'), '', () => this.copyText('contact@stevyin.com'))
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  private policy(kind: string): void {
    this.openLink(this.tr('https://stevyin.com/', 'https://stevyin.com/en/') + 'jobpal/harmony/' + kind);
  }

  private paymentHint(): string {
    const stage = this.commerce.stage;
    const code = this.commerce.code;
    const suffix = code ? ' (' + code + ')' : '';
    if (stage === 'priceMismatch') return this.tr('华为商店价格尚未更新，已暂停新购买。已购用户仍可恢复。', 'Store price update pending. You can still restore purchases.');
    if (stage === 'expired') return this.tr('请重新加载商品后再购买。', 'Reload the offer before buying.');
    if (stage === 'device') return this.tr('当前设备无法使用华为应用内支付。', 'Huawei IAP is unavailable on this device.');
    if (stage === 'verifyReceipt' || stage === 'queryPurchases') {
      return this.tr('未能核实订单，请稍后恢复购买，避免重复付款。', 'Order not verified. Restore later to avoid paying twice.') + suffix;
    }
    const prefix = stage === 'createPurchase' ? this.tr('华为收银台', 'Huawei checkout') :
      stage === 'queryProducts' ? this.tr('商品查询', 'Product query') : this.tr('支付环境检查', 'Payment check');
    let reason = this.tr('暂不可用，请稍后重新加载。', ' unavailable. Reload later.');
    switch (code) {
      case 1001860002:
        reason = this.tr('未获授权，请联系支持。', ' is not authorized. Contact support.'); break;
      case 1001860003:
        reason = this.tr('返回商品无效，请联系支持。', ' reported an invalid product. Contact support.'); break;
      case 1001860004:
        reason = this.tr('请求频繁，请稍后重新加载。', ' rate limit reached. Reload later.'); break;
      case 1001860005:
        reason = this.tr('网络异常，请检查网络后重新加载。', ' network error. Check your connection and reload.'); break;
      case 1001860050:
        reason = this.tr('需要登录华为账号，请登录后重新加载。', ' requires sign-in. Sign in with your HUAWEI ID and reload.'); break;
      case 1001860007:
      case 1001860054:
      case 1001860056:
        reason = this.tr('不支持当前账号或所在地区。', ' unavailable for this account or region.'); break;
    }
    return prefix + reason + suffix;
  }

  private async refreshMembership(): Promise<void> {
    if (this.privacyMode !== 'accepted' || this.checkingMembership || this.busy) { return; }
    this.checkingMembership = true;
    this.membershipResult = '';
    this.price = '';
    try {
      this.commerce.attach(this.context());
      if (!await this.commerce.prepare()) {
        this.membershipResult = this.paymentHint();
        return;
      }
      if (this.privacyMode !== 'accepted') { return; }
      const state = await this.commerce.restore();
      if (this.privacyMode !== 'accepted') { return; }
      if (state === Transaction.Owned || state === Transaction.Empty) {
        this.pro = state === Transaction.Owned;
      }
      if (state === Transaction.Pending) {
        this.membershipResult = this.tr('订单等待确认，请稍后恢复购买。', 'Order pending. Restore later.');
        return;
      }
      if (state === Transaction.Failed) { this.membershipResult = this.paymentHint(); }
      if (!this.pro) {
        const price = await this.commerce.price();
        if (this.privacyMode !== 'accepted') { return; }
        this.price = price;
        if (!price) { this.membershipResult = this.paymentHint(); }
      }
    } catch (error) {
      this.membershipResult = this.tr('无法获取商品，请重新加载。', 'Could not load the product. Reload to retry.');
    } finally {
      this.checkingMembership = false;
    }
  }

  private async transact(restore: boolean): Promise<void> {
    if (this.privacyMode !== 'accepted' || this.busy || this.checkingMembership) { return; }
    this.busy = true;
    this.membershipResult = '';
    try {
      if (restore) {
        this.commerce.attach(this.context());
        this.price = '';
        if (!await this.commerce.prepare()) {
          this.membershipResult = this.paymentHint();
          return;
        }
      }
      const result = restore ? await this.commerce.restore() : await this.commerce.purchase();
      if (result !== Transaction.Canceled) { this.price = ''; }
      switch (result) {
        case Transaction.Owned:
          this.pro = true;
          break;
        case Transaction.Empty:
          if (restore) {
            this.pro = false;
            this.price = await this.commerce.price();
          }
          this.membershipResult = this.price ? this.tr('未找到有效购买。', 'No active purchase found.') : this.paymentHint();
          break;
        case Transaction.Canceled:
          this.membershipResult = this.tr('交易已取消。', 'Transaction canceled.');
          break;
        case Transaction.Pending:
          this.membershipResult = this.tr('订单等待确认，请稍后恢复购买，避免重复付款。', 'Order pending. Restore later to avoid paying twice.');
          break;
        default:
          this.membershipResult = this.paymentHint();
      }
    } catch (error) {
      this.price = '';
      this.membershipResult = this.tr('未能确认订单状态，请先恢复购买。', 'Order status unknown. Restore your purchase first.');
    } finally {
      this.busy = false;
    }
  }

  @Builder
  proPage() {
    Column({ space: 10 }) {
      Image($r('app.media.jojo_cheer')).width(120).height(108).objectFit(ImageFit.Contain).accessibilityLevel('no')
      Text(this.tr('终身会员', 'Lifetime membership')).fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.ink())
      this.label(this.tr('一次买断 JobPal Pro，长期使用高级功能。', 'One-time purchase for more job tracking tools.'), 15, true)
    }.width('100%').padding(18).backgroundColor(this.card()).borderRadius(20)
    Column() {
      this.info(this.tr('职位额度', 'Active jobs'), this.tr('免费 5 条', '5 with Free'))
      this.divider()
      this.info(this.tr('简历额度', 'Resumes'), this.tr('免费 1 份', '1 with Free'))
      this.divider()
      this.info(this.tr('自定义流程与高级统计', 'Custom workflows and advanced stats'), 'Pro')
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    if (this.privacyMode !== 'accepted') {
      this.label(this.tr('已拒绝联网。可在隐私设置中同意后购买或恢复终身会员。', 'Offline. Agree in Privacy settings to buy or restore membership.'), 14)
      this.link(this.tr('隐私设置', 'Privacy settings'), () => { this.privacyVisible = true; })
    } else if (this.checkingMembership || this.busy) {
      this.label(this.tr('正在连接华为应用内支付…', 'Connecting to Huawei IAP…'), 14, true)
    } else if (this.pro) {
      this.label(this.tr('终身会员已开通。', 'Lifetime membership is active.'), 14)
    } else if (this.price) {
      this.primary(this.tr('购买终身会员 · ', 'Buy lifetime · ') + this.price, () => this.transact(false))
    } else {
      if (!this.membershipResult) {
        this.label(this.tr('暂时无法获取华为商店价格，请检查网络和华为账号。', 'Price unavailable. Check your connection and Huawei account.'), 14, true)
      }
      this.link(this.tr('重新加载', 'Reload'), () => this.refreshMembership())
    }
    if (this.privacyMode === 'accepted' && this.membershipResult && !this.pro && !this.checkingMembership) {
      Text(this.membershipResult).fontSize(14).fontColor(this.muted())
    }
    if (this.privacyMode === 'accepted') {
      this.link(this.tr('恢复购买', 'Restore purchase'), () => this.transact(true))
    }
    this.link(this.tr('客服邮箱 ', 'Support ') + 'contact@stevyin.com', () => this.copyText('contact@stevyin.com'))
    this.link(this.tr('买断说明', 'Purchase terms'), () => this.policy('fees'))
    this.link(this.tr('隐私政策', 'Privacy policy'), () => this.policy('privacy'))
  }

  @Builder
  backupPage() {
    this.section(this.tr('备份范围', 'What is backed up'))
    Column({ space: 9 }) {
      this.label(this.tr('职位、面试、简历、JD 图片、资料和自定义流程。', 'Jobs, interviews, resumes, job images, profile fields and workflows.'))
      this.label(this.tr('备份选项不含邮件、头像和应用设置。', 'Email, avatar and app settings stay on this device.'), 13, true)
    }.alignItems(HorizontalAlign.Start).width('100%').padding(16).backgroundColor(this.card()).borderRadius(20)
    Column() {
      this.row(this.tr('导出 JSON 备份', 'Export JSON backup'), '', () => this.exportBackup())
      this.divider()
      this.row(this.tr('选择备份文件', 'Choose backup file'), '', () => this.chooseBackup())
      this.divider()
      this.row(this.tr('导出损坏数据留档', 'Export retained damaged data'), '', () => this.exportOriginal(false))
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }

  @Builder
  recovery() {
    Scroll() {
      Column({ space: 14 }) {
        Image($r('app.media.jojo_thinking')).width(144).height(130).objectFit(ImageFit.Contain).accessibilityLevel('no')
        this.heading(this.tr('本地数据无法读取', 'Local data could not be read'))
        this.label(this.tr('原始文件仍保留在设备内。重新读取或选择备份恢复。', 'The original file remains on this device. Retry or choose a backup.'))
        this.primary(this.tr('重新读取', 'Retry'), () => this.read())
        this.link(this.tr('导出原始文件', 'Export original file'), () => this.exportOriginal(true))
        this.link(this.tr('选择备份恢复', 'Restore from backup'), () => this.chooseBackup())
      }.width('100%').padding(20)
    }.width('100%').height('100%')
  }

  @Builder
  restorePage() {
    this.heading(this.tr('备份内容', 'Backup contents'))
    Column() {
      this.info(this.tr('职位', 'Jobs'), this.preview.jobs.length.toString())
      this.info(this.tr('面试', 'Interviews'), this.preview.interviews.length.toString())
      this.info(this.tr('简历', 'Resumes'), this.preview.resumes.length.toString())
      this.info(this.tr('附件', 'Attachments'), this.preview.attachmentCount().toString())
      if (this.preview.profile) {
        Row() {
          Text(this.tr('导入资料', 'Import profile')).fontColor(this.ink()).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.restoreProfile }).selectedColor(this.cta())
            .onChange((value: boolean) => { this.restoreProfile = value; })
        }.padding(14).width('100%')
      }
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
    if (!this.damaged) {
      this.primary(this.tr('合并并保留同 ID 本地记录', 'Merge and keep local records with matching IDs'), () => this.restore(false))
    }
    this.link(this.tr('替换本地数据', 'Replace local records'), () =>
      this.confirm(this.tr('替换本地记录？', 'Replace local records?'),
        this.tr('备份将替换本地职位、面试、简历和流程。', 'The backup will replace local jobs, interviews, resumes and workflows.'),
        this.tr('确认替换', 'Replace'), () => this.restore(true)), true)
  }

  private removeWorkflow(id: string): void {
    this.confirm(this.tr('删除自定义流程？', 'Delete custom workflow?'),
      this.tr('关联职位的阶段将映射到内建流程。', 'Linked jobs will keep their mapped built-in stages.'),
      this.tr('删除', 'Delete'), () => {
        const data = copyLibrary(this.library);
        data.jobs.forEach((job: Job) => {
          if (job.customWorkflowID === id) {
            job.customWorkflowID = undefined;
            job.customStageID = undefined;
          }
        });
        data.workflows = data.workflows.filter((item: Workflow) => item.id !== id);
        this.change(data);
      });
  }

  private archiveYears(): string[] {
    return Array.from(new Set(this.archivedJobs().map((job: Job) => (job.applicationDate ?? job.createdAt).slice(0, 4))));
  }

  @Builder
  archivePage() {
    this.search(this.archiveQuery, this.tr('搜索公司或职位', 'Search company or role'),
      (next: string) => { this.archiveQuery = next; })
    if (!this.archivedJobs().length) {
      this.empty(this.tr('暂无归档职位', 'No archived jobs'), '', $r('app.media.jojo_rest'))
    }
    ForEach(this.archiveYears(), (year: string) => {
      this.section(year)
      Column() {
        ForEach(this.archivedJobs().filter((job: Job) => (job.applicationDate ?? job.createdAt).startsWith(year)), (job: Job) => {
          this.jobRow(job)
          this.divider()
        }, (job: Job) => job.id)
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
    }, (year: string) => year)
  }

  @Builder
  resumePreview(record: Resume) {
    this.heading(record.name)
    if (this.pageImage) {
      Image(this.pageImage).width('100%').objectFit(ImageFit.Contain)
        .accessibilityText(this.tr('简历第 ', 'Resume page ') + (this.pageIndex + 1).toString())
      Row() {
        this.link(this.tr('上一页', 'Previous'), () => this.renderPage(this.pageIndex - 1))
        this.label((this.pageIndex + 1).toString() + ' / ' + this.pageCount.toString(), 14, true)
        this.link(this.tr('下一页', 'Next'), () => this.renderPage(this.pageIndex + 1))
      }
    } else if (this.resumeText) {
      Text(this.resumeText).fontColor(this.ink()).fontSize(15).copyOption(CopyOptions.LocalDevice).width('100%')
    }
    if (this.error) {
      Text(this.error).fontColor(this.red()).fontSize(14)
    }
    Column() {
      if (!record.isDefault) {
        this.row(this.tr('设为默认', 'Set as default'), '', () => this.resumeDefault(record.id))
      }
      if (record.filePath) {
        this.row(this.tr('导出原文件', 'Export original file'), '', () => this.exportResume(record))
      }
      this.row(this.tr('编辑简历', 'Edit resume'), '', () => this.openForm('resume', record.id))
      this.link(this.tr('删除简历', 'Delete resume'), () => this.removeResume(record.id), true)
    }.width('100%').backgroundColor(this.card()).borderRadius(20)
  }


  private title(name: string): string {
    switch (name) {
      case 'job': return this.tr('岗位详情', 'Job details');
      case 'calendar': return this.tr('日程', 'Calendar');
      case 'pickJob': return this.tr('选择职位', 'Choose a job');
      case 'interview': return this.tr('面试详情', 'Interview details');
      case 'pending': return this.tr('待确认邮件', 'Pending emails');
      case 'mail': return this.tr('邮件原文', 'Original email');
      case 'candidate': return this.tr('确认邮件建议', 'Review email update');
      case 'moreStats': return this.tr('更多统计', 'More stats');
      case 'interviewStats': return this.tr('面试统计', 'Interview stats');
      case 'report': return this.reportTitle || this.tr('统计明细', 'Report details');
      case 'archive': return this.tr('职位归档', 'Archived jobs');
      case 'workflows': return this.tr('自定义流程', 'Custom workflows');
      case 'resumes': return this.tr('简历库', 'Resumes');
      case 'resume': return this.tr('预览简历', 'Resume preview');
      case 'backup': return this.tr('备份与恢复', 'Backup and restore');
      case 'restore': return this.tr('导入预览', 'Restore preview');
      case 'language': return this.tr('语言', 'Language');
      case 'appearance': return this.tr('外观', 'Appearance');
      case 'about': return this.tr('关于求职记', 'About JobPal');
      case 'pro': return this.tr('终身会员', 'Lifetime membership');
      case 'image': return this.tr('预览图片', 'Image preview');
      default: return '';
    }
  }

  @Builder
  destinationHeader(route: Route) {
    Row({ space: 8 }) {
      this.glyph('back', this.tr('返回', 'Back'), () => this.back())
      Text(this.title(route.name)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.muted())
        .layoutWeight(1).textAlign(TextAlign.Center)
      if (route.name === 'calendar') {
        this.glyph('add', this.tr('添加面试', 'Add interview'), () => this.push('pickJob'))
      } else if (route.name === 'job' && this.job(route.id)) {
        this.glyph('more', this.tr('职位操作', 'Job actions'), () => { this.menu = !this.menu; })
      } else if (route.name === 'interview' && this.record(route.id) &&
        this.job(this.record(route.id)?.jobId ?? '')?.isArchived === false) {
        this.glyph('edit', this.tr('编辑面试', 'Edit interview'), () =>
          this.openForm('interview', route.id, this.record(route.id)?.jobId ?? ''))
      } else if (route.name === 'resumes') {
        this.glyph('add', this.tr('添加简历', 'Add resume'), () => {
          if (this.pro || this.library.resumes.length < 1) { this.openForm('resume'); } else { this.push('pro'); }
        })
      } else {
        Blank().width(44)
      }
    }.width('100%').constraintSize({ minHeight: 53 }).padding({ left: 20, right: 20, top: this.split() ? 5 : 23, bottom: 5 })
  }

  @Builder
  routePage(route: Route) {
    if (route.name === 'calendar') {
      this.calendarPage()
    } else if (route.name === 'pickJob') {
      Column() {
        if (!this.library.jobs.some((item: Job) => !item.isArchived)) {
          this.info(this.tr('没有可用的职位', 'No active jobs'), '')
          this.primary(this.tr('添加职位', 'Add job'), () => this.newJob())
        }
        ForEach(this.library.jobs.filter((item: Job) => !item.isArchived), (job: Job) => {
          this.row(job.companyName, job.position, () => this.openForm('interview', '', job.id))
        }, (job: Job) => job.id)
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
    } else if (route.name === 'job' && this.job(route.id)) {
      this.jobPage(this.job(route.id) as Job)
    } else if (route.name === 'interview' && this.record(route.id)) {
      this.interviewPage(this.record(route.id) as Interview)
    } else if (route.name === 'image') {
      Image(this.files?.uri(route.id) ?? '').width('100%').objectFit(ImageFit.Contain)
        .accessibilityText(this.tr('职位描述图片', 'Job description image'))
    } else if (route.name === 'pending') {
      if (!this.pending().length) {
        this.empty(this.tr('暂无待确认邮件', 'No pending emails'), '', $r('app.media.jojo_thinking'))
      } else {
        Column() {
          ForEach(this.pending(), (mail: Mail, index: number) => {
            if (index > 0) { this.divider() }
            this.row(mail.subject, mail.sender + ' · ' + this.stageName(mail.proposed), () => this.push('candidate', mail.id))
          }, (mail: Mail) => mail.id)
        }.width('100%').backgroundColor(this.card()).borderRadius(20)
      }
    } else if ((route.name === 'mail' || route.name === 'candidate') && this.mail(route.id)) {
      this.mailPage(this.mail(route.id) as Mail, route.name === 'candidate')
    } else if (route.name === 'moreStats') {
      this.moreStats()
    } else if (route.name === 'interviewStats') {
      this.interviewStats()
    } else if (route.name === 'report') {
      Column() {
        if (!this.reportIds.length && !this.reportInterviews.length) {
          this.info(this.tr('暂无记录', 'No records'), '')
        }
        ForEach(this.library.jobs.filter((job: Job) => this.reportIds.includes(job.id)), (job: Job) => {
          this.jobRow(job)
        }, (job: Job) => job.id)
        ForEach(this.library.interviews.filter((item: Interview) => this.reportInterviews.includes(item.id)), (item: Interview) => {
          this.row(this.job(item.jobId)?.companyName ?? item.companyName, this.formatDay(item.date) + ' · ' + item.startTime,
            () => this.push('interview', item.id))
        }, (item: Interview) => item.id)
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
    } else if (route.name === 'archive') {
      this.archivePage()
    } else if (route.name === 'workflows') {
      Column() {
        this.info(this.tr('内建流程', 'Built-in workflows'), this.tr('国际通用、中国校招', 'International, China campus'))
        this.divider()
        ForEach(this.library.workflows, (item: Workflow) => {
          this.row(item.name, item.stages.length.toString(), () => this.openForm('workflow', item.id))
          this.link(this.tr('删除流程', 'Delete workflow'), () => this.removeWorkflow(item.id), true)
          this.divider()
        }, (item: Workflow) => JSON.stringify(item))
        this.row(this.tr('添加自定义流程', 'Add custom workflow'), 'Pro', () => {
          if (this.pro) { this.openForm('workflow'); } else { this.push('pro'); }
        })
      }.width('100%').backgroundColor(this.card()).borderRadius(20)
    } else if (route.name === 'resumes') {
      if (!this.library.resumes.length) {
        this.empty(this.tr('简历库为空', 'No resumes'), this.tr('可添加 PDF 或 TXT。', 'Add a PDF or TXT file.'), $r('app.media.jojo_search'))
      } else {
        Column() {
          ForEach(this.library.resumes, (item: Resume) => {
            this.row(item.name, item.fileType.toUpperCase() + (item.isDefault ? this.tr(' · 默认', ' · Default') : '') +
              (!item.filePath ? this.tr(' · 文件缺失', ' · Missing file') : ''), () => this.openResume(item))
          }, (item: Resume) => JSON.stringify(item))
        }.width('100%').backgroundColor(this.card()).borderRadius(20)
      }
    } else if (route.name === 'resume' && this.resume(route.id)) {
      this.resumePreview(this.resume(route.id) as Resume)
    } else if (route.name === 'backup') {
      this.backupPage()
    } else if (route.name === 'restore') {
      this.restorePage()
    } else if (route.name === 'language') {
      this.settingsPage('language', this.language)
    } else if (route.name === 'appearance') {
      this.settingsPage('appearance', this.appearance)
    } else if (route.name === 'about') {
      this.aboutPage()
    } else if (route.name === 'pro') {
      this.proPage()
    } else {
      this.empty(this.tr('记录不可用', 'Record unavailable'), '', $r('app.media.jojo_thinking'))
    }
  }

  @Builder
  root(index: number) {
    Scroll() {
      Column({ space: 11 }) {
        if (index === 0) {
          this.jobsRoot()
        } else if (index === 1) {
          this.mailRoot()
        } else if (index === 2) {
          this.statsRoot()
        } else {
          this.profileRoot()
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 20, right: 20, top: 28, bottom: 16 })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
  }

  @Builder
  railItem(index: number, icon: string, title: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 11 }) {
        Image(this.icon(icon, this.tabletSelection() === index)).width(23).height(23)
        if (this.expandedRail()) {
          Text(title).fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1)
            .fontColor(this.tabletSelection() === index ? this.blue() : this.muted())
        } else {
          Text(title).fontSize(11).fontColor(this.tabletSelection() === index ? this.blue() : this.muted())
        }
      }.width('100%').justifyContent(FlexAlign.Center)
    }.width('100%').height(54).padding(this.expandedRail() ? 15 : 1).borderRadius(16)
      .backgroundColor(this.tabletSelection() === index ? this.selected() : Color.Transparent)
      .accessibilityText(title).onClick(() => {
        if (this.busy) { return; }
        if (index === 4) {
          if (this.route().name !== 'calendar') { this.openCalendar(); }
        } else {
          if (this.route().name === 'resume') { this.closePDF(); }
          this.menu = false;
          this.routes = [];
          this.tab = index;
          this.stack[index] = [];
        }
      })
  }

  private tabletSelection(): number {
    return this.route().name === 'calendar' ? 4 : this.tab;
  }

  @Builder
  navigationRail() {
    Column({ space: 9 }) {
      Row({ space: 10 }) {
        Image($r('app.media.jojo_brand')).width(38).height(38).borderRadius(11)
        if (this.expandedRail()) {
          Text('JobPal').fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.ink())
        }
      }.width('100%').justifyContent(this.expandedRail() ? FlexAlign.Start : FlexAlign.Center)
        .padding({ left: this.expandedRail() ? 10 : 0, bottom: 25 })
      this.railItem(0, 'home', this.tabName(0))
      this.railItem(4, 'calendar', this.tr('日程', 'Calendar'))
      this.railItem(1, 'mail', this.tabName(1))
      this.railItem(2, 'stats', this.tabName(2))
      this.railItem(3, 'profile', this.tabName(3))
      Blank()
      if (this.expandedRail() && this.availableHeight > 680) {
        Image($r('app.media.jojo_cheer')).width(132).height(127).objectFit(ImageFit.Contain).accessibilityLevel('no')
      }
      Button(this.expandedRail() ? this.tr('＋ 添加岗位', '+ Add job') : '＋', { type: ButtonType.Normal })
        .fontSize(this.expandedRail() ? 16 : 24).fontColor(Color.White).backgroundColor(this.cta())
        .width('100%').height(49).borderRadius(15).onClick(() => this.newJob())
        .accessibilityText(this.tr('添加岗位', 'Add job'))
    }.width(this.expandedRail() ? 204 : 94).height('100%').backgroundColor(this.card())
      .border({ width: { right: 1 }, color: this.line() })
      .padding({ left: this.expandedRail() ? 17 : 8, right: this.expandedRail() ? 17 : 8, top: 28, bottom: 23 })
  }

  @Builder
  deskTitle(title: string, subtitle: string) {
    Column({ space: 6 }) {
      Text(title).fontColor(this.ink()).fontWeight(FontWeight.Bold).fontSize(29)
      Text(subtitle).fontColor(this.muted()).fontSize(14)
    }.width('100%').alignItems(HorizontalAlign.Start).margin({ bottom: 9 })
  }

  @Builder
  desktopHeader() {
    Row({ space: 12 }) {
      if (this.route().name === 'calendar') {
        this.glyph('back', this.tr('返回', 'Back'), () => this.back())
        Text(this.tr('日程', 'Calendar')).fontSize(30).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
        this.glyph('add', this.tr('添加面试', 'Add interview'), () => this.push('pickJob'))
      } else {
        Text(this.tab === 0 ? this.tr('我的求职', 'My jobs') : this.tab === 2 ?
          this.tr('求职回顾', 'Job review') : this.tabName(this.tab))
          .fontSize(30).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
        if (this.tab === 1) {
          this.glyph('search', this.tr('搜索', 'Search'), () => { this.mailSearching = !this.mailSearching; this.mailQuery = ''; })
        } else if (this.tab === 3) {
          this.glyph('edit', this.tr('编辑资料', 'Edit profile'), () => this.openForm('profile'))
        } else {
          if (this.availableWidth > 980) { this.label(this.formatDay(day()), 15, true) }
          this.glyph('calendar', this.tr('日程', 'Calendar'), () => this.openCalendar())
        }
      }
    }.width('100%').constraintSize({ minHeight: 52 })
  }

  @Builder
  tabletOverview() {
    this.deskTitle(this.tr('近期日程', 'Schedule'), this.formatDay(day()))
    if (this.agenda().some((entry: AgendaItem) => entry.date >= day())) {
      Column() {
        ForEach(this.agenda().filter((entry: AgendaItem) => entry.date >= day()).slice(0, 4), (entry: AgendaItem) => {
          this.agendaRow(entry)
          this.divider()
        }, (entry: AgendaItem) => entry.id)
        this.optionRow('calendar', this.tr('打开日程', 'View calendar'), '', () => this.openCalendar())
      }.width('100%').borderRadius(19).backgroundColor(this.card()).border({ width: 1, color: this.line() })
    } else {
      Column() {
        this.optionRow('calendar', this.tr('暂无近期安排', 'No scheduled events'), '', () => this.openCalendar())
      }.width('100%').backgroundColor(this.card()).borderRadius(18)
    }
    Row() {
      Text(this.tr('求职回顾', 'Job review')).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.ink()).layoutWeight(1)
      this.link(this.tr('查看统计', 'Review'), () => this.selectTab(2))
    }.width('100%').margin({ top: 9 })
    Row({ space: 10 }) {
      ForEach(METRICS.slice(0, 3), (metric: string) => {
        Column({ space: 7 }) {
          this.label(this.metricName(metric), 14, true)
          Text(this.totalMetric(metric).toString()).fontSize(31).fontWeight(FontWeight.Bold).fontColor(this.blue())
        }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding(16).backgroundColor(this.card())
          .borderRadius(18).border({ width: 1, color: this.line() }).onClick(() => this.metricReport(metric))
      }, (metric: string) => metric)
    }.width('100%')
    Text(this.rangeName()).fontSize(13).fontColor(this.muted())
    Text(this.tr('求职工具', 'Tools')).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.ink()).margin({ top: 14 })
    Column() {
      this.optionRow('file', this.tr('简历管理', 'Resumes'), this.library.resumes.length.toString(), () => this.push('resumes'))
      this.divider()
      this.optionRow('mail', this.tr('导入邮件', 'Import email'), '', () => this.openForm('mail'))
      this.divider()
      this.optionRow('flow', this.tr('自定义求职流程', 'Custom workflows'), '', () => this.push('workflows'))
    }.width('100%').borderRadius(20).backgroundColor(this.card()).border({ width: 1, color: this.line() })
  }

  @Builder
  tabletList() {
    this.desktopHeader()
    if (this.route().name === 'calendar') {
      this.dateGrid()
    } else if (this.tab === 0) {
      this.jobsRoot()
    } else if (this.tab === 1) {
      this.mailRoot()
    } else if (this.tab === 2) {
      this.statsRoot()
    } else {
      this.profileRoot()
    }
  }

  @Builder
  tabletContent() {
    if (this.route().name === 'calendar') {
      this.deskTitle(this.tr('日程安排', 'Agenda'), this.formatDay(this.date))
      this.dayAgenda()
      if (this.nextInterview()) {
        this.windowCard(this.nextInterview())
      }
      this.optionRow('add', this.tr('添加面试', 'Schedule interview'), '', () => this.push('pickJob'))
    } else if (this.route().name === 'form') {
      this.label(this.formTitle(), 18, true)
    } else if (this.routes.length > 0) {
      this.destinationHeader(this.route())
      this.routePage(this.route())
    } else if (this.tab === 0) {
      this.tabletOverview()
    } else if (this.tab === 1) {
      this.deskTitle(this.tr('邮件整理', 'Mail review'), this.tr('手动导入，在本机整理求职进度。', 'Import and organize job updates locally.'))
      Column() {
        this.optionRow('mail', this.tr('导入邮件', 'Import email'), '', () => this.openForm('mail'))
        this.divider()
        this.optionRow('clock', this.tr('待确认', 'Pending'), this.pending().length.toString(), () => this.push('pending'))
      }.width('100%').backgroundColor(this.card()).borderRadius(18)
      if (this.inbox().length > 0) {
        this.mailPage(this.inbox()[0], false)
      } else {
        Text(this.tr('如何整理邮件', 'Organize email')).fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor(this.ink()).margin({ top: 16 })
        Column({ space: 16 }) {
          this.label(this.tr('1　复制面试邀请或进度通知的正文。', '1   Copy the interview invitation or update.'), 16)
          this.divider()
          this.label(this.tr('2　点「导入邮件」，粘贴邮件内容。', '2   Select Import email and paste the message.'), 16)
          this.divider()
          this.label(this.tr('3　核对岗位与进度，再确认更新。', '3   Check the role and status before confirming.'), 16)
        }.padding(22).alignItems(HorizontalAlign.Start).width('100%').borderRadius(20).backgroundColor(this.card())
        this.label(this.tr('邮件只在本机处理，不会自动读取你的邮箱。', 'Messages stay on this device. Your inbox is not accessed.'), 14, true)
      }
    } else if (this.tab === 2) {
      ForEach([this.rangeName()], (range: string) => {
        this.deskTitle(this.tr('分析与跟进', 'Insights'), range)
      }, (range: string) => range)
      this.statisticsDetails()
    } else {
      this.deskTitle(this.tr('偏好与数据', 'Preferences'), this.tr('管理本机数据、语言和外观', 'Manage data, language and appearance'))
      this.profileSettings()
      Text(this.tr('我的记录', 'My records')).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.ink()).margin({ top: 12 })
      Column() {
        this.optionRow('home', this.tr('未归档岗位', 'Active jobs'), this.activeCount().toString(), () => this.selectTab(0))
        this.divider()
        this.optionRow('calendar', this.tr('日程', 'Calendar'), '', () => this.openCalendar())
        this.divider()
        this.optionRow('stats', this.tr('求职回顾', 'Job review'), '', () => this.selectTab(2))
      }.width('100%').backgroundColor(this.card()).borderRadius(18)
    }
  }

  @Builder
  tabletLayout() {
    Row() {
      this.navigationRail()
      Scroll() {
        Column({ space: 14 }) {
          this.tabletList()
        }.alignItems(HorizontalAlign.Start).width('100%').padding(this.expandedRail() ? 28 : 16)
      }.height('100%').layoutWeight(this.route().name === 'job' ? 46 : 52).align(Alignment.Top)
        .scrollBar(BarState.Off)
      Divider().vertical(true).height('100%').color(this.line())
      ForEach([this.route()], (page: Route) => {
      Scroll() {
        Column({ space: 14 }) {
          this.tabletContent()
        }.alignItems(HorizontalAlign.Start).width('100%').padding(this.expandedRail() ? 28 : 16)
      }.height('100%').layoutWeight(this.route().name === 'job' ? 54 : 48).align(Alignment.Top)
        .scrollBar(BarState.Off).backgroundColor(this.color('#EEF4FC', '#131F30'))
      }, (page: Route) => this.tab.toString() + ':' + page.name + ':' + page.id + ':' + page.parent)
    }.width('100%').height('100%')
  }

  @Builder
  tabletWelcome() {
    Row({ space: 40 }) {
      Column({ space: 18 }) {
        Image($r('app.media.jojo_brand')).width(68).height(68).borderRadius(17)
        Text('JobPal').fontSize(46).fontWeight(FontWeight.Bold).fontColor(this.ink())
        this.label(this.tr('收藏岗位、跟进投递、安排面试。', 'Save jobs, track progress and plan interviews.'), 19, true)
        this.optionRow('home', this.tr('岗位记录', 'Applications'), '', () => this.finishOnboarding())
        this.optionRow('calendar', this.tr('日程', 'Calendar'), '', () => { this.finishOnboarding(); this.openCalendar(); })
        this.optionRow('stats', this.tr('求职回顾', 'Job review'), '', () => { this.finishOnboarding(); this.selectTab(2); })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding(36).backgroundColor(this.card()).borderRadius(25)
      Column() {
        this.onboarding()
      }.layoutWeight(1).height('100%')
    }.width('100%').height('100%').padding(36)
  }

  private preferenceKey(): string {
    return [this.language, this.appearance, this.systemLanguage, String(this.systemDark)].join(':');
  }

  private async choosePrivacy(mode: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const saved = await this.setting('privacyV2', mode);
    this.busy = false;
    if (!saved) { return; }
    this.privacyMode = mode;
    this.privacyVisible = false;
    if (!this.loaded) { this.read(); }
    if (mode === 'offline') {
      this.commerce.detach();
      this.pro = false;
      this.price = '';
      this.membershipResult = '';
    } else if (this.route().name === 'pro' || this.tab === 3) {
      this.refreshMembership();
    }
  }

  @Builder
  privacyText() {
    Text(this.tr('本政策适用于 Stev Yin 开发的求职记鸿蒙版。无需注册求职记账号即可在本机整理求职记录。',
      'This policy covers JobPal for HarmonyOS by Stev Yin. You can track job applications without registering a JobPal account.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text(this.tr('保存在设备上的数据',
      'Data on your device'))
      .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%')
    Text(this.tr('职位、联系人、跟进记录、简历、附件、面试日程和偏好设置保存在本机，用于检索、提醒和统计。你主动粘贴、分享或选择的内容用于添加记录。选择照片、文件、拍摄附件或写入系统日历时，系统会按需提供相应服务。',
      'Jobs, contacts, follow-ups, resumes, attachments, interviews and preferences stay on your device for search, reminders and statistics. You can add content by pasting, sharing or selecting it. System services handle file and photo selection, camera capture and calendar entries at your request.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text(this.tr('求职记不向开发者上传求职资料，不提供开发者运营的云同步，无广告或分析跟踪。你可以在应用内修改或删除记录。导出或分享前请检查敏感信息，妥善保管备份。接收应用、系统日历及外部文件中的副本需分别删除。清除应用数据或卸载可能永久删除本机记录。',
      'JobPal does not upload job records to the developer or provide developer-hosted sync, advertising or analytics tracking. Edit or delete records in the app. Review sensitive information before sharing, protect backups and delete external copies separately, including those in other apps and calendars. Clearing data or uninstalling can erase local records permanently.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text(this.tr('华为应用内支付',
      'Huawei In-App Purchases'))
      .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%')
    Text(this.tr('华为通过应用内支付服务处理华为账号登录、付款和订单。求职记在打开应用或会员页面、购买或恢复购买时向该服务查询会员权益，在设备上核对商品标识、订单号、交易凭据及有效状态，并将确认订单所需的订单号和购买令牌交还该服务。开发者不会收到你的华为账号密码或银行卡信息。',
      'Huawei handles account sign-in, payment and orders. When you open the app or membership screen, purchase or restore, JobPal checks your entitlement with Huawei. It verifies the product ID, order ID, receipt and validity on your device and returns the order ID and purchase token to Huawei to confirm the transaction. The developer does not receive your Huawei account password or card details.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text(this.tr('你可以不购买会员，继续使用免费功能。华为对账号及支付数据的处理以其服务中提供的隐私声明为准。',
      'You can use the free features without a purchase. Huawei describes its handling of account and payment data in the privacy notice in its service.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text(this.tr('联系我们与行使隐私权利',
      'Contact and privacy rights'))
      .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%')
    Text(this.tr('如你主动发送邮件，开发者仅使用你的邮箱、来信和附件处理请求，在处理所需或依法要求的期限内保留。请通过下方邮箱申请查阅、更正、删除你提供的信息或撤回同意。请勿发送密码、支付凭据或验证码。未成年人请在监护人指导下使用，监护人也可以联系我们。',
      'If you email us, the developer uses your email address, message and attachments only to handle your request, keeping them as needed for that purpose or as required by law. Use the address below to request access, corrections, deletion or withdrawal of consent. Please omit passwords, payment credentials and verification codes. Minors should use the app with a guardian’s guidance. Guardians may also contact us.'))
      .fontSize(15).fontColor(this.ink()).width('100%')
    Text('contact@stevyin.com').fontColor(this.blue()).copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  privacyPrompt() {
    Scroll() {
      Column({ space: 17 }) {
        Text(this.readingPolicy ? this.tr('隐私政策', 'Privacy Policy') : this.tr('请阅读《隐私政策》', 'Please review our Privacy Policy'))
          .fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.ink())
        if (this.readingPolicy) {
          this.privacyText()
          this.primary(this.tr('返回选择', 'Back to options'), () => { this.readingPolicy = false; })
        } else {
          Text(this.tr('求职记将职位、简历和面试等资料保存在本机，按需使用你选择的文件和系统日历。无需注册，不向开发者上传求职资料。',
            'JobPal keeps jobs, resumes and interviews on this device. Files and calendar services are used at your request. No registration or developer upload is required.'))
            .fontSize(16).fontColor(this.ink())
          Text(this.tr('同意后，会员核验和购买会使用华为应用内支付服务处理订单。拒绝后仍可离线使用免费功能，之后可在“我的 → 隐私设置”更改。',
            'With your consent, Huawei processes orders for membership and purchases. Free features remain available offline. Change your choice in Profile → Privacy settings.'))
            .fontSize(16).fontColor(this.ink())
          this.link(this.tr('查看隐私政策全文', 'Read the full Privacy Policy'), () => { this.readingPolicy = true; })
          this.primary(this.tr('同意并继续', 'Agree and continue'), () => this.choosePrivacy('accepted'))
          Button(this.tr('拒绝，仅离线使用', 'Decline and use offline')).type(ButtonType.Capsule).fontSize(16)
            .fontColor(this.ink()).backgroundColor(this.control()).width('100%').constraintSize({ minHeight: 48 })
            .enabled(!this.busy).onClick(() => this.choosePrivacy('offline'))
        }
      }.width('100%').constraintSize({ maxWidth: 520 }).padding(24).backgroundColor(this.card()).borderRadius(24)
    }.width('100%').height('100%').padding(20)
  }

  @Builder
  content() {
    if (!this.loaded) {
      LoadingProgress().color(this.cta()).width(44).height(44)
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.damaged) {
          this.recovery()
        } else if (!this.onboarded) {
          if (this.split()) { this.tabletWelcome() } else { this.onboarding() }
        } else if (this.split()) {
          this.tabletLayout()
        } else {
          ForEach(TAB_ICONS, (icon: string, index: number) => {
            Stack() {
              this.root(index)
            }.width('100%').height('100%')
              .visibility(this.tab === index && !this.routes.length ? Visibility.Visible : Visibility.Hidden)
              .accessibilityLevel(this.tab === index && !this.routes.length ? 'auto' : 'no-hide-descendants')
          }, (icon: string) => icon)
        }
        if (this.route().name === 'form') {
          Column() {
            Column() {
              this.formPage()
            }.width('100%').constraintSize({ maxWidth: this.split() ? this.formType === 'job' ? 1090 : 785 : '100%' }).height('100%')
              .borderRadius(this.split() ? 24 : { topLeft: this.adding() ? 32 : 0, topRight: this.adding() ? 32 : 0 }).clip(true)
          }.width('100%').height('100%').backgroundColor(this.split() ? '#660E1B2E' : this.adding() ? '#C4C7CC' : this.bg())
            .padding(this.split() ? 32 : { top: this.adding() ? 18 : 0 }).onClick(() => {})
        } else if (!this.split() && this.routes.length > 0) {
          ForEach([this.route()], (page: Route) => {
            Column() {
              this.destinationHeader(page)
              Scroll() {
                Column({ space: 11 }) {
                  this.routePage(page)
                }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 20, right: 20, top: 4, bottom: 18 })
              }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
            }.width('100%').height('100%').backgroundColor(this.bg())
          }, (page: Route) => this.tab.toString() + ':' + page.name + ':' + page.id + ':' + page.parent)
        }
      }.width('100%').layoutWeight(1)
      if (!this.split() && this.onboarded && !this.damaged && this.routes.length === 0) {
        Column() {
          this.tabs()
        }.width('100%').padding({ left: 16, right: 16, bottom: 10, top: 3 })
      }
    }
  }

  build() {
    Column() {
      // Rebuild localized builder arguments without discarding navigation or draft state.
      ForEach([this.preferenceKey()], (_key: string) => {
        if (this.privacyVisible) {
          this.privacyPrompt()
        } else {
          this.content()
        }
      }, (key: string) => key)
    }.width('100%').height('100%').backgroundColor(this.bg())
      .onAreaChange((_before: Area, after: Area) => {
        this.availableWidth = Number(after.width);
        this.availableHeight = Number(after.height);
      })
  }
}

