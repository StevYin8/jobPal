import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct ProfilePageEntry {
  @State userName: string = '';
  @State isPro: boolean = false;
  @State jobCount: number = 0;
  @State resumeCount: number = 0;
  @State showNameEditor: boolean = false;
  @State editingName: string = '';

  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  loadData(): void {
    this.userName = dataManager.userName || '求职者';
    this.isPro = dataManager.isPro;
    this.jobCount = dataManager.getJobs().length;
    this.resumeCount = dataManager.getResumes().length;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 用户信息卡片
          this.UserInfoCard()

          // 统计信息
          this.StatsRow()

          // 功能菜单
          this.MenuSection('求职管理', [
            { title: '简历管理', icon: $r('sys.symbol.doc_text_fill'), page: 'pages/profile/ResumeManagementPage' },
            { title: '归档职位', icon: $r('sys.symbol.archivebox_fill'), page: '' },
            { title: '数据导入/导出', icon: $r('sys.symbol.arrow_left_arrow_right'), page: '' }
          ])

          this.MenuSection('会员服务', [
            { title: '订阅会员', icon: $r('sys.symbol.crown_fill'), page: 'pages/profile/SubscriptionPage', highlight: true },
            { title: 'AI 使用情况', icon: $r('sys.symbol.chart_bar_fill'), page: '' }
          ])

          this.MenuSection('设置', [
            { title: '外观设置', icon: $r('sys.symbol.paintbrush_fill'), page: 'pages/profile/SettingsPage' },
            { title: '通知设置', icon: $r('sys.symbol.bell_fill'), page: '' },
            { title: '隐私设置', icon: $r('sys.symbol.lock_fill'), page: '' }
          ])

          this.MenuSection('支持', [
            { title: '帮助与反馈', icon: $r('sys.symbol.questionmark_circle_fill'), page: '' },
            { title: '关于', icon: $r('sys.symbol.info_circle_fill'), page: 'pages/profile/AboutPage' }
          ])

          // 版本信息
          Text('版本 1.0.0')
            .fontSize(12)
            .fontColor('#CCCCCC')
            .margin({ top: 24, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('我的')
    .titleMode(NavigationTitleMode.Full)
    .bindSheet($$this.showNameEditor, this.NameEditorSheet(), {
      height: 200,
      showClose: true
    })
  }

  @Builder
  UserInfoCard() {
    Column() {
      Row() {
        // 头像
        Column() {
          Text(this.userName.charAt(0).toUpperCase())
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
        .width(70)
        .height(70)
        .backgroundColor('#0088FF')
        .borderRadius(35)
        .justifyContent(FlexAlign.Center)
        .margin({ right: 16 })

        // 用户信息
        Column() {
          Row({ space: 8 }) {
            Text(this.userName)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')

            Image($r('sys.symbol.pencil'))
              .width(16)
              .height(16)
              .fillColor('#999999')
              .onClick(() => {
                this.editingName = this.userName;
                this.showNameEditor = true;
              })
          }

          if (this.isPro) {
            Row({ space: 4 }) {
              Image($r('sys.symbol.crown_fill'))
                .width(14)
                .height(14)
                .fillColor('#FFD700')
              Text('Pro 会员')
                .fontSize(13)
                .fontColor('#FFD700')
            }
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor('#FFF8DC')
            .borderRadius(12)
            .margin({ top: 8 })
          } else {
            Text('免费用户')
              .fontSize(13)
              .fontColor('#999999')
              .margin({ top: 8 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      // 升级按钮（非Pro用户显示）
      if (!this.isPro) {
        Button('升级 Pro 解锁全部功能')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor('#FFD700')
          .borderRadius(22)
          .margin({ top: 16 })
          .onClick(() => {
            router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
          })
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  StatsRow() {
    Row() {
      this.StatItem('职位', this.jobCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color('#E5E5E5')

      this.StatItem('简历', this.resumeCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color('#E5E5E5')

      this.StatItem('面试', dataManager.getAllInterviews().length.toString())
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .justifyContent(FlexAlign.SpaceAround)
  }

  @Builder
  StatItem(label: string, value: string) {
    Column() {
      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0088FF')

      Text(label)
        .fontSize(12)
        .fontColor('#666666')
        .margin({ top: 4 })
    }
  }

  @Builder
  MenuSection(title: string, items: MenuItem[]) {
    Column() {
      Text(title)
        .fontSize(13)
        .fontColor('#999999')
        .margin({ bottom: 8, left: 4 })

      Column() {
        ForEach(items, (item: MenuItem, index: number) => {
          Row() {
            Image(item.icon)
              .width(22)
              .height(22)
              .fillColor(item.highlight ? '#FFD700' : '#666666')
              .margin({ right: 12 })

            Text(item.title)
              .fontSize(16)
              .fontColor('#000000')
              .layoutWeight(1)

            Image($r('sys.symbol.chevron_right'))
              .width(16)
              .height(16)
              .fillColor('#CCCCCC')
          }
          .width('100%')
          .height(52)
          .padding({ left: 16, right: 16 })
          .onClick(() => {
            if (item.page) {
              router.pushUrl({ url: item.page });
            }
          })

          if (index < items.length - 1) {
            Divider()
              .color('#F0F0F0')
              .margin({ left: 50 })
          }
        })
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(12)
    }
    .width('100%')
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  NameEditorSheet() {
    Column() {
      Text('修改名称')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      TextInput({ placeholder: '请输入名称', text: this.editingName })
        .width('100%')
        .height(44)
        .fontSize(16)
        .backgroundColor('#F5F5F5')
        .borderRadius(8)
        .padding({ left: 12, right: 12 })
        .margin({ left: 20, right: 20 })
        .onChange((value: string) => {
          this.editingName = value;
        })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(22)
          .onClick(() => {
            this.showNameEditor = false;
          })

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#0088FF')
          .borderRadius(22)
          .onClick(() => {
            this.saveName();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 20 })
    }
    .width('100%')
  }

  async saveName(): Promise<void> {
    if (this.editingName.trim().length > 0) {
      await dataManager.setUserName(this.editingName.trim());
      this.userName = this.editingName.trim();
    }
    this.showNameEditor = false;
  }
}

interface MenuItem {
  title: string;
  icon: Resource;
  page: string;
  highlight?: boolean;
}
