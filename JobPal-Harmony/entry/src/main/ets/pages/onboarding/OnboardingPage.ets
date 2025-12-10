import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct OnboardingPageEntry {
  @State currentStep: number = 0;

  private steps: OnboardingStep[] = [
    {
      emoji: '👋',
      title: '欢迎使用职派',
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
    {
      emoji: '🤖',
      title: 'AI 职业顾问',
      subtitle: '8种个性化人格',
      description: '选择你喜欢的AI人格，获取专业的求职建议和面试指导'
    },
    {
      emoji: '📊',
      title: '数据分析',
      subtitle: '洞察求职趋势',
      description: '可视化展示求职数据，帮助你了解进度，优化策略'
    }
  ];

  build() {
    Column() {
      // 跳过按钮
      Row() {
        Blank()

        if (this.currentStep < this.steps.length - 1) {
          Text('跳过')
            .fontSize(14)
            .fontColor('#999999')
            .onClick(() => {
              this.finishOnboarding();
            })
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20 })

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

        // 副标题
        Text(this.steps[this.currentStep].subtitle)
          .fontSize(20)
          .fontColor('#0088FF')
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

      // 进度指示器
      Row({ space: 8 }) {
        ForEach(this.steps.map((_, index) => index), (index: number) => {
          Row()
            .width(this.currentStep === index ? 24 : 8)
            .height(8)
            .backgroundColor(this.currentStep === index ? '#0088FF' : '#E0E0E0')
            .borderRadius(4)
            .animation({
              duration: 300,
              curve: Curve.EaseOut
            })
        })
      }
      .margin({ bottom: 40 })

      // 按钮
      Button(this.currentStep === this.steps.length - 1 ? '开始使用' : '继续')
        .width('calc(100% - 80vp)')
        .height(50)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor('#0088FF')
        .borderRadius(25)
        .margin({ bottom: 20 })
        .onClick(() => {
          this.nextStep();
        })

      // 上一步按钮
      if (this.currentStep > 0) {
        Button('上一步')
          .width('calc(100% - 80vp)')
          .height(44)
          .fontSize(14)
          .fontColor('#666666')
          .backgroundColor(Color.Transparent)
          .margin({ bottom: 40 })
          .onClick(() => {
            this.previousStep();
          })
      } else {
        Blank()
          .height(84)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  nextStep(): void {
    if (this.currentStep < this.steps.length - 1) {
      this.currentStep++;
    } else {
      this.finishOnboarding();
    }
  }

  previousStep(): void {
    if (this.currentStep > 0) {
      this.currentStep--;
    }
  }

  async finishOnboarding(): Promise<void> {
    await dataManager.setFirstLaunchComplete();
    router.replaceUrl({ url: 'pages/Index' });
  }
}

interface OnboardingStep {
  emoji: string;
  title: string;
  subtitle: string;
  description: string;
}
