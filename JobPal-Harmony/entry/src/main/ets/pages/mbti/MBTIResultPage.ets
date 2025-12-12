import { router } from '@kit.ArkUI';
import { MBTIResult, MBTITypeData, MBTIType, MBTITypeInfo } from '../../models/MBTIModel';

interface RouterParams {
  result: MBTIResult;
}

@Entry
@Component
struct MBTIResultPageEntry {
  @State result: MBTIResult | null = null;
  @State typeInfo: MBTITypeInfo | null = null;

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params?.result) {
      this.result = params.result;
      this.typeInfo = MBTITypeData[params.result.type];
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          if (this.result && this.typeInfo) {
            // 类型卡片
            this.TypeCard()

            // 维度分析
            this.DimensionAnalysis()

            // 类型描述
            this.TypeDescription()

            // 适合的职业
            this.CareerSection()

            // 优势与挑战
            this.StrengthsAndChallenges()

            // 操作按钮
            this.ActionButtons()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('测评结果')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  TypeCard() {
    Column() {
      // 类型标识 - iOS风格绿色渐变卡片
      Column() {
        Text(this.result!.type)
          .fontSize(42)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .margin({ bottom: 8 })

        Text(this.typeInfo!.name)
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .opacity(0.9)
      }
      .width('100%')
      .padding({ top: 32, bottom: 32 })
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: [['#34C759', 0], ['#30B350', 0.5], ['#28A745', 1]]
      })
      .borderRadius(16)

      // 简短描述
      Text(this.typeInfo!.description)
        .fontSize(15)
        .fontColor('#666666')
        .textAlign(TextAlign.Center)
        .margin({ top: 16 })
        .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .padding({ top: 20, bottom: 20, left: 16, right: 16 })
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .margin({ bottom: 16 })
  }

  @Builder
  DimensionAnalysis() {
    Column() {
      Text('人格维度')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 16 })

      // EI 维度
      this.DimensionBar('外向 E', 'I 内向', this.result!.scores.E, this.result!.scores.I, '#FF6B6B')
      // SN 维度
      this.DimensionBar('感觉 S', 'N 直觉', this.result!.scores.S, this.result!.scores.N, '#4ECDC4')
      // TF 维度
      this.DimensionBar('思考 T', 'F 情感', this.result!.scores.T, this.result!.scores.F, '#45B7D1')
      // JP 维度
      this.DimensionBar('判断 J', 'P 知觉', this.result!.scores.J, this.result!.scores.P, '#96CEB4')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  DimensionBar(leftLabel: string, rightLabel: string, leftScore: number, rightScore: number, color: string) {
    Column() {
      Row() {
        Text(leftLabel)
          .fontSize(13)
          .fontColor(leftScore >= rightScore ? color : '#999999')
          .fontWeight(leftScore >= rightScore ? FontWeight.Medium : FontWeight.Normal)

        Blank()

        Text(rightLabel)
          .fontSize(13)
          .fontColor(rightScore > leftScore ? color : '#999999')
          .fontWeight(rightScore > leftScore ? FontWeight.Medium : FontWeight.Normal)
      }
      .width('100%')
      .margin({ bottom: 6 })

      Stack() {
        // 背景条
        Row()
          .width('100%')
          .height(8)
          .backgroundColor('#F0F0F0')
          .borderRadius(4)

        // 进度条
        Row() {
          Row()
            .width(`${(leftScore / (leftScore + rightScore)) * 100}%`)
            .height(8)
            .backgroundColor(color)
            .borderRadius(4)
        }
        .width('100%')
        .height(8)
      }
      .width('100%')

      Row() {
        Text(`${leftScore}`)
          .fontSize(12)
          .fontColor('#999999')
        Blank()
        Text(`${rightScore}`)
          .fontSize(12)
          .fontColor('#999999')
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .margin({ bottom: 16 })
  }

  @Builder
  TypeDescription() {
    Column() {
      Text('性格特征')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 12 })

      Text(this.typeInfo!.description)
        .fontSize(15)
        .fontColor('#666666')
        .lineHeight(24)
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  CareerSection() {
    Column() {
      Text('适合的职业')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 12 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.typeInfo!.careers, (career: string) => {
          Text(career)
            .fontSize(14)
            .fontColor(this.typeInfo!.color)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.typeInfo!.color + '15')
            .borderRadius(16)
            .margin({ right: 8, bottom: 8 })
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  StrengthsAndChallenges() {
    Column() {
      // 优势
      Column() {
        Row({ space: 8 }) {
          Text('💪')
            .fontSize(18)
          Text('核心优势')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
        }
        .width('100%')
        .margin({ bottom: 12 })

        ForEach(this.typeInfo!.strengths, (strength: string, index: number) => {
          Row({ space: 8 }) {
            Text('•')
              .fontSize(14)
              .fontColor('#10B981')
            Text(strength)
              .fontSize(14)
              .fontColor('#666666')
          }
          .width('100%')
          .margin({ bottom: 6 })
        })
      }
      .width('100%')
      .margin({ bottom: 20 })
      .alignItems(HorizontalAlign.Start)

      // 挑战
      Column() {
        Row({ space: 8 }) {
          Text('⚡')
            .fontSize(18)
          Text('潜在挑战')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
        }
        .width('100%')
        .margin({ bottom: 12 })

        ForEach(this.typeInfo!.challenges, (challenge: string, index: number) => {
          Row({ space: 8 }) {
            Text('•')
              .fontSize(14)
              .fontColor('#F59E0B')
            Text(challenge)
              .fontSize(14)
              .fontColor('#666666')
          }
          .width('100%')
          .margin({ bottom: 6 })
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  ActionButtons() {
    Column({ space: 12 }) {
      Button('分享结果')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#34C759', 0], ['#28A745', 1]]
        })
        .borderRadius(25)

      Button('重新测评')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#007AFF')
        .backgroundColor('#007AFF15')
        .borderRadius(25)
        .onClick(() => {
          router.replaceUrl({ url: 'pages/mbti/MBTITestPage' });
        })
    }
    .width('100%')
    .margin({ top: 8 })
  }
}
