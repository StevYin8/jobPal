export class Stage {
  id: string;
  zh: string;
  en: string;
  status: string;

  constructor(id: string, zh: string, en: string, status: string) {
    this.id = id;
    this.zh = zh;
    this.en = en;
    this.status = status;
  }
}

export const STAGES: Stage[] = [
  new Stage('saved', '意向清单', 'Saved', 'wishlist'),
  new Stage('applied', '已投递', 'Applied', 'applied'),
  new Stage('assessment', '测评 / 笔试', 'Assessment', 'applied'),
  new Stage('recruiterScreen', '招聘初筛', 'Recruiter screen', 'interviewing'),
  new Stage('groupInterview', '群面', 'Group interview', 'interviewing'),
  new Stage('interview', '面试中', 'Interview', 'interviewing'),
  new Stage('firstRound', '一面', 'First round', 'interviewing'),
  new Stage('secondRound', '二面', 'Second round', 'interviewing'),
  new Stage('finalRound', '终面', 'Final round', 'interviewing'),
  new Stage('offer', 'Offer', 'Offer', 'offer'),
  new Stage('rejected', '已拒绝', 'Rejected', 'rejected'),
  new Stage('withdrawn', '已撤回', 'Withdrawn', 'rejected')
];

export class Event {
  id: string = '';
  applicationID: string = '';
  eventType: string = 'manualStageSet';
  occurredAt: string = '';
  stageEffectiveAt?: string;
  sourceType: string = 'manual';
  sourceMessageHash?: string;
  summary?: string;
  supersedesEventID?: string;
  reversesEventID?: string;
  createdAt: string = '';
  stage?: string;
  schemaVersion: number = 2;
  creationMutationID: string = '';
  createdByDeviceID: string = '';
  payloadHash: string = 'local';
}

export class MutationMetadata {
  schemaVersion: number = 2;
  revision: number = 1;
  mutationID: string = '';
  modifiedAt: string = '';
  modifiedByDeviceID: string = '';
}

export class Action {
  id: string = '';
  applicationID: string = '';
  title: string = '';
  dueAt?: string;
  timeZoneIdentifier?: string;
  reminderOffsetsSeconds: number[] = [];
  notificationIDs: string[] = [];
  isCompleted: boolean = false;
  completedAt?: string;
  syncMetadata?: MutationMetadata;
}

export class Job {
  id: string = '';
  companyName: string = '';
  position: string = '';
  status: string = 'wishlist';
  applicationDate?: string;
  salary: string = '';
  location: string = '';
  description: string = '';
  notes: string = '';
  contactPerson: string = '';
  contactEmail: string = '';
  contactPhone: string = '';
  isFavorite: boolean = false;
  isPinned: boolean = false;
  isArchived: boolean = false;
  selectedResumeId?: string;
  resumeVersionID?: string;
  jobUrl: string = '';
  descriptionType: string = 'text';
  descriptionImagePaths: string[] = [];
  statusUpdatedAt?: string;
  createdAt: string = '';
  workflowTemplateID: string = 'international';
  customWorkflowID?: string;
  customStageID?: string;
  detailedStage: string = 'saved';
  sourceType: string = 'manual';
  sourceURL?: string;
  externalJobID?: string;
  jobDescriptionSnapshot?: string;
  snapshotCapturedAt?: string;
  nextActionID?: string;
  applicationEvents: Event[] = [];
  nextAction?: Action;
  interviews: Interview[] = [];
  migrationVersion: number = 2;
  sample: boolean = false;
  shareID?: string;
}

export class Interview {
  id: string = '';
  jobId: string = '';
  jobTitle: string = '';
  companyName: string = '';
  type: string = 'video';
  customTypeName: string = '';
  date: string = '';
  startTime: string = '09:00';
  endTime: string = '10:00';
  location: string = '';
  notes: string = '';
  status: string = 'scheduled';
  result: string = 'none';
  feedback: string = '';
  reflectionQuestions: string = '';
  reflectionPreparation: string = '';
  isAddedToCalendar: boolean = false;
}

export class Resume {
  id: string = '';
  name: string = '';
  fileType: string = 'txt';
  fileSize: string = '';
  filePath: string = '';
  originalFileName: string = '';
  fileFingerprint?: string;
  fileURLString?: string;
  versionName: string = '';
  createdAt: string = '';
  lastUpdated: string = '';
  isDefault: boolean = false;
}

export class SalaryRange {
  min: number = 0;
  max: number = 0;
}

export class Intention {
  id?: string;
  position?: string;
  workCities?: string[];
  salaryRange?: SalaryRange;
  jobType?: string;
  searchAvailability?: string;
  createdAt?: string;
  updatedAt?: string;
  titles: string[] = [];
  cities: string[] = [];
  salaryMinimum: string = '';
  salaryMaximum: string = '';
  state: string = '';
  industries: string[] = [];
  employmentTypes: string[] = [];
  experience: string = '';
  education: string = '';
}

export class Profile {
  name: string = '';
  headline: string = '';
  avatar: string = '';
  intention: Intention = new Intention();
}

export class CustomStage {
  id: string = '';
  name: string = '';
  baseStage: string = 'saved';
  legacyStatus?: string;
  mappedEventTypes?: string[];
  order?: number;
}

export class Workflow {
  id: string = '';
  name: string = '';
  stages: CustomStage[] = [];
  createdAt?: string;
  updatedAt?: string;
}

export class Mail {
  id: string = '';
  fingerprint: string = '';
  sender: string = '';
  subject: string = '';
  body: string = '';
  received: string = '';
  proposed: string = '';
  reschedule: boolean = false;
  state: string = 'ignored';
  jobId?: string;
}

export class SharedItem {
  id: string = '';
  label: string = '';
  text: string = '';
  link: string = '';
  image: string = '';
  received: number = 0;
}

export class Library {
  schema: number = 1;
  deviceId: string = '';
  jobs: Job[] = [];
  interviews: Interview[] = [];
  resumes: Resume[] = [];
  mails: Mail[] = [];
  workflows: Workflow[] = [];
  profile: Profile = new Profile();
  chatSessions: Object[] = [];
  mbtiResults: Object[] = [];
}

export function copyLibrary(data: Library): Library {
  return JSON.parse(JSON.stringify(data)) as Library;
}

export function stageFor(id: string): Stage {
  return STAGES.find((item: Stage) => item.id === id) ?? STAGES[0];
}

export function normalizeStage(status: string): string {
  if (status === 'interviewing') {
    return 'interview';
  }
  return stageFor(status).id;
}

export function day(value: Date = new Date()): string {
  return value.getFullYear().toString() + '-' + pad(value.getMonth() + 1) + '-' + pad(value.getDate());
}

export function pad(number: number): string {
  return number.toString().padStart(2, '0');
}

export function shiftDay(value: string, delta: number): string {
  const date = new Date(value + 'T12:00:00');
  date.setDate(date.getDate() + delta);
  return day(date);
}

export function localDay(iso: string): string {
  return day(new Date(iso));
}

export function validDay(value: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(value) && localDay(value + 'T12:00:00') === value;
}

export function validTime(value: string): boolean {
  return /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value);
}

export function timestamp(date: string, time: string = '12:00'): string {
  return new Date(date + 'T' + time + ':00').toISOString();
}

export function interviewStart(record: Interview): number {
  return Date.parse(localDay(record.date) + 'T' + record.startTime + ':00');
}

export function eventOrder(a: Event, b: Event): number {
  return Date.parse(a.createdAt) - Date.parse(b.createdAt) || a.id.toLowerCase().localeCompare(b.id.toLowerCase());
}

export function activeEvents(job: Job): Event[] {
  const known = new Set<string>();
  const rootByEvent = new Map<string, string>();
  const headByRoot = new Map<string, Event>();
  const reversedRoots = new Set<string>();
  for (const event of job.applicationEvents.slice().sort(eventOrder)) {
    if (known.has(event.id) || event.applicationID !== job.id) {
      continue;
    }
    known.add(event.id);
    if (event.reversesEventID) {
      const root = rootByEvent.get(event.reversesEventID);
      if (root !== undefined) {
        reversedRoots.add(root);
        headByRoot.delete(root);
      }
      continue;
    }
    const root = event.supersedesEventID ? rootByEvent.get(event.supersedesEventID) : event.id;
    if (root !== undefined && !reversedRoots.has(root)) {
      rootByEvent.set(event.id, root);
      headByRoot.set(root, event);
    }
  }
  return Array.from(headByRoot.values());
}

function priority(source: string): number {
  if (source === 'manual') {
    return 2;
  }
  return source === 'confirmedMail' ? 1 : 0;
}

export function applyProjection(job: Job): void {
  const events = activeEvents(job).filter((event: Event) => event.stageEffectiveAt !== undefined);
  events.sort((a: Event, b: Event) => Date.parse(a.stageEffectiveAt ?? '') - Date.parse(b.stageEffectiveAt ?? '') ||
    priority(a.sourceType) - priority(b.sourceType) || eventOrder(a, b));
  const last = events[events.length - 1];
  if (last) {
    const stage = STAGES.find((item: Stage) => item.id === (last.stage ?? last.eventType));
    if (stage) {
      job.detailedStage = stage.id;
      job.statusUpdatedAt = last.stageEffectiveAt;
    }
  }
  job.status = stageFor(job.detailedStage).status;
}

export function eventFor(job: Job, id: string, deviceId: string, type: string, effective: string,
  summary: string, stage?: string, mailHash?: string): Event {
  const event = new Event();
  event.id = id;
  event.applicationID = job.id;
  event.eventType = type;
  event.stage = stage;
  event.stageEffectiveAt = stage ? effective : undefined;
  event.occurredAt = effective;
  event.createdAt = new Date().toISOString();
  event.creationMutationID = id;
  event.createdByDeviceID = deviceId;
  event.sourceType = mailHash ? 'confirmedMail' : 'manual';
  event.sourceMessageHash = mailHash;
  event.summary = summary;
  return event;
}

export function validLink(value: string): boolean {
  return value === '' || /^https?:\/\/[^\s/?#]+(?:[/?#][^\s]*)?$/i.test(value);
}

export function classify(mail: Mail): void {
  const value = mail.subject + '\n' + mail.body;
  mail.reschedule = /改期|重新安排|reschedul/i.test(value);
  if (/遗憾|不再考虑|未通过|unfortunately|not (?:proceed|move forward)|unsuccessful/i.test(value)) {
    mail.proposed = 'rejected';
  } else if (/录用|录取|offer letter|pleased to offer|job offer/i.test(value)) {
    mail.proposed = 'offer';
  } else if (/终面|final interview/i.test(value)) {
    mail.proposed = 'finalRound';
  } else if (mail.reschedule || /面试|interview/i.test(value)) {
    mail.proposed = 'interview';
  } else if (/测评|笔试|assessment|coding test/i.test(value)) {
    mail.proposed = 'assessment';
  } else if (/投递|申请已|application received|thank you for applying/i.test(value)) {
    mail.proposed = 'applied';
  }
  mail.state = mail.proposed ? 'pending' : 'ignored';
}

export function jobRank(job: Job): number {
  return ['offer', 'interviewing', 'applied', 'wishlist', 'rejected'].indexOf(job.status);
}

export function deleteJob(data: Library, id: string): void {
  data.jobs = data.jobs.filter((item: Job) => item.id !== id);
  data.interviews = data.interviews.filter((item: Interview) => item.jobId !== id);
}
