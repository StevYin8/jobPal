import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { preferences, uniformTypeDescriptor as utd } from '@kit.ArkData';
import { systemShare } from '@kit.ShareKit';
import { LocalFiles, SHARE_LIMIT, digest, encode, readBytes } from '../model/LocalFiles';
import { SharedItem, validLink } from '../model/Tracker';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _param: AbilityConstant.LaunchParam): void {
    this.onConfigurationUpdate(this.context.config);
    this.acceptShare(want);
  }

  onNewWant(want: Want, _param: AbilityConstant.LaunchParam): void {
    this.acceptShare(want);
  }

  onConfigurationUpdate(config: Configuration): void {
    AppStorage.setOrCreate('systemDark', config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    AppStorage.setOrCreate('systemLanguage', config.language ?? 'en');
  }

  onForeground(): void {
    AppStorage.setOrCreate('trackerNow', Date.now());
    AppStorage.setOrCreate('shareUpdated', Date.now());
    this.onConfigurationUpdate(this.context.config);
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.loadContent('pages/Index');
  }

  private async acceptShare(want: Want): Promise<void> {
    if (want.action !== 'ohos.want.action.sendData') {
      return;
    }
    try {
      const mode = preferences.getPreferencesSync(this.context, { name: 'jobpal-settings' }).getSync('privacyV1', '');
      if (mode !== 'accepted' && mode !== 'offline') { return; }
      const files = new LocalFiles(this.context);
      const records = (await systemShare.getSharedData(want)).getRecords().slice(0, 50);
      let failed = false;
      for (const record of records) {
        let attachment = '';
        try {
          const item = new SharedItem();
          item.label = (record.title ?? '').slice(0, 120);
          item.received = Date.now();
          let bytes = new Uint8Array(0);
          if (record.utd === utd.UniformDataType.HYPERLINK) {
            item.link = (record.content ?? '').trim();
            if (!item.link || item.link.length > 8192 || !validLink(item.link)) {
              throw new Error('url');
            }
          } else if (record.utd === utd.UniformDataType.PLAIN_TEXT || record.utd === utd.UniformDataType.TEXT) {
            item.text = (record.content ?? '').trim();
            if (!item.text || item.text.length > 65536 || encode(item.text).length > 65536) {
              throw new Error('share-text');
            }
          } else if ((record.utd === utd.UniformDataType.PNG || record.utd === utd.UniformDataType.JPEG) &&
            record.uri && /^file:\/\/[a-z0-9._-]+\//i.test(record.uri) &&
            !record.uri.toLowerCase().startsWith('file://' + this.context.abilityInfo.bundleName.toLowerCase() + '/')) {
            const incoming = readBytes(record.uri, SHARE_LIMIT);
            bytes = new Uint8Array(incoming);
          } else {
            throw new Error('share-type');
          }
          const hash = await digest(bytes.length ? bytes : encode(item.link + '\n' + item.text));
          item.id = hash.slice(0, 8) + '-' + hash.slice(8, 12) + '-' + hash.slice(12, 16) + '-' +
            hash.slice(16, 20) + '-' + hash.slice(20, 32);
          const library = files.load();
          const current = files.pruneQueue(library);
          if (current.some((entry: SharedItem) => entry.id === item.id) ||
            library.jobs.some((job) => job.shareID === item.id)) {
            continue;
          }
          if (current.length >= 50) {
            throw new Error('share-full');
          }
          if (bytes.length) {
            attachment = files.addImage(bytes);
            item.image = attachment;
          }
          files.saveQueue(current.concat([item]));
        } catch (error) {
          if (attachment) {
            files.removeAsset(attachment);
          }
          failed = true;
        }
      }
      AppStorage.setOrCreate('shareFailed', failed);
    } catch (error) {
      AppStorage.setOrCreate('shareFailed', true);
    }
    AppStorage.setOrCreate('shareUpdated', Date.now());
  }
}
