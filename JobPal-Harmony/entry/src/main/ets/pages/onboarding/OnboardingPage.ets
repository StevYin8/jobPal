import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct OnboardingPageEntry {
  @State currentStep: number = 0;
  @State showAIWelcome: boolean = false;
  @State aiGreeting: string = '';
  @State isLoadingAI: boolean = false;

  private steps: OnboardingStep[] = [
    {
      emoji: '👋',
      title: '欢迎使用 JobPal\u00A0求职记',
      subtitle: '你的智能求职助手',
      description: '帮助你高效管理求职过程，让每一次投递都更有价值'
    },
    {
      emoji: '📋',
      title: '记录求职进度',
      subtitle: '轻松管理每个职位',
      description: '添加职位信息，追踪投递状态，再也不会遗漏任何机会'
    },
    {
      emoji: '📅',
      title: '管理面试安排',
      subtitle: '日历视图一目了然',
      description: '清晰查看所有面试，设置提醒，从容应对每场面试'
    },
    // TODO: 单机版暂时注释掉AI相关的指引，后续版本恢复
    // {
    //   emoji: '🤖',
    //   title: 'AI 职业顾问',
    //   subtitle: '8种个性化人格',
    //   description: '选择你喜欢的AI人格，获取专业的求职建议和面试指导'
    // },
    {
      emoji: '📊',
      title: '数据分析',
      subtitle: '洞察求职趋势',
      description: '可视化展示求职数据，帮助你了解进度，优化策略'
    }
  ];

  // TODO: 单机版暂时注释掉AI相关的问候语，后续版本恢复
  // private aiGreetings: string[] = [
  //   '你好！我是你的AI求职助手 🎯\n\n无论你是应届生还是职场老手，我都会陪伴你走过求职的每一步。从简历优化到面试准备，有任何问题随时问我！',
  //   '欢迎来到JobPal 求职记！✨\n\n作为你的AI助手，我可以帮你分析职位匹配度、准备面试问题、优化简历内容。让我们一起找到理想的工作吧！',
  //   'Hi！准备好开启求职之旅了吗？🚀\n\n我会帮你追踪每一次投递，分析求职数据，提供个性化建议。记住，每一次尝试都在让你离目标更近！'
  // ];
  private aiGreetings: string[] = [
    '你好！欢迎使用 JobPal 🎯\n\n无论你是应届生还是职场老手，JobPal 都会陪伴你走过求职的每一步。轻松记录投递、管理面试，让求职更高效！',
    '欢迎来到JobPal 求职记！✨\n\n这里可以帮你记录每一次投递，管理面试安排，分析求职数据。让我们一起找到理想的工作吧！',
    'Hi！准备好开启求职之旅了吗？🚀\n\n用 JobPal 追踪每一次投递，管理面试日程，分析求职进度。记住，每一次尝试都在让你离目标更近！'
  ];

  build() {
    Column() {
      if (this.showAIWelcome) {
        // AI欢迎页面 + 示例数据选择
        this.AIWelcomeView()
      } else {
        // 功能介绍步骤
        this.StepView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  @Builder
  StepView() {
    Column() {
      // 顶部进度指示器
      Row({ space: 8 }) {
        ForEach(this.steps.map((_, index) => index), (index: number) => {
          Row()
            .layoutWeight(1)
            .height(4)
            .backgroundColor(index <= this.currentStep ? '#007AFF' : '#E0E0E0')
            .borderRadius(2)
        })
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 20 })

      // 跳过按钮
      Row() {
        Blank()

        Text('跳过')
          .fontSize(14)
          .fontColor('#999999')
          .onClick(() => {
            this.showAIWelcomeScreen();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12 })

      Blank()
        .layoutWeight(1)

      // 内容区域
      Column() {
        // Emoji
        Text(this.steps[this.currentStep].emoji)
          .fontSize(80)
          .margin({ bottom: 24 })

        // 标题
        Text(this.steps[this.currentStep].title)
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .textAlign(TextAlign.Center)
          .width('100%')
          .wordBreak(WordBreak.NORMAL)
          .maxLines(2)

        // 副标题
        Text(this.steps[this.currentStep].subtitle)
          .fontSize(20)
          .fontColor('#007AFF')
          .margin({ top: 8 })
          .textAlign(TextAlign.Center)

        // 描述
        Text(this.steps[this.currentStep].description)
          .fontSize(15)
          .fontColor('#666666')
          .lineHeight(24)
          .margin({ top: 16 })
          .textAlign(TextAlign.Center)
          .padding({ left: 40, right: 40 })
      }
      .width('100%')

      Blank()
        .layoutWeight(1)

      // 按钮区域 - 固定高度确保位置一致
      Column() {
        // 主按钮
        Button(this.currentStep === this.steps.length - 1 ? '开始使用' : '继续')
          .width('calc(100% - 48vp)')
          .height(54)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#007AFF')
          .borderRadius(14)
          .onClick(() => {
            this.nextStep();
          })

        // 上一步按钮（占位保持高度一致）
        if (this.currentStep > 0) {
          Button('上一步')
            .width('calc(100% - 48vp)')
            .height(44)
            .fontSize(15)
            .fontColor('#666666')
            .backgroundColor(Color.Transparent)
            .margin({ top: 12 })
            .onClick(() => {
              this.previousStep();
            })
        } else {
          // 占位空白，保持按钮位置一致
          Blank()
            .height(56)
        }
      }
      .width('100%')
      .padding({ bottom: 30 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  AIWelcomeView() {
    Column() {
      // 顶部进度指示器（全部完成）
      Row({ space: 8 }) {
        ForEach(this.steps.map((_, index) => index), () => {
          Row()
            .layoutWeight(1)
            .height(4)
            .backgroundColor('#007AFF')
            .borderRadius(2)
        })
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 20 })

      Blank()
        .layoutWeight(1)

      // AI头像
      Column() {
        Text('✨')
          .fontSize(40)
      }
      .width(100)
      .height(100)
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: [['#007AFF', 0], ['#AF52DE', 1]]
      })
      .borderRadius(50)
      .justifyContent(FlexAlign.Center)

      // AI消息气泡
      if (this.isLoadingAI) {
        Row({ space: 8 }) {
          ForEach([0, 1, 2], () => {
            Circle()
              .width(10)
              .height(10)
              .fill('#007AFF')
          })
        }
        .padding({ top: 20, bottom: 20 })
      } else {
        Text(this.aiGreeting)
          .fontSize(16)
          .fontColor('#000000')
          .textAlign(TextAlign.Center)
          .lineHeight(24)
          .padding(20)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .margin({ left: 24, right: 24, top: 24 })
      }

      Blank()
        .layoutWeight(1)

      // 选项按钮
      if (!this.isLoadingAI) {
        Column({ space: 12 }) {
          // 加载示例数据
          Button() {
            Row() {
              Text('📄')
                .fontSize(18)
                .margin({ right: 12 })

              Column() {
                Text('加载示例数据')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')

                Text('先体验完整功能')
                  .fontSize(12)
                  .fontColor('#FFFFFF')
                  .opacity(0.8)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Text('>')
                .fontSize(18)
                .fontColor('#FFFFFF')
            }
            .width('100%')
            .padding({ left: 20, right: 20 })
          }
          .width('calc(100% - 48vp)')
          .height(60)
          .backgroundColor('#007AFF')
          .borderRadius(12)
          .onClick(() => {
            this.loadSampleDataAndFinish();
          })

          // 直接开始记录
          Button() {
            Row() {
              Text('➕')
                .fontSize(18)
                .margin({ right: 12 })

              Text('直接开始记录')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')

              Blank()

              Text('>')
                .fontSize(18)
                .fontColor('#C0C0C0')
            }
            .width('100%')
            .padding({ left: 20, right: 20 })
          }
          .width('calc(100% - 48vp)')
          .height(54)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .onClick(() => {
            this.finishOnboarding();
          })
        }
        .margin({ bottom: 40 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  nextStep(): void {
    if (this.currentStep < this.steps.length - 1) {
      this.currentStep++;
    } else {
      this.showAIWelcomeScreen();
    }
  }

  previousStep(): void {
    if (this.currentStep > 0) {
      this.currentStep--;
    }
  }

  showAIWelcomeScreen(): void {
    this.showAIWelcome = true;
    this.loadAIGreeting();
  }

  loadAIGreeting(): void {
    this.isLoadingAI = true;

    // 模拟加载延迟
    setTimeout(() => {
      const randomIndex = Math.floor(Math.random() * this.aiGreetings.length);
      this.aiGreeting = this.aiGreetings[randomIndex];
      this.isLoadingAI = false;
    }, 800);
  }

  async loadSampleDataAndFinish(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    await dataManager.initialize(context);
    await dataManager.loadSampleData();
    await dataManager.setFirstLaunchComplete();
    router.replaceUrl({ url: 'pages/Index' });
  }

  async finishOnboarding(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    await dataManager.initialize(context);
    await dataManager.setFirstLaunchComplete();
    router.replaceUrl({ url: 'pages/Index' });
  }

  // 打开外部URL
  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      // 如果openLink失败，尝试使用startAbility打开浏览器
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: url
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
      }
    }
  }
}

interface OnboardingStep {
  emoji: string;
  title: string;
  subtitle: string;
  description: string;
}
