import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';

interface FAQItem {
  question: string;
  answer: string;
}

@Entry
@Component
struct HelpFeedbackPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State expandedFAQ: number = -1;
  @State feedbackText: string = '';
  @State showFeedbackDialog: boolean = false;

  private faqList: FAQItem[] = [
    {
      question: '如何添加新的职位？',
      answer: '在首页点击右上角的 "+" 按钮，或使用 AI 智能解析功能，粘贴职位描述自动填充信息。'
    },
    {
      question: '如何使用 AI 功能？',
      answer: '点击底部导航栏的 AI 图标，可以与 AI 助手对话，获取求职建议、简历优化等帮助。'
    },
    {
      question: '数据会同步到云端吗？',
      answer: '目前数据仅存储在本地设备上。您可以通过"数据导入/导出"功能备份和恢复数据。'
    },
    {
      question: '如何升级到 Pro 版本？',
      answer: '在"我的"页面点击"订阅会员"，选择合适的订阅方案即可升级。Pro 版本享有无限 AI 使用次数等特权。'
    },
    {
      question: '如何修改已添加的职位信息？',
      answer: '点击职位卡片进入详情页，点击右上角的编辑按钮即可修改职位信息。'
    },
    {
      question: 'MBTI 测试结果准确吗？',
      answer: 'MBTI 测试基于经典的16型人格理论，结果仅供参考。建议结合自身实际情况理解结果。'
    }
  ];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 常见问题
          this.SectionHeader('常见问题')

          Column() {
            ForEach(this.faqList, (item: FAQItem, index: number) => {
              Column() {
                // 问题行
                Row() {
                  Text('❓')
                    .fontSize(16)
                    .margin({ right: 12 })

                  Text(item.question)
                    .fontSize(15)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)

                  Text(this.expandedFAQ === index ? '▲' : '▼')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')
                .padding(16)
                .onClick(() => {
                  this.expandedFAQ = this.expandedFAQ === index ? -1 : index;
                })

                // 答案
                if (this.expandedFAQ === index) {
                  Text(item.answer)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .lineHeight(22)
                    .padding({ left: 44, right: 16, bottom: 16 })
                    .width('100%')
                }

                if (index < this.faqList.length - 1) {
                  Divider().color(AppColors.SEPARATOR).margin({ left: 44 })
                }
              }
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 联系我们
          this.SectionHeader('联系我们')

          Column() {
            this.ContactItem('小红书私信', '�', () => {
              this.openXiaohongshu();
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('帮助与反馈')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showFeedbackDialog, this.FeedbackSheet(), {
      height: 400,
      showClose: true
    })
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_TERTIARY)
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  ContactItem(title: string, iconText: string, onClick: () => void) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }

  @Builder
  FeedbackSheet() {
    Column() {
      Text('发送反馈')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 20, bottom: 16 })

      TextArea({ placeholder: '请描述您的问题或建议...', text: this.feedbackText })
        .width('100%')
        .height(150)
        .fontSize(15)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(12)
        .padding(16)
        .margin({ left: 20, right: 20 })
        .onChange((value: string) => {
          this.feedbackText = value;
        })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .fontColor(AppColors.TEXT_SECONDARY)
          .onClick(() => {
            this.showFeedbackDialog = false;
          })

        Button('提交')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#007AFF')
          .fontColor(Color.White)
          .onClick(() => {
            this.submitFeedback();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 20 })
    }
    .width('100%')
  }

  // 打开小红书
  openXiaohongshu(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink('https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8?xsec_token=YBBAZr5TpADz0Bp4-jdYindsiJZXjVDQ4UswwsjOGXIYY=&xsec_source=app_share&xhsshare=CopyLink&appuid=5f128dcf00000000010053d8&apptime=1751873555&share_id=8f5c92dbf13d43b594db3da0045bac93', {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open Xiaohongshu error:', JSON.stringify(error));
      // 如果openLink失败，尝试使用startAbility打开浏览器
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: 'https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8?xsec_token=YBBAZr5TpADz0Bp4-jdYindsiJZXjVDQ4UswwsjOGXIYY=&xsec_source=app_share&xhsshare=CopyLink&appuid=5f128dcf00000000010053d8&apptime=1751873555&share_id=8f5c92dbf13d43b594db3da0045bac93'
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
        promptAction.showToast({
          message: '无法打开小红书',
          duration: 2000
        });
      }
    }
  }

  // 提交反馈
  submitFeedback(): void {
    if (this.feedbackText.trim().length === 0) {
      promptAction.showToast({
        message: '请输入反馈内容',
        duration: 2000
      });
      return;
    }

    // TODO: 发送反馈到服务器
    promptAction.showToast({
      message: '感谢您的反馈！',
      duration: 2000
    });
    
    this.showFeedbackDialog = false;
    this.feedbackText = '';
  }
}
