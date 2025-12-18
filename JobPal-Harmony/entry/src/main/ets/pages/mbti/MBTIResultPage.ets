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

  // 计算维度百分比
  getPercentage(score1: number, score2: number): number {
    return (score1 / (score1 + score2)) * 100;
  }

  build() {
    Navigation() {
      Scroll() {
        Column({ space: 20 }) {
          if (this.result && this.typeInfo) {
            // 顶部英雄卡片
            this.HeroCard()

            // 维度分析
            this.DimensionAnalysis()

            // 性格描述
            this.PersonalityCard()

            // 核心优势 & 潜在挑战
            this.StrengthsChallengesRow()

            // 职场表现
            this.WorkplaceCard()

            // 人际关系
            this.RelationshipsCard()

            // 成长建议
            this.GrowthCard()

            // 适合职业
            this.CareerCard()

            // 完成按钮
            this.DoneButton()

            // 底部间距
            Column().height(30)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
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
  HeroCard() {
    Column() {
      // 顶部彩色区域 - 带装饰圆圈
      Stack() {
        // 背景渐变
        Column()
          .width('100%')
          .height(260)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [[this.typeInfo!.color, 0], [this.typeInfo!.color + 'B3', 1]]
          })
          .borderRadius(20)

        // 装饰圆圈
        Circle()
          .width(200)
          .height(200)
          .fill(Color.White)
          .opacity(0.1)
          .offset({ x: -100, y: -80 })

        Circle()
          .width(150)
          .height(150)
          .fill(Color.White)
          .opacity(0.1)
          .offset({ x: 120, y: 60 })

        // 内容
        Column({ space: 12 }) {
          // 图标
          Column() {
            Circle()
              .width(80)
              .height(80)
              .fill(Color.White)
              .opacity(0.2)

            Text('✨')
              .fontSize(36)
              .offset({ y: -58 })
          }

          // 类型代码
          Text(this.result!.type)
            .fontSize(48)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)

          // 类型名称
          Text(this.typeInfo!.name)
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .opacity(0.95)

          // 分组标签
          Text('分析师')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.typeInfo!.color)
            .padding({ left: 16, right: 16, top: 6, bottom: 6 })
            .backgroundColor(Color.White)
            .borderRadius(20)
        }
        .padding({ top: 30, bottom: 30 })
      }
      .width('100%')
      .height(260)
    }
    .shadow({
      radius: 20,
      color: this.typeInfo!.color + '4D',
      offsetX: 0,
      offsetY: 10
    })
  }

  @Builder
  DimensionAnalysis() {
    Column({ space: 16 }) {
      Row({ space: 8 }) {
        Text('📊')
          .fontSize(18)
        Text('维度分析')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Column({ space: 14 }) {
        this.ModernDimensionBar('E', '外向', 'I', '内向',
          this.getPercentage(this.result!.scores.E, this.result!.scores.I),
          this.result!.scores.E >= this.result!.scores.I,
          this.typeInfo!.color)

        this.ModernDimensionBar('S', '感觉', 'N', '直觉',
          this.getPercentage(this.result!.scores.S, this.result!.scores.N),
          this.result!.scores.S >= this.result!.scores.N,
          this.typeInfo!.color)

        this.ModernDimensionBar('T', '思考', 'F', '情感',
          this.getPercentage(this.result!.scores.T, this.result!.scores.F),
          this.result!.scores.T >= this.result!.scores.F,
          this.typeInfo!.color)

        this.ModernDimensionBar('J', '判断', 'P', '知觉',
          this.getPercentage(this.result!.scores.J, this.result!.scores.P),
          this.result!.scores.J >= this.result!.scores.P,
          this.typeInfo!.color)
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor(Color.White)
    .borderRadius(20)
    .shadow({
      radius: 10,
      color: '#00000010',
      offsetX: 0,
      offsetY: 4
    })
  }

  @Builder
  ModernDimensionBar(leftLabel: string, leftName: string, rightLabel: string, rightName: string,
    leftPercentage: number, highlightLeft: boolean, accentColor: string) {
    Column({ space: 8 }) {
      // 标签行
      Row() {
        Row({ space: 6 }) {
          Text(leftLabel)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(highlightLeft ? accentColor : '#CCCCCC')
          Text(leftName)
            .fontSize(12)
            .fontColor('#8E8E93')
        }

        Blank()

        Row({ space: 6 }) {
          Text(rightName)
            .fontSize(12)
            .fontColor('#8E8E93')
          Text(rightLabel)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(!highlightLeft ? accentColor : '#CCCCCC')
        }
      }
      .width('100%')

      // 进度条
      Stack({ alignContent: Alignment.Start }) {
        // 背景
        Row()
          .width('100%')
          .height(10)
          .backgroundColor('#F0F0F0')
          .borderRadius(5)

        // 进度
        Row()
          .width(`${Math.max(leftPercentage, 5)}%`)
          .height(10)
          .linearGradient({
            direction: GradientDirection.Right,
            colors: [[accentColor, 0], [accentColor + 'B3', 1]]
          })
          .borderRadius(5)
      }
      .width('100%')
      .height(10)

      // 百分比
      Row() {
        Text(`${Math.round(leftPercentage)}%`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(highlightLeft ? accentColor : '#CCCCCC')

        Blank()

        Text(`${Math.round(100 - leftPercentage)}%`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(!highlightLeft ? accentColor : '#CCCCCC')
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#F9F9F9')
    .borderRadius(14)
  }

  @Builder
  PersonalityCard() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill(this.typeInfo!.color + '26')

          Text('✨')
            .fontSize(16)
            .offset({ y: -28 })
        }

        Text('性格特征')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Text(this.typeInfo!.description)
        .fontSize(15)
        .fontColor('#666666')
        .lineHeight(22)
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[this.typeInfo!.color + '14', 0], [this.typeInfo!.color + '08', 1]]
    })
    .borderRadius(20)
    .border({
      width: 1,
      color: this.typeInfo!.color + '33'
    })
  }

  @Builder
  StrengthsChallengesRow() {
    Column({ space: 16 }) {
      // 核心优势
      this.ModernListCard('⭐', '核心优势', this.typeInfo!.strengths, '#10B981', 'checkmark')

      // 潜在挑战
      this.ModernListCard('💡', '潜在挑战', this.typeInfo!.challenges, '#F59E0B', 'dot')
    }
  }

  @Builder
  ModernListCard(icon: string, title: string, items: string[], iconColor: string, bulletStyle: string) {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill(iconColor + '26')

          Text(icon)
            .fontSize(16)
            .offset({ y: -28 })
        }

        Text(title)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Column({ space: 10 }) {
        ForEach(items, (item: string) => {
          Row({ space: 10 }) {
            if (bulletStyle === 'checkmark') {
              Text('✓')
                .fontSize(16)
                .fontColor(iconColor)
                .fontWeight(FontWeight.Bold)
            } else {
              Circle()
                .width(8)
                .height(8)
                .fill(iconColor)
                .margin({ top: 6 })
            }

            Text(item)
              .fontSize(14)
              .fontColor('#333333')
              .lineHeight(20)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        })
      }
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[iconColor + '1A', 0], [iconColor + '05', 1]]
    })
    .borderRadius(20)
    .border({
      width: 1,
      color: iconColor + '26'
    })
  }

  @Builder
  WorkplaceCard() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill('#3B82F626')

          Text('🏢')
            .fontSize(16)
            .offset({ y: -28 })
        }

        Text('职场表现')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Text('在职场中表现出色，善于分析和解决问题，具有战略思维能力。')
        .fontSize(15)
        .fontColor('#666666')
        .lineHeight(22)
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.White)
    .borderRadius(20)
    .shadow({
      radius: 10,
      color: '#00000010',
      offsetX: 0,
      offsetY: 4
    })
  }

  @Builder
  RelationshipsCard() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill('#EC489926')

          Text('❤️')
            .fontSize(16)
            .offset({ y: -28 })
        }

        Text('人际关系')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Text('在人际交往中注重深度而非广度，喜欢与志同道合的人建立深厚的友谊。')
        .fontSize(15)
        .fontColor('#666666')
        .lineHeight(22)
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [['#EC489914', 0], ['#EC489905', 1]]
    })
    .borderRadius(20)
    .border({
      width: 1,
      color: '#EC489926'
    })
  }

  @Builder
  GrowthCard() {
    Column({ space: 16 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill('#8B5CF626')

          Text('🚀')
            .fontSize(18)
            .offset({ y: -29 })
        }

        Text('成长建议')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      Column({ space: 12 }) {
        ForEach([
          '学会更好地表达情感，增强与他人的情感连接',
          '培养耐心，理解并非所有人都能跟上你的思维节奏',
          '平衡理性与感性，在决策时也要考虑人的因素'
        ], (advice: string, index: number) => {
          Row({ space: 12 }) {
            Column() {
              Circle()
                .width(26)
                .height(26)
                .linearGradient({
                  direction: GradientDirection.RightBottom,
                  colors: [['#8B5CF6', 0], ['#6366F1', 1]]
                })

              Text(`${index + 1}`)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .offset({ y: -20 })
            }

            Text(advice)
              .fontSize(14)
              .fontColor('#333333')
              .lineHeight(20)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#8B5CF60F')
          .borderRadius(14)
          .alignItems(VerticalAlign.Top)
        })
      }
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.White)
    .borderRadius(20)
    .shadow({
      radius: 10,
      color: '#00000010',
      offsetX: 0,
      offsetY: 4
    })
  }

  @Builder
  CareerCard() {
    Column({ space: 16 }) {
      Row({ space: 8 }) {
        Column() {
          Circle()
            .width(36)
            .height(36)
            .fill(this.typeInfo!.color + '26')

          Text('💼')
            .fontSize(16)
            .offset({ y: -28 })
        }

        Text('适合职业')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }

      // 使用Grid布局展示职业标签
      Grid() {
        ForEach(this.typeInfo!.careers, (career: string) => {
          GridItem() {
            Row({ space: 8 }) {
              Text('✓')
                .fontSize(14)
                .fontColor(this.typeInfo!.color)
                .fontWeight(FontWeight.Bold)
              Text(career)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#333333')
              Blank()
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor(Color.White)
            .borderRadius(12)
            .shadow({
              radius: 4,
              color: '#00000008',
              offsetX: 0,
              offsetY: 2
            })
          }
        })
      }
      .columnsTemplate('1fr 1fr')
      .rowsGap(10)
      .columnsGap(10)
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[this.typeInfo!.color + '1A', 0], [this.typeInfo!.color + '08', 1]]
    })
    .borderRadius(20)
    .border({
      width: 1,
      color: this.typeInfo!.color + '33'
    })
  }

  @Builder
  DoneButton() {
    Button() {
      Row({ space: 8 }) {
        Text('完成')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Text('✓')
          .fontSize(18)
      }
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height(50)
    .fontColor(Color.White)
    .linearGradient({
      direction: GradientDirection.Right,
      colors: [[this.typeInfo!.color, 0], [this.typeInfo!.color + 'CC', 1]]
    })
    .borderRadius(16)
    .shadow({
      radius: 12,
      color: this.typeInfo!.color + '66',
      offsetX: 0,
      offsetY: 6
    })
    .margin({ top: 10 })
    .onClick(() => {
      router.back();
    })
  }
}
