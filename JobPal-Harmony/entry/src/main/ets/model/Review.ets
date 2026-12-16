import { Event, Interview, Job, Library, activeEvents, day, interviewStart, shiftDay } from './Tracker';

export const METRICS: string[] = ['applied', 'replied', 'interview', 'offer'];
export const DIMENSIONS: string[] = ['location', 'position', 'source', 'resume'];

export class Bin {
  start: string;
  end: string;
  ids: string[];

  constructor(start: string, end: string, ids: string[]) {
    this.start = start;
    this.end = end;
    this.ids = ids;
  }
}

export class Group {
  id: string;
  label: string;
  jobs: Job[];
  converted: number;

  constructor(id: string, label: string, jobs: Job[], converted: number) {
    this.id = id;
    this.label = label;
    this.jobs = jobs;
    this.converted = converted;
  }
}

function midnight(date: string): number {
  return Date.parse(date + 'T00:00:00');
}

export function reviewStart(days: number): string {
  return shiftDay(day(), 1 - days);
}

export function reviewEnd(): string {
  return shiftDay(day(), 1);
}

export function inside(instant: number, start: string, end: string): boolean {
  return instant >= midnight(start) && instant < midnight(end);
}

function eventDates(job: Job, metric: string): number[] {
  const dates = activeEvents(job).filter((event: Event) => metric === 'offer' ?
    (event.stage ?? event.eventType) === 'offer' :
    event.sourceType === 'confirmedMail' && event.eventType !== 'note').map((event: Event) => Date.parse(event.occurredAt));
  if (metric === 'offer' && !dates.length && job.detailedStage === 'offer' && job.statusUpdatedAt) {
    dates.push(Date.parse(job.statusUpdatedAt));
  }
  return dates;
}

export function activity(data: Library, job: Job, metric: string, start: string, end: string): boolean {
  if (metric === 'applied') {
    return inside(Date.parse(job.applicationDate ?? ''), start, end);
  }
  if (metric === 'interview') {
    return data.interviews.some((item: Interview) => item.jobId === job.id && item.status !== 'canceled' &&
      inside(interviewStart(item), start, end));
  }
  return eventDates(job, metric).some((instant: number) => inside(instant, start, end));
}

export function trend(data: Library, days: number, metric: string): Bin[] {
  const result: Bin[] = [];
  const start = reviewStart(days);
  const stride = days === 7 ? 1 : 7;
  for (let offset = 0; offset < days; offset += stride) {
    const lower = shiftDay(start, offset);
    const upper = shiftDay(start, Math.min(offset + stride, days));
    const ids = data.jobs.filter((job: Job) => {
      if (job.isArchived) {
        return false;
      }
      if (metric === 'applied' || metric === 'interview') {
        return activity(data, job, metric, lower, upper);
      }
      const first = Math.min(...eventDates(job, metric).filter((instant: number) => inside(instant, start, reviewEnd())));
      return inside(first, lower, upper);
    }).map((job: Job) => job.id);
    result.push(new Bin(lower, upper, ids));
  }
  return result;
}

export function cohort(data: Library, days: number): Job[] {
  return data.jobs.filter((job: Job) => !job.isArchived && activity(data, job, 'applied', reviewStart(days), reviewEnd()));
}

export function converted(data: Library, job: Job, metric: string): boolean {
  const sent = Date.parse(job.applicationDate ?? '');
  const upper = midnight(reviewEnd());
  if (!Number.isFinite(sent)) {
    return false;
  }
  if (metric === 'applied') {
    return true;
  }
  if (metric === 'interview') {
    return data.interviews.some((item: Interview) => item.jobId === job.id && item.status !== 'canceled' &&
      interviewStart(item) >= sent && interviewStart(item) < upper);
  }
  return eventDates(job, metric).some((instant: number) => instant >= sent && instant < upper);
}

export function groups(data: Library, days: number, dimension: string): Group[] {
  const map = new Map<string, Group>();
  for (const job of cohort(data, days)) {
    let label = job.position;
    if (dimension === 'location') {
      label = job.location;
    } else if (dimension === 'source') {
      label = job.sourceType;
    } else if (dimension === 'resume') {
      label = data.resumes.find((item) => item.id === (job.resumeVersionID ?? job.selectedResumeId))?.name ?? '';
    }
    let group = map.get(label);
    if (!group) {
      group = new Group(label, label, [], 0);
      map.set(label, group);
    }
    group.jobs.push(job);
    if (converted(data, job, 'interview')) {
      group.converted++;
    }
  }
  return Array.from(map.values()).sort((a: Group, b: Group) => b.jobs.length - a.jobs.length || a.label.localeCompare(b.label));
}

export function followups(data: Library): Job[] {
  return data.jobs.filter((job: Job) => !job.isArchived && job.status === 'applied' &&
    Date.parse(job.applicationDate ?? '') <= midnight(shiftDay(day(), -5)) &&
    !activeEvents(job).some((event: Event) => event.sourceType === 'confirmedMail') &&
    !data.interviews.some((item: Interview) => item.jobId === job.id))
    .sort((a: Job, b: Job) => Date.parse(a.applicationDate ?? '') - Date.parse(b.applicationDate ?? '')).slice(0, 3);
}
