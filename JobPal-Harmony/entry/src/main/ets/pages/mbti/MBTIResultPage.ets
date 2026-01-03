import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { MBTIResult, MBTITypeData, MBTIType, MBTITypeInfo, MBTIGroupNames } from '../../models/MBTIModel';

interface RouterParams {
  result: MBTIResult;
}

@Entry
@Component
struct MBTIResultPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State result: MBTIResult | null = null;
  @State typeInfo: MBTITypeInfo | null = null;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params?.result) {
      this.result = params.result;
      this.typeInfo = MBTITypeData[params.result.type];
    }
  }

  getPercentage(score1: number, score2: number): number {
    const total = score1 + score2;
    if (total === 0) return 50;
    return (score1 / total) * 100;
  }

  getGroupName(): string {
    if (!this.typeInfo) return '';
    return MBTIGroupNames[this.typeInfo.group] || '';
  }

  getGroupIcon(): string {
    if (!this.typeInfo) return '✨';
    switch (this.typeInfo.group) {
      case 'analyst': return '🧠';
      case 'diplomat': return '💚';
      case 'sentinel': return '🛡️';
      case 'explorer': return '🎯';
      default: return '✨';
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column({ space: 16 }) {
          if (this.result && this.typeInfo) {
            // 顶部结果卡片
            this.buildHeroCard()

            // 四维度分析
            this.buildDimensionCard()

            // 性格描述
            this.buildDescriptionCard()

            // 优势与挑战
            this.buildStrengthsCard()
            this.buildChallengesCard()

            // 适合职业
            this.buildCareersCard()

            // 职场表现
            this.buildWorkplaceCard()

            // 人际关系
            this.buildRelationshipsCard()

            // 职业发展建议
            this.buildCareerAdviceCard()

            // 成长建议
            this.buildGrowthCard()

            // 完成按钮
            Button('完成')
              .width('100%')
              .height(52)
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(this.typeInfo!.color)
              .borderRadius(26)
              .margin({ top: 8 })
              .onClick(() => router.back())

            Column().height(20)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
    }
    .title('测评结果')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  buildHeroCard() {
    Column() {
      // 顶部渐变背景
      Stack() {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [[this.typeInfo!.color, 0], [this.typeInfo!.color + 'DD', 1]]
          })

        Column({ space: 8 }) {
          Text(this.getGroupIcon())
            .fontSize(40)

          Text(this.result!.type)
            .fontSize(42)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)

          Text(this.typeInfo!.name)
            .fontSize(20)
            .fontColor(Color.White)
            .opacity(0.9)

          Text(this.getGroupName())
            .fontSize(13)
            .fontColor(this.typeInfo!.color)
            .backgroundColor(Color.White)
            .padding({ left: 14, right: 14, top: 5, bottom: 5 })
            .borderRadius(12)
            .margin({ top: 4 })
        }
        .padding({ top: 24, bottom: 24 })
      }
      .width('100%')
      .height(200)
      .borderRadius(16)
    }
  }

  @Builder
  buildDimensionCard() {
    Column({ space: 12 }) {
      Text('维度分析')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width('100%')

      this.buildDimensionRow('E', '外向', 'I', '内向',
        this.getPercentage(this.result!.scores.E, this.result!.scores.I))

      this.buildDimensionRow('S', '感觉', 'N', '直觉',
        this.getPercentage(this.result!.scores.S, this.result!.scores.N))

      this.buildDimensionRow('T', '思考', 'F', '情感',
        this.getPercentage(this.result!.scores.T, this.result!.scores.F))

      this.buildDimensionRow('J', '判断', 'P', '知觉',
        this.getPercentage(this.result!.scores.J, this.result!.scores.P))
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildDimensionRow(leftCode: string, leftName: string, rightCode: string, rightName: string, leftPercent: number) {
    Column({ space: 6 }) {
      Row() {
        Row({ space: 4 }) {
          Text(leftCode)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(leftPercent >= 50 ? this.typeInfo!.color : '#CCCCCC')
          Text(leftName)
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
        }

        Blank()

        Row({ space: 4 }) {
          Text(rightName)
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
          Text(rightCode)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(leftPercent < 50 ? this.typeInfo!.color : '#CCCCCC')
        }
      }
      .width('100%')

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(8)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(4)

        Row()
          .width(`${Math.max(leftPercent, 3)}%`)
          .height(8)
          .backgroundColor(this.typeInfo!.color)
          .borderRadius(4)
      }
      .width('100%')

      Row() {
        Text(`${Math.round(leftPercent)}%`)
          .fontSize(12)
          .fontColor(leftPercent >= 50 ? this.typeInfo!.color : '#AAAAAA')
        Blank()
        Text(`${Math.round(100 - leftPercent)}%`)
          .fontSize(12)
          .fontColor(leftPercent < 50 ? this.typeInfo!.color : '#AAAAAA')
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  buildDescriptionCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('✨')
          .fontSize(16)
        Text('性格特征')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      Text(this.typeInfo!.description)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(24)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildStrengthsCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('💪')
          .fontSize(16)
        Text('核心优势')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      ForEach(this.typeInfo!.strengths, (item: string) => {
        Row({ space: 8 }) {
          Text('✓')
            .fontSize(14)
            .fontColor('#34C759')
            .fontWeight(FontWeight.Bold)
          Text(item)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildChallengesCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('⚡')
          .fontSize(16)
        Text('潜在挑战')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      ForEach(this.typeInfo!.challenges, (item: string) => {
        Row({ space: 8 }) {
          Circle()
            .width(6)
            .height(6)
            .fill('#FF9500')
            .margin({ top: 7 })
          Text(item)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
        .alignItems(VerticalAlign.Top)
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildCareersCard() {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Text('💼')
          .fontSize(16)
        Text('适合职业')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.typeInfo!.careers, (career: string) => {
          Text(career)
            .fontSize(13)
            .fontColor(this.typeInfo!.color)
            .backgroundColor(this.typeInfo!.color + '15')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(14)
            .margin({ right: 8, bottom: 8 })
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildWorkplaceCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('🏢')
          .fontSize(16)
        Text('职场表现')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      Text(this.typeInfo!.workplace)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(24)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildRelationshipsCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('🤝')
          .fontSize(16)
        Text('人际关系')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      Text(this.typeInfo!.relationships)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(24)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildGrowthCard() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text('🌱')
          .fontSize(16)
        Text('成长建议')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      ForEach(this.typeInfo!.growth, (item: string, index: number) => {
        Row({ space: 8 }) {
          Text(`${index + 1}`)
            .fontSize(12)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Bold)
            .width(20)
            .height(20)
            .textAlign(TextAlign.Center)
            .backgroundColor(this.typeInfo!.color)
            .borderRadius(10)
          Text(item)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .layoutWeight(1)
            .lineHeight(22)
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
        .alignItems(VerticalAlign.Top)
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildCareerAdviceCard() {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Text('🎯')
          .fontSize(16)
        Text('职业发展建议')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')

      // 根据类型给出具体的职业发展建议
      Column({ space: 8 }) {
        this.buildAdviceItem('求职策略', this.getJobSearchAdvice())
        this.buildAdviceItem('面试技巧', this.getInterviewAdvice())
        this.buildAdviceItem('职业规划', this.getCareerPlanAdvice())
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(16)
  }

  @Builder
  buildAdviceItem(title: string, content: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.typeInfo!.color)
      Text(content)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(22)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.typeInfo!.color + '08')
    .borderRadius(10)
  }

  // 根据MBTI类型获取求职策略建议
  getJobSearchAdvice(): string {
    switch (this.result!.type) {
      case 'INTJ': return '利用你的战略思维，提前研究目标公司的发展方向和痛点，在求职信中展示你能为公司带来的长期价值。';
      case 'INTP': return '准备好展示你解决复杂问题的案例，技术岗位面试时可以主动分享你的思考过程和创新方案。';
      case 'ENTJ': return '发挥你的领导力优势，在简历中突出你带领团队达成目标的经历，展示你的决策能力和执行力。';
      case 'ENTP': return '展示你的创新思维和适应能力，准备多个不同角度的解决方案，让面试官看到你的思维广度。';
      case 'INFJ': return '在求职中强调你对公司使命和价值观的认同，展示你理解他人需求并提供帮助的能力。';
      case 'INFP': return '寻找与你价值观契合的公司，在面试中真诚表达你对工作意义的追求和创造性贡献。';
      case 'ENFJ': return '利用你的人际网络，通过内推获得机会，面试时展示你激励团队和培养人才的经历。';
      case 'ENFP': return '展示你的热情和创意，准备生动的故事来说明你如何在工作中创造积极影响。';
      case 'ISTJ': return '准备详实的工作成果数据，展示你的可靠性和执行力，强调你对流程和质量的把控能力。';
      case 'ISFJ': return '强调你的服务意识和团队协作能力，准备具体案例说明你如何支持团队和照顾细节。';
      case 'ESTJ': return '展示你的组织管理能力和项目经验，用数据说明你带来的效率提升和成果。';
      case 'ESFJ': return '发挥你的人际优势，在面试中展示你的团队协调能力和客户服务经验。';
      case 'ISTP': return '准备技术实操案例，展示你解决实际问题的能力，强调你的动手能力和冷静应对能力。';
      case 'ISFP': return '准备作品集展示你的创意和审美，在面试中表达你对工作细节和品质的追求。';
      case 'ESTP': return '展示你的行动力和应变能力，准备你快速解决问题和抓住机会的案例。';
      case 'ESFP': return '发挥你的社交魅力，在面试中展示你的热情和感染力，强调你创造积极氛围的能力。';
      default: return '根据你的性格特点，找到最适合你的求职方式。';
    }
  }

  // 根据MBTI类型获取面试技巧建议
  getInterviewAdvice(): string {
    switch (this.result!.type) {
      case 'INTJ': return '面试时注意展示你的亲和力，避免显得过于冷漠。可以适当分享你对团队合作的看法。';
      case 'INTP': return '提前准备好结构化的回答，避免过于发散。面试时注意与面试官保持眼神交流。';
      case 'ENTJ': return '注意倾听面试官的问题，避免过于强势。展示你愿意接受反馈和持续学习的态度。';
      case 'ENTP': return '控制好回答的长度，避免跑题。展示你能够专注完成项目的能力。';
      case 'INFJ': return '自信地表达你的观点，不要过于谦虚。准备好具体的成就案例来支撑你的能力。';
      case 'INFP': return '提前准备好应对压力面试的策略，保持冷静。用具体数据和案例支撑你的回答。';
      case 'ENFJ': return '注意不要过度承诺，实事求是地介绍你的能力。展示你也能独立完成工作的一面。';
      case 'ENFP': return '保持专注，避免过于兴奋而偏离主题。准备好具体的成果数据来证明你的能力。';
      case 'ISTJ': return '面试时可以适当展示你的灵活性，说明你能够适应变化。多分享你的想法和见解。';
      case 'ISFJ': return '自信地展示你的成就，不要过于谦虚。准备好主动提问的问题清单。';
      case 'ESTJ': return '注意倾听，给面试官充分的表达空间。展示你也能接受不同意见的开放态度。';
      case 'ESFJ': return '准备好应对批评性问题的策略，保持专业。展示你独立思考和决策的能力。';
      case 'ISTP': return '面试时多表达你的想法，不要过于沉默。准备好展示你团队合作的经历。';
      case 'ISFP': return '提前准备好自我介绍和常见问题的回答，增强自信。主动展示你的作品和成就。';
      case 'ESTP': return '面试时注意控制节奏，给出深思熟虑的回答。展示你也能进行长期规划的能力。';
      case 'ESFP': return '保持专业，避免过于随意。准备好具体的工作成果来证明你的能力。';
      default: return '根据你的性格特点，调整面试策略，展示最好的自己。';
    }
  }

  // 根据MBTI类型获取职业规划建议
  getCareerPlanAdvice(): string {
    switch (this.result!.type) {
      case 'INTJ': return '适合走专家路线或管理路线，建议在某一领域深耕，逐步承担更大的战略规划责任。';
      case 'INTP': return '适合技术专家路线，建议持续学习新技术，可以考虑技术架构师或研究员方向。';
      case 'ENTJ': return '天生的领导者，建议积累管理经验，向高管或创业方向发展。';
      case 'ENTP': return '适合创新和咨询类工作，建议在多个领域积累经验，可以考虑创业或咨询顾问。';
      case 'INFJ': return '适合需要洞察力和同理心的工作，建议在咨询、教育或人力资源领域发展。';
      case 'INFP': return '适合创意和价值驱动的工作，建议在写作、设计或心理咨询领域深耕。';
      case 'ENFJ': return '适合人才培养和团队管理，建议向培训、人力资源或教育管理方向发展。';
      case 'ENFP': return '适合需要创意和人际互动的工作，建议在市场营销、公关或创意产业发展。';
      case 'ISTJ': return '适合需要精确和可靠的工作，建议在财务、审计或项目管理领域深耕。';
      case 'ISFJ': return '适合服务和支持类工作，建议在医疗、教育或行政管理领域发展。';
      case 'ESTJ': return '适合运营和管理工作，建议积累管理经验，向运营总监或总经理方向发展。';
      case 'ESFJ': return '适合需要人际协调的工作，建议在人力资源、客户服务或活动策划领域发展。';
      case 'ISTP': return '适合技术和实操类工作，建议在工程、技术或数据分析领域深耕。';
      case 'ISFP': return '适合创意和审美相关工作，建议在设计、艺术或用户体验领域发展。';
      case 'ESTP': return '适合需要快速决策和行动的工作，建议在销售、创业或项目管理领域发展。';
      case 'ESFP': return '适合需要表现力和人际互动的工作，建议在销售、娱乐或活动策划领域发展。';
      default: return '根据你的性格特点，选择最适合你的职业发展路径。';
    }
  }
}
