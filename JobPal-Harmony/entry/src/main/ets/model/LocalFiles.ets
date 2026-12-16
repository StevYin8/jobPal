import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { Library, Job, Resume, SharedItem, copyLibrary } from './Tracker';

export const FILE_LIMIT: number = 25 * 1024 * 1024;
export const SHARE_LIMIT: number = 20 * 1024 * 1024;
export const BACKUP_LIMIT: number = 160 * 1024 * 1024;
export const UUID: RegExp = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const ASSET: RegExp = /^[0-9a-f-]{36}\.(?:img|pdf|txt)$/;

function exists(path: string): boolean {
  try {
    return fs.accessSync(path);
  } catch (error) {
    if ((error as BusinessError).code === 13900002) {
      return false;
    }
    throw new Error('file-access');
  }
}

export function newID(): string {
  return util.generateRandomUUID().toLowerCase();
}

export function encode(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

export function decode(bytes: Uint8Array): string {
  let encoding = 'utf-8';
  if (bytes[0] === 255 && bytes[1] === 254) {
    encoding = 'utf-16le';
    bytes = bytes.subarray(2);
  } else if (bytes[0] === 254 && bytes[1] === 255) {
    encoding = 'utf-16be';
    bytes = bytes.subarray(2);
  }
  return util.TextDecoder.create(encoding, { fatal: true }).decodeToString(bytes).replace(/^\uFEFF/, '');
}

export async function digest(bytes: Uint8Array): Promise<string> {
  const md = cryptoFramework.createMd('SHA256');
  const blob: cryptoFramework.DataBlob = { data: bytes };
  await md.update(blob);
  const hashed = await md.digest();
  return Array.from(hashed.data).map((byte: number) => byte.toString(16).padStart(2, '0')).join('');
}

export async function document(context: common.UIAbilityContext, suffix: string[]): Promise<string> {
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.fileSuffixFilters = suffix;
  const selected = await new picker.DocumentViewPicker(context).select(options);
  return selected[0] ?? '';
}

export async function gallery(context: common.UIAbilityContext): Promise<string> {
  const options = new picker.PhotoSelectOptions();
  options.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE;
  options.maxSelectNumber = 1;
  const selected = await new picker.PhotoViewPicker(context).select(options);
  return selected.photoUris[0] ?? '';
}

export async function exportFile(context: common.UIAbilityContext, name: string, bytes: Uint8Array): Promise<boolean> {
  const options = new picker.DocumentSaveOptions();
  options.newFileNames = [name];
  const selected = await new picker.DocumentViewPicker(context).save(options);
  if (!selected.length) {
    return false;
  }
  writeBytes(selected[0], bytes, false);
  return true;
}

export function readBytes(path: string, limit: number): Uint8Array {
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    const size = fs.statSync(file.fd).size;
    if (size < 0 || size > limit) {
      throw new Error('file-size');
    }
    const data = new Uint8Array(size);
    let offset = 0;
    while (offset < size) {
      const chunk = new ArrayBuffer(Math.min(size - offset, 1024 * 1024));
      const count = fs.readSync(file.fd, chunk, { offset: offset });
      if (count <= 0) {
        throw new Error('short-read');
      }
      data.set(new Uint8Array(chunk, 0, count), offset);
      offset += count;
    }
    return data;
  } finally {
    fs.closeSync(file);
  }
}

function writeBytes(path: string, bytes: Uint8Array, create: boolean): void {
  const mode = fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC | (create ? fs.OpenMode.CREATE : 0);
  const file = fs.openSync(path, mode);
  try {
    let offset = 0;
    while (offset < bytes.length) {
      const chunk = bytes.slice(offset, offset + 1024 * 1024);
      const count = fs.writeSync(file.fd, chunk.buffer, { offset: offset });
      if (count <= 0) {
        throw new Error('short-write');
      }
      offset += count;
    }
    if (create) {
      fs.fsyncSync(file.fd);
    }
  } finally {
    fs.closeSync(file);
  }
}

export function fileName(uri: string): string {
  return decodeURIComponent(uri.slice(uri.lastIndexOf('/') + 1)).replace(/[\\/\u0000-\u001F]/g, '_');
}

export function readBase64(data: string): Uint8Array {
  if (typeof data !== 'string' || !data.length || data.length % 4 !== 0 ||
    data.length > Math.ceil(FILE_LIMIT / 3) * 4 || !/^[A-Za-z0-9+/]+={0,2}$/.test(data)) {
    throw new Error('base64');
  }
  const helper = new util.Base64Helper();
  const bytes = helper.decodeSync(data);
  if (bytes.length > FILE_LIMIT || helper.encodeToStringSync(bytes) !== data) {
    throw new Error('base64');
  }
  return bytes;
}

export class LocalFiles {
  private root: string;
  private snapshot: string;
  private assets: string;
  private queuePath: string;

  constructor(context: common.UIAbilityContext) {
    this.root = context.filesDir;
    this.snapshot = this.root + '/tracker-v1.json';
    this.assets = this.root + '/attachments';
    this.queuePath = this.root + '/shares-v1.json';
    if (!exists(this.assets)) {
      fs.mkdirSync(this.assets);
    }
  }

  load(): Library {
    if (!exists(this.snapshot)) {
      const empty = new Library();
      empty.deviceId = newID();
      return empty;
    }
    const data = JSON.parse(decode(readBytes(this.snapshot, BACKUP_LIMIT))) as Library;
    if (data.schema !== 1 || !UUID.test(data.deviceId) || !Array.isArray(data.jobs) ||
      !Array.isArray(data.interviews) || !Array.isArray(data.mails) || !Array.isArray(data.resumes) ||
      !Array.isArray(data.workflows) || !data.profile?.intention ||
      !Array.isArray(data.chatSessions) || !Array.isArray(data.mbtiResults)) {
      throw new Error('library');
    }
    const jobs = new Set<string>();
    for (const job of data.jobs) {
      if (!UUID.test(job.id) || jobs.has(job.id) || typeof job.companyName !== 'string' ||
        typeof job.position !== 'string' || !Array.isArray(job.applicationEvents) ||
        !Array.isArray(job.descriptionImagePaths) || !job.descriptionImagePaths.every((name: string) => ASSET.test(name))) {
        throw new Error('job');
      }
      jobs.add(job.id);
    }
    if (!data.interviews.every((record) => UUID.test(record.id) && jobs.has(record.jobId)) ||
      !data.resumes.every((resume) => UUID.test(resume.id) && (!resume.filePath || ASSET.test(resume.filePath))) ||
      (data.profile.avatar && !ASSET.test(data.profile.avatar))) {
      throw new Error('references');
    }
    return data;
  }

  save(data: Library): Library {
    const bytes = encode(JSON.stringify(data));
    if (bytes.length > BACKUP_LIMIT) {
      throw new Error('library-size');
    }
    this.atomic(this.snapshot, bytes);
    return copyLibrary(data);
  }

  preserveUnreadable(): void {
    if (exists(this.snapshot)) {
      const destination = this.root + '/damaged-' + Date.now().toString() + '-' + newID() + '.json';
      fs.copyFileSync(this.snapshot, destination);
    }
  }

  original(current: boolean): Uint8Array {
    if (current) {
      return readBytes(this.snapshot, BACKUP_LIMIT);
    }
    const names = fs.listFileSync(this.root).filter((name: string) => /^damaged-\d+-[a-f0-9-]+\.json$/.test(name));
    names.sort();
    if (!names.length) {
      throw new Error('missing-original');
    }
    return readBytes(this.root + '/' + names[names.length - 1], BACKUP_LIMIT);
  }

  path(name: string): string {
    if (!ASSET.test(name)) {
      throw new Error('attachment-path');
    }
    return this.assets + '/' + name;
  }

  uri(name: string): string {
    return fileUri.getUriFromPath(this.path(name));
  }

  addImage(bytes: Uint8Array): string {
    if (!bytes.length || bytes.length > FILE_LIMIT) {
      throw new Error('image-size');
    }
    const source = image.createImageSource(new Uint8Array(bytes).buffer);
    try {
      const info = source.getImageInfoSync(0);
      if (info.size.width * info.size.height > 40000000) {
        throw new Error('image-dimensions');
      }
      const test = source.createPixelMapSync({ desiredSize: { width: 64, height: 64 } });
      test.release().catch(() => {});
    } finally {
      source.release().catch(() => {});
    }
    const name = newID() + '.img';
    this.atomic(this.path(name), bytes);
    return name;
  }

  async addResume(bytes: Uint8Array, name: string, previous: Resume): Promise<Resume> {
    if (!bytes.length || bytes.length > FILE_LIMIT || /[\\/\u0000-\u001F]/.test(name) || /^[.]+$/.test(name)) {
      throw new Error('resume-file');
    }
    const item = JSON.parse(JSON.stringify(previous)) as Resume;
    const kind = name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'txt';
    if (kind === 'txt' && (!name.toLowerCase().endsWith('.txt') || !decode(bytes).trim() || decode(bytes).includes('\u0000'))) {
      throw new Error('resume-text');
    }
    const fingerprint = await digest(bytes);
    const path = newID() + '.' + kind;
    this.atomic(this.path(path), bytes);
    try {
      if (kind === 'pdf') {
        const pdf = this.pdf(path);
        pdf.releaseDocument();
      }
    } catch (error) {
      this.removeAsset(path);
      throw new Error('invalid-pdf');
    }
    item.filePath = path;
    item.fileType = kind;
    item.fileSize = bytes.length.toString();
    item.originalFileName = name;
    item.fileFingerprint = fingerprint;
    return item;
  }

  pdf(name: string): pdfService.PdfDocument {
    const doc = new pdfService.PdfDocument();
    try {
      if (doc.loadDocument(this.path(name)) !== pdfService.ParseResult.PARSE_SUCCESS || doc.getPageCount() < 1) {
        throw new Error('pdf');
      }
      return doc;
    } catch (error) {
      doc.releaseDocument();
      throw new Error('pdf');
    }
  }

  removeAsset(name: string): void {
    try {
      fs.unlinkSync(this.path(name));
    } catch (error) {
      // The next successful load or save can reclaim it.
    }
  }

  shareQueue(): SharedItem[] {
    if (!exists(this.queuePath)) {
      return [];
    }
    const items = JSON.parse(decode(readBytes(this.queuePath, BACKUP_LIMIT))) as SharedItem[];
    if (!Array.isArray(items) || !items.every((entry: SharedItem) => UUID.test(entry.id) &&
      (!entry.image || ASSET.test(entry.image)) && Number.isFinite(entry.received))) {
      throw new Error('share-queue');
    }
    return items;
  }

  saveQueue(items: SharedItem[]): void {
    this.atomic(this.queuePath, encode(JSON.stringify(items)));
  }

  pruneQueue(data: Library): SharedItem[] {
    const all = this.shareQueue();
    const start = Date.now() - 7 * 24 * 60 * 60 * 1000;
    const keep = all.filter((item: SharedItem) => item.received > start &&
      !data.jobs.some((job: Job) => job.shareID === item.id));
    if (keep.length !== all.length) {
      this.saveQueue(keep);
    }
    return keep;
  }

  reclaim(data: Library): void {
    const keep = new Set<string>();
    keep.add(data.profile.avatar);
    data.jobs.forEach((job: Job) => job.descriptionImagePaths.forEach((name: string) => keep.add(name)));
    data.resumes.forEach((resume: Resume) => keep.add(resume.filePath));
    try {
      if (fs.listFileSync(this.root).some((name: string) => /^damaged-\d+-[a-f0-9-]+\.json$/.test(name))) {
        return;
      }
      this.shareQueue().forEach((item: SharedItem) => keep.add(item.image));
      for (const name of fs.listFileSync(this.assets)) {
        if (ASSET.test(name) && !keep.has(name)) {
          this.removeAsset(name);
        } else if (/^[0-9a-f-]{36}\.(?:img|pdf|txt)\.next$/.test(name)) {
          fs.unlinkSync(this.assets + '/' + name);
        }
      }
    } catch (error) {
      // Reclamation is best-effort after the snapshot is published.
    }
  }

  private atomic(path: string, bytes: Uint8Array): void {
    const next = path + '.next';
    try {
      writeBytes(next, bytes, true);
      fs.renameSync(next, path);
    } catch (error) {
      try {
        fs.unlinkSync(next);
      } catch (cleanup) {
        // A later write replaces the incomplete temporary file.
      }
      throw new Error('write');
    }
  }
}
