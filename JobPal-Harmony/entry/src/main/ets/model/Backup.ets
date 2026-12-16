import { util } from '@kit.ArkTS';
import { Action, Event, Intention, Interview, Job, Library, MutationMetadata, Profile, Resume, SalaryRange, Workflow,
  applyProjection, localDay, normalizeStage, stageFor, validTime } from './Tracker';
import { FILE_LIMIT, LocalFiles, UUID, decode, encode, newID, readBase64, readBytes } from './LocalFiles';

class JobRecord {
  job: Job = new Job();
  descriptionImagesData?: string[];
}

class ResumeRecord {
  resume: Resume = new Resume();
  fileData?: string;
  originalFileName?: string;
}

class ArchiveProfile {
  name: string = '';
  headline: string = '';
  intention?: Intention;
}

export class Archive {
  version: string = '2.2';
  exportDate: string = new Date().toISOString();
  jobs: JobRecord[] = [];
  interviews: Interview[] = [];
  resumes: ResumeRecord[] = [];
  workflows: Workflow[] = [];
  profile?: ArchiveProfile;
  chatSessions: Object[] = [];
  mbtiResults: Object[] = [];

  attachmentCount(): number {
    return this.jobs.reduce((total: number, item: JobRecord) => total + (item.descriptionImagesData?.length ?? 0), 0) +
      this.resumes.filter((item: ResumeRecord) => item.fileData !== undefined).length;
  }
}

function key(value: string): string {
  if (typeof value !== 'string' || !UUID.test(value)) {
    throw new Error('uuid');
  }
  return value.toLowerCase();
}

function date(value: string | number | undefined, defaultValue?: string): string | undefined {
  if (value === undefined || value === null) {
    return defaultValue;
  }
  if (typeof value !== 'number' && (typeof value !== 'string' || !/^\d{4}-\d\d-\d\dT/.test(value))) {
    throw new Error('date');
  }
  const epoch = typeof value === 'number' ? value * 1000 + 978307200000 : Date.parse(value);
  if (!Number.isFinite(epoch)) {
    throw new Error('date');
  }
  return new Date(epoch).toISOString();
}

function unique(values: string[]): Set<string> {
  const ids = new Set(values);
  if (ids.size !== values.length) {
    throw new Error('duplicate');
  }
  return ids;
}

function normalizeInterview(item: Interview): Interview {
  item.id = key(item.id);
  item.jobId = key(item.jobId);
  item.date = date(item.date) ?? '';
  if (!item.date || !validTime(item.startTime) || !validTime(item.endTime) || item.startTime >= item.endTime) {
    throw new Error('interview');
  }
  item.customTypeName = item.customTypeName ?? '';
  item.status = item.status ?? 'scheduled';
  item.result = item.result ?? 'none';
  item.location = item.location ?? '';
  item.notes = item.notes ?? '';
  item.isAddedToCalendar = false;
  return item;
}

function normalizeJob(item: Job): void {
  item.id = key(item.id);
  if (typeof item.companyName !== 'string' || typeof item.position !== 'string' ||
    !item.companyName.trim() || !item.position.trim()) {
    throw new Error('job');
  }
  item.applicationDate = date(item.applicationDate);
  item.statusUpdatedAt = date(item.statusUpdatedAt);
  item.createdAt = date(item.createdAt, item.applicationDate ?? new Date(0).toISOString()) ?? '';
  item.snapshotCapturedAt = date(item.snapshotCapturedAt);
  item.salary = item.salary ?? '';
  item.location = item.location ?? '';
  item.description = item.description ?? '';
  item.notes = item.notes ?? '';
  item.contactPerson = item.contactPerson ?? '';
  item.contactEmail = item.contactEmail ?? '';
  item.contactPhone = item.contactPhone ?? '';
  item.jobUrl = item.jobUrl ?? '';
  item.sourceType = item.sourceType ?? 'manual';
  item.isArchived = item.isArchived ?? false;
  item.isPinned = item.isPinned ?? false;
  item.isFavorite = item.isFavorite ?? false;
  item.sample = false;
  item.shareID = undefined;
  item.workflowTemplateID = item.workflowTemplateID ?? 'international';
  item.detailedStage = item.detailedStage ?? normalizeStage(item.status);
  item.migrationVersion = item.migrationVersion ?? 2;
  item.selectedResumeId = item.selectedResumeId ? key(item.selectedResumeId) : undefined;
  item.resumeVersionID = item.resumeVersionID ? key(item.resumeVersionID) : undefined;
  item.customWorkflowID = item.customWorkflowID ? key(item.customWorkflowID) : undefined;
  item.customStageID = item.customStageID ? key(item.customStageID) : undefined;
  item.applicationEvents = item.applicationEvents ?? [];
  item.applicationEvents.forEach((event: Event) => {
    event.id = key(event.id);
    event.applicationID = key(event.applicationID);
    if (event.applicationID !== item.id) {
      throw new Error('wrong-application');
    }
    event.occurredAt = date(event.occurredAt) ?? item.createdAt;
    event.createdAt = date(event.createdAt) ?? event.occurredAt;
    event.stageEffectiveAt = date(event.stageEffectiveAt);
    event.supersedesEventID = event.supersedesEventID ? key(event.supersedesEventID) : undefined;
    event.reversesEventID = event.reversesEventID ? key(event.reversesEventID) : undefined;
  });
  unique(item.applicationEvents.map((event: Event) => event.id));
  if (item.nextAction) {
    const action: Action = item.nextAction;
    action.id = key(action.id);
    if (key(action.applicationID) !== item.id || typeof action.title !== 'string') {
      throw new Error('action');
    }
    action.applicationID = item.id;
    action.dueAt = date(action.dueAt);
    action.completedAt = date(action.completedAt);
    action.notificationIDs = [];
    action.reminderOffsetsSeconds = action.reminderOffsetsSeconds ?? [];
    item.nextActionID = action.id;
  } else {
    item.nextActionID = undefined;
  }
  applyProjection(item);
}

export function importPreview(bytes: Uint8Array): Archive {
  const value = JSON.parse(decode(bytes)) as Archive | Job[];
  const archive = new Archive();
  if (Array.isArray(value)) {
    archive.jobs = (value as Job[]).map((job: Job) => {
      const item = new JobRecord();
      item.job = job;
      return item;
    });
  } else {
    const input = value as Archive;
    if (!['2.0', '2.1', '2.2'].includes(input.version) || !Array.isArray(input.jobs)) {
      throw new Error('archive');
    }
    archive.jobs = input.jobs;
    archive.interviews = input.interviews ?? [];
    archive.resumes = input.resumes ?? [];
    archive.workflows = input.workflows ?? [];
    archive.chatSessions = input.chatSessions ?? [];
    archive.mbtiResults = input.mbtiResults ?? [];
    archive.profile = input.profile;
  }
  if (archive.profile) {
    const incoming = archive.profile;
    const profile = new Profile();
    profile.name = incoming.name ?? '';
    profile.headline = incoming.headline ?? '';
    if (incoming.intention && Array.isArray(incoming.intention.titles)) {
      profile.intention = incoming.intention;
    } else {
      if (incoming.intention) {
        const intention = incoming.intention;
        profile.intention.titles = intention.position ? [intention.position] : [];
        profile.intention.cities = intention.workCities ?? [];
        profile.intention.industries = incoming.intention?.industries ?? [];
        profile.intention.experience = incoming.intention?.experience ?? '';
        profile.intention.education = incoming.intention?.education ?? '';
        profile.intention.employmentTypes = intention.jobType ? [intention.jobType] : [];
        profile.intention.state = intention.searchAvailability ?? '';
        profile.intention.salaryMinimum = intention.salaryRange?.min.toString() ?? '';
        profile.intention.salaryMaximum = intention.salaryRange?.max.toString() ?? '';
      }
    }
    const normalized = new ArchiveProfile();
    normalized.name = profile.name;
    normalized.headline = profile.headline;
    normalized.intention = profile.intention;
    archive.profile = normalized;
  }
  for (const workflow of archive.workflows) {
    workflow.id = key(workflow.id);
    if (typeof workflow.name !== 'string' || !Array.isArray(workflow.stages) || !workflow.stages.length) {
      throw new Error('workflow');
    }
    workflow.stages.sort((a, b) => (a.order ?? 0) - (b.order ?? 0));
    workflow.stages.forEach((stage) => {
      stage.id = key(stage.id);
      stage.baseStage = stage.baseStage ?? normalizeStage(stage.legacyStatus ?? '');
    });
    unique(workflow.stages.map((stage) => stage.id));
    workflow.createdAt = date(workflow.createdAt);
    workflow.updatedAt = date(workflow.updatedAt);
  }
  unique(archive.workflows.map((item: Workflow) => item.id));
  const standalone = unique(archive.interviews.map((item: Interview) => key(item.id)));
  archive.interviews.forEach(normalizeInterview);
  const jobIds = unique(archive.jobs.map((item: JobRecord) => key(item.job.id)));
  for (const item of archive.jobs) {
    normalizeJob(item.job);
    if (item.descriptionImagesData && (!Array.isArray(item.descriptionImagesData) ||
      item.descriptionImagesData.length > 5)) {
      throw new Error('attachments');
    }
    const imageNames = item.job.descriptionImagePaths ?? [];
    if (!Array.isArray(imageNames) || imageNames.some((name: string) =>
      typeof name !== 'string' || !name || /[\\/\u0000-\u001F]/.test(name) || /^\.+$/.test(name))) {
      throw new Error('attachment-name');
    }
    if (imageNames.length > (item.descriptionImagesData?.length ?? 0)) {
      throw new Error('missing-image');
    }
    item.job.descriptionImagePaths = [];
    for (const nested of item.job.interviews ?? []) {
      normalizeInterview(nested);
      if (nested.jobId !== item.job.id) {
        throw new Error('parent');
      }
      const existing = archive.interviews.find((record: Interview) => record.id === nested.id);
      if (existing && existing.jobId !== nested.jobId) {
        throw new Error('parent');
      }
      if (!standalone.has(nested.id)) {
        archive.interviews.push(nested);
        standalone.add(nested.id);
      }
    }
    item.job.interviews = [];
  }
  for (const item of archive.resumes) {
    const resume = item.resume;
    resume.id = key(resume.id);
    if (typeof resume.name !== 'string' || !resume.name.trim()) {
      throw new Error('resume');
    }
    if (!item.fileData && (resume.filePath || resume.fileURLString)) {
      throw new Error('missing-resume');
    }
    resume.filePath = '';
    resume.fileURLString = undefined;
    resume.isDefault = resume.isDefault ?? false;
    resume.fileType = (resume.fileType ?? 'txt').toLowerCase();
    resume.fileSize = resume.fileSize ?? '';
    resume.lastUpdated = date(resume.lastUpdated, new Date(0).toISOString()) ?? '';
    resume.createdAt = date(resume.createdAt, resume.lastUpdated) ?? '';
    resume.versionName = resume.versionName ?? resume.name;
    resume.originalFileName = item.originalFileName ?? resume.originalFileName ?? ('Resume.' + resume.fileType);
    if (typeof resume.originalFileName !== 'string' || !resume.originalFileName ||
      /[\\/\u0000-\u001F]/.test(resume.originalFileName) || /^\.+$/.test(resume.originalFileName)) {
      throw new Error('attachment-name');
    }
  }
  const resumeIds = unique(archive.resumes.map((item: ResumeRecord) => item.resume.id));
  if (!archive.interviews.every((item: Interview) => jobIds.has(item.jobId))) {
    throw new Error('parent');
  }
  for (const item of archive.jobs) {
    checkJobReferences(item.job, resumeIds, archive.workflows);
  }
  return archive;
}

function checkJobReferences(job: Job, resumes: Set<string>, workflows: Workflow[]): void {
  if ((job.selectedResumeId && !resumes.has(job.selectedResumeId)) ||
    (job.resumeVersionID && !resumes.has(job.resumeVersionID))) {
    throw new Error('resume-reference');
  }
  const flow = workflows.find((item: Workflow) => item.id === job.customWorkflowID);
  if ((job.customWorkflowID && !flow) ||
    (job.customStageID && !flow?.stages.some((stage) => stage.id === job.customStageID))) {
    throw new Error('workflow-reference');
  }
}

export class RestoreResult {
  data: Library = new Library();
  attachments: string[] = [];
  skipped: number = 0;
}

export async function prepareRestore(files: LocalFiles, local: Library, archive: Archive, replace: boolean,
  takeProfile: boolean): Promise<RestoreResult> {
  const result = new RestoreResult();
  const out = result.data;
  out.deviceId = local.deviceId || newID();
  out.mails = local.mails;
  out.profile = local.profile;
  if (takeProfile && archive.profile) {
    const profile = new Profile();
    profile.name = archive.profile.name;
    profile.headline = archive.profile.headline;
    profile.intention = archive.profile.intention ?? new Intention();
    profile.avatar = local.profile.avatar;
    out.profile = profile;
  }
  out.chatSessions = replace || !local.chatSessions.length ? archive.chatSessions : local.chatSessions;
  out.mbtiResults = replace || !local.mbtiResults.length ? archive.mbtiResults : local.mbtiResults;
  out.workflows = replace ? [] : local.workflows.slice();
  out.resumes = replace ? [] : local.resumes.slice();
  out.jobs = replace ? [] : local.jobs.slice();
  out.interviews = replace ? [] : local.interviews.slice();
  try {
    for (const workflow of archive.workflows) {
      if (out.workflows.some((item: Workflow) => item.id === workflow.id)) {
        result.skipped++;
      } else {
        out.workflows.push(workflow);
      }
    }
    for (const item of archive.resumes) {
      for (const data of item.fileData ? [item.fileData] : []) {
        readBase64(data);
      }
      if (out.resumes.some((resume: Resume) => resume.id === item.resume.id)) {
        result.skipped++;
        continue;
      }
      let next = JSON.parse(JSON.stringify(item.resume)) as Resume;
      if (item.fileData) {
        next = await files.addResume(readBase64(item.fileData), next.originalFileName, next);
        result.attachments.push(next.filePath);
      }
      if (out.resumes.some((resume: Resume) => resume.isDefault)) {
        next.isDefault = false;
      }
      out.resumes.push(next);
    }
    for (const item of archive.jobs) {
      if (out.jobs.some((job: Job) => job.id === item.job.id)) {
        item.descriptionImagesData?.forEach((data: string) => { readBase64(data); });
        result.skipped++;
        continue;
      }
      const next = JSON.parse(JSON.stringify(item.job)) as Job;
      next.descriptionImagePaths = (item.descriptionImagesData ?? []).map((data: string) => {
        const name = files.addImage(readBase64(data));
        result.attachments.push(name);
        return name;
      });
      checkJobReferences(next, new Set(out.resumes.map((resume: Resume) => resume.id)), out.workflows);
      out.jobs.push(next);
    }
    for (const item of archive.interviews) {
      if (out.interviews.some((record: Interview) => record.id === item.id)) {
        result.skipped++;
      } else {
        out.interviews.push(item);
      }
    }
    return result;
  } catch (error) {
    result.attachments.forEach((path: string) => files.removeAsset(path));
    throw new Error('restore');
  }
}

export function createArchive(files: LocalFiles, data: Library): Uint8Array {
  const output = new Archive();
  const base64 = new util.Base64Helper();
  output.jobs = data.jobs.map((job: Job) => {
    const item = new JobRecord();
    item.job = JSON.parse(JSON.stringify(job)) as Job;
    item.job.shareID = undefined;
    item.descriptionImagesData = job.descriptionImagePaths.map((path: string) =>
      base64.encodeToStringSync(readBytes(files.path(path), FILE_LIMIT)));
    if (item.job.nextAction) {
      const metadata = new MutationMetadata();
      metadata.mutationID = item.job.nextAction.id;
      metadata.modifiedAt = job.statusUpdatedAt ?? job.createdAt;
      metadata.modifiedByDeviceID = data.deviceId;
      item.job.nextAction.syncMetadata = metadata;
      item.job.nextAction.notificationIDs = [];
    }
    item.job.descriptionType = item.descriptionImagesData.length && !job.description ? 'images' : 'text';
    return item;
  });
  output.interviews = data.interviews.map((interview: Interview) => {
    const copy = JSON.parse(JSON.stringify(interview)) as Interview;
    copy.isAddedToCalendar = false;
    return copy;
  });
  output.resumes = data.resumes.map((resume: Resume) => {
    const item = new ResumeRecord();
    item.resume = JSON.parse(JSON.stringify(resume)) as Resume;
    item.originalFileName = resume.originalFileName || undefined;
    item.resume.filePath = '';
    item.resume.fileURLString = resume.filePath ? resume.originalFileName : undefined;
    if (resume.filePath) {
      item.fileData = base64.encodeToStringSync(readBytes(files.path(resume.filePath), FILE_LIMIT));
    }
    return item;
  });
  output.profile = new ArchiveProfile();
  output.profile.name = data.profile.name;
  output.profile.headline = data.profile.headline;
  const intention = JSON.parse(JSON.stringify(data.profile.intention)) as Intention;
  intention.id = intention.id ?? data.deviceId;
  intention.position = intention.titles[0] ?? '';
  intention.workCities = intention.cities;
  intention.salaryRange = new SalaryRange();
  intention.salaryRange.min = Number(intention.salaryMinimum) || 0;
  intention.salaryRange.max = Number(intention.salaryMaximum) || 0;
  const kind = intention.employmentTypes[0] ?? '';
  intention.jobType = ['full_time', 'part_time', 'internship', 'freelance'].includes(kind) ? kind : 'full_time';
  if (!['student', 'fresh', 'junior', 'mid', 'senior', 'expert'].includes(intention.experience)) {
    intention.experience = 'junior';
  }
  if (!['high_school', 'associate', 'bachelor', 'master', 'phd', 'unlimited'].includes(intention.education)) {
    intention.education = 'bachelor';
  }
  intention.createdAt = intention.createdAt ?? output.exportDate;
  intention.updatedAt = output.exportDate;
  intention.searchAvailability = ['looking', 'open', 'paused'].includes(intention.state) ? intention.state : undefined;
  output.profile.intention = intention;
  output.workflows = data.workflows.map((workflow: Workflow) => {
    const saved = JSON.parse(JSON.stringify(workflow)) as Workflow;
    saved.createdAt = saved.createdAt ?? output.exportDate;
    saved.updatedAt = output.exportDate;
    saved.stages.forEach((stage, index) => {
      stage.order = index;
      stage.legacyStatus = stageFor(stage.baseStage).status;
      stage.mappedEventTypes = stage.mappedEventTypes ??
        [['groupInterview', 'firstRound', 'secondRound'].includes(stage.baseStage) ? 'interview' : stage.baseStage];
    });
    return saved;
  });
  output.chatSessions = data.chatSessions;
  output.mbtiResults = data.mbtiResults;
  return encode(JSON.stringify(output));
}

function icsEscape(value: string): string {
  return value.replace(/\\/g, '\\\\').replace(/\r\n|\r|\n/g, '\\n').replace(/[,;]/g, '\\$&');
}

function icsTime(value: string): string {
  return new Date(value).toISOString().replace(/[:-]/g, '').replace(/\.\d{3}Z$/, 'Z');
}

export function calendarFile(item: Interview, job: Job): Uint8Array {
  const date = localDay(item.date);
  const lines = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//JobPal//Interview//EN',
    'BEGIN:VEVENT', 'UID:' + item.id + '@jobpal.local', 'DTSTAMP:' + icsTime(new Date().toISOString()),
    'DTSTART:' + icsTime(date + 'T' + item.startTime), 'DTEND:' + icsTime(date + 'T' + item.endTime),
    'SUMMARY:' + icsEscape(job.companyName + ' · ' + job.position), 'LOCATION:' + icsEscape(item.location),
    'DESCRIPTION:' + icsEscape(item.notes), 'END:VEVENT', 'END:VCALENDAR'];
  return encode(lines.join('\r\n') + '\r\n');
}
