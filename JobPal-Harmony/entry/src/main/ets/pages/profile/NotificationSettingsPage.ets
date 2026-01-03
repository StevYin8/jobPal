import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { preferences } from '@kit.ArkData';
import { notificationManager } from '@kit.NotificationKit';
import { common } from '@kit.AbilityKit';

@Entry
@Component
struct NotificationSettingsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State notifyJobReminders: boolean = true;
  @State notifyInterviewReminders: boolean = true;
  @State notifyDeadlineReminders: boolean = true;
  @State notifyTips: boolean = true;
  @State notifyUpdates: boolean = true;
  @State hasNotificationPermission: boolean = false;
  @State isLoading: boolean = true;

  private notificationPrefs: preferences.Preferences | null = null;
  private readonly PREFS_NAME = 'notification_settings';

  async aboutToAppear(): Promise<void> {
    await this.checkNotificationPermission();
    await this.loadSettings();
    this.isLoading = false;
  }

  async checkNotificationPermission(): Promise<void> {
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      this.hasNotificationPermission = enabled;
    } catch (error) {
      console.error('Check notification permission error:', JSON.stringify(error));
      this.hasNotificationPermission = false;
    }
  }

  async requestNotificationPermission(): Promise<void> {
    try {
      await notificationManager.requestEnableNotification();
      await this.checkNotificationPermission();
    } catch (error) {
      console.error('Request notification permission error:', JSON.stringify(error));
    }
  }

  async loadSettings(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.notificationPrefs = await preferences.getPreferences(context, this.PREFS_NAME);

      this.notifyJobReminders = await this.notificationPrefs.get('notifyJobReminders', true) as boolean;
      this.notifyInterviewReminders = await this.notificationPrefs.get('notifyInterviewReminders', true) as boolean;
      this.notifyDeadlineReminders = await this.notificationPrefs.get('notifyDeadlineReminders', true) as boolean;
      this.notifyTips = await this.notificationPrefs.get('notifyTips', true) as boolean;
      this.notifyUpdates = await this.notificationPrefs.get('notifyUpdates', true) as boolean;
    } catch (error) {
      console.error('Load notification settings error:', JSON.stringify(error));
    }
  }

  async saveSetting(key: string, value: boolean): Promise<void> {
    if (!this.notificationPrefs) return;
    try {
      await this.notificationPrefs.put(key, value);
      await this.notificationPrefs.flush();
    } catch (error) {
      console.error('Save notification setting error:', JSON.stringify(error));
    }
  }
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 权限提示
          if (!this.hasNotificationPermission) {
            this.PermissionBanner()
          }

          // 求职提醒
          this.SectionHeader('求职提醒')
          Column() {
            this.NotificationItem(
              '职位申请提醒',
              '在职位申请截止前收到提醒',
              '📮',
              '#007AFF',
              this.notifyJobReminders,
              (isOn: boolean) => {
                this.notifyJobReminders = isOn;
                this.saveSetting('notifyJobReminders', isOn);
              }
            )

            Divider().color(AppColors.SEPARATOR).margin({ left: 60 })

            this.NotificationItem(
              '面试提醒',
              '在面试前12小时和30分钟收到提醒',
              '📅',
              '#FF9500',
              this.notifyInterviewReminders,
              (isOn: boolean) => {
                this.notifyInterviewReminders = isOn;
                this.saveSetting('notifyInterviewReminders', isOn);
              }
            )

            Divider().color(AppColors.SEPARATOR).margin({ left: 60 })

            this.NotificationItem(
              '重要截止日提醒',
              '提醒即将截止的offer和需要回复的事项',
              '⏰',
              '#FF3B30',
              this.notifyDeadlineReminders,
              (isOn: boolean) => {
                this.notifyDeadlineReminders = isOn;
                this.saveSetting('notifyDeadlineReminders', isOn);
              }
            )
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 其他通知
          this.SectionHeader('其他通知')
          Column() {
            this.NotificationItem(
              '求职小贴士',
              '获取求职建议和技巧',
              '💡',
              '#34C759',
              this.notifyTips,
              (isOn: boolean) => {
                this.notifyTips = isOn;
                this.saveSetting('notifyTips', isOn);
              }
            )

            Divider().color(AppColors.SEPARATOR).margin({ left: 60 })

            this.NotificationItem(
              '更新通知',
              '接收应用更新和新功能通知',
              '🔔',
              '#5856D6',
              this.notifyUpdates,
              (isOn: boolean) => {
                this.notifyUpdates = isOn;
                this.saveSetting('notifyUpdates', isOn);
              }
            )
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)

          // 说明文字
          Text('通知设置仅在授予通知权限后生效')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 16 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('通知设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  PermissionBanner() {
    Row() {
      Column() {
        Text('🔔')
          .fontSize(24)
      }
      .width(44)
      .height(44)
      .backgroundColor('#FF950020')
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      Column() {
        Text('通知权限未开启')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text('开启通知以接收面试提醒等重要信息')
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('开启')
        .height(32)
        .fontSize(14)
        .fontColor('#FFFFFF')
        .backgroundColor('#FF9500')
        .borderRadius(16)
        .onClick(() => {
          this.requestNotificationPermission();
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFF8E6')
    .borderRadius(12)
    .margin({ bottom: 24 })
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_TERTIARY)
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  NotificationItem(
    title: string,
    subtitle: string,
    iconText: string,
    iconBgColor: string,
    isEnabled: boolean,
    onChange: (isOn: boolean) => void
  ) {
    Row() {
      Column() {
        Text(iconText)
          .fontSize(18)
      }
      .width(40)
      .height(40)
      .backgroundColor(iconBgColor + '20')
      .borderRadius(20)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      Column() {
        Text(title)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(subtitle)
          .fontSize(12)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: isEnabled })
        .selectedColor('#0088FF')
        .onChange((isOn: boolean) => {
          onChange(isOn);
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .enabled(this.hasNotificationPermission)
    .opacity(this.hasNotificationPermission ? 1 : 0.5)
  }
}
