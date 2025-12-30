import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { MBTIQuestion, MBTIAnswer, MBTIQuestions, calculateMBTIResult, MBTIResult } from '../../models/MBTIModel';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct MBTITestPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State currentIndex: number = 0;
  @State answers: MBTIAnswer[] = [];
  @State selectedOption: string = '';
  @State showExitDialog: boolean = false;
  @State currentQuestion: MBTIQuestion = MBTIQuestions[0];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.updateCurrentQuestion();
  }

  private updateCurrentQuestion(): void {
    this.currentQuestion = MBTIQuestions[this.currentIndex];
  }

  private getProgress(): number {
    return (this.currentIndex + 1) / MBTIQuestions.length;
  }

  private isLastQuestion(): boolean {
    return this.currentIndex === MBTIQuestions.length - 1;
  }

  build() {
    Navigation() {
      Column() {
        // 进度条
        Column() {
          Row() {
            Text(`${this.currentIndex + 1}`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#007AFF')
            Text(` / ${MBTIQuestions.length}`)
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
          }
          .margin({ bottom: 8 })

          Row() {
            Row()
              .width(`${this.getProgress() * 100}%`)
              .height(6)
              .backgroundColor('#007AFF')
              .borderRadius(3)
          }
          .width('100%')
          .height(6)
          .backgroundColor('#E5E5E5')
          .borderRadius(3)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20 })

        // 问题区域
        Scroll() {
          Column() {
            // 问题文本
            Text(this.currentQuestion.question)
              .fontSize(22)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(32)
              .width('100%')
              .margin({ top: 40, bottom: 40 })

            // 选项A
            Row() {
              Text(this.currentQuestion.optionA)
                .fontSize(16)
                .fontColor(this.selectedOption === 'A' ? '#FFFFFF' : '#333333')
                .textAlign(TextAlign.Start)
                .layoutWeight(1)
                .lineHeight(22)
                .maxLines(5)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              if (this.selectedOption === 'A') {
                Row() {
                  Text('✓')
                    .fontSize(16)
                    .fontColor('#FFFFFF')
                    .fontWeight(FontWeight.Bold)
                }
                .width(22)
                .height(22)
                .backgroundColor('#FFFFFF33')
                .borderRadius(11)
                .justifyContent(FlexAlign.Center)
              }
            }
            .width('100%')
            .padding(18)
            .backgroundColor(this.selectedOption === 'A' ? '#007AFF' : '#F5F5F5')
            .borderRadius(12)
            .border({ width: this.selectedOption === 'A' ? 0 : 1, color: '#E5E5E5' })
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.selectedOption = 'A';
              // 最后一题不自动跳转，让用户手动点击完成按钮
              if (!this.isLastQuestion()) {
                setTimeout(() => {
                  this.goToNext();
                }, 300);
              }
            })

            // 间距
            Column().height(16)

            // 选项B
            Row() {
              Text(this.currentQuestion.optionB)
                .fontSize(16)
                .fontColor(this.selectedOption === 'B' ? '#FFFFFF' : '#333333')
                .textAlign(TextAlign.Start)
                .layoutWeight(1)
                .lineHeight(22)
                .maxLines(5)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              if (this.selectedOption === 'B') {
                Row() {
                  Text('✓')
                    .fontSize(16)
                    .fontColor('#FFFFFF')
                    .fontWeight(FontWeight.Bold)
                }
                .width(22)
                .height(22)
                .backgroundColor('#FFFFFF33')
                .borderRadius(11)
                .justifyContent(FlexAlign.Center)
              }
            }
            .width('100%')
            .padding(18)
            .backgroundColor(this.selectedOption === 'B' ? '#007AFF' : '#F5F5F5')
            .borderRadius(12)
            .border({ width: this.selectedOption === 'B' ? 0 : 1, color: '#E5E5E5' })
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.selectedOption = 'B';
              // 最后一题不自动跳转，让用户手动点击完成按钮
              if (!this.isLastQuestion()) {
                setTimeout(() => {
                  this.goToNext();
                }, 300);
              }
            })
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
        }
        .layoutWeight(1)

        // 底部导航
        Row({ space: 16 }) {
          Button('上一题')
            .width(100)
            .height(50)
            .fontSize(16)
            .fontColor(this.currentIndex > 0 ? '#007AFF' : '#CCCCCC')
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .border({ width: 1, color: this.currentIndex > 0 ? '#007AFF' : '#E5E5E5' })
            .borderRadius(25)
            .enabled(this.currentIndex > 0)
            .onClick(() => {
              this.goToPrevious();
            })

          Button(this.isLastQuestion() ? '完成测评' : '下一题')
            .layoutWeight(1)
            .height(50)
            .fontSize(16)
            .fontColor(Color.White)
            .backgroundColor(this.selectedOption ? '#007AFF' : '#CCCCCC')
            .borderRadius(25)
            .enabled(this.selectedOption.length > 0)
            .onClick(() => {
              this.goToNext();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 40, top: 20 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('性格测评')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  goToPrevious(): void {
    if (this.currentIndex > 0) {
      this.currentIndex--;
      this.updateCurrentQuestion();
      const prevAnswer = this.answers.find(a => a.questionId === this.currentQuestion.id);
      this.selectedOption = prevAnswer?.selectedOption || '';
    }
  }

  goToNext(): void {
    if (!this.selectedOption) return;

    const existingIndex = this.answers.findIndex(a => a.questionId === this.currentQuestion.id);
    const answer: MBTIAnswer = {
      questionId: this.currentQuestion.id,
      selectedOption: this.selectedOption
    };

    if (existingIndex >= 0) {
      this.answers[existingIndex] = answer;
    } else {
      this.answers.push(answer);
    }

    if (this.isLastQuestion()) {
      this.completeTest();
    } else {
      this.currentIndex++;
      this.updateCurrentQuestion();
      const nextAnswer = this.answers.find(a => a.questionId === this.currentQuestion.id);
      this.selectedOption = nextAnswer?.selectedOption || '';
    }
  }

  completeTest(): void {
    const result = calculateMBTIResult(this.answers);
    dataManager.saveMBTIResult(result);
    router.replaceUrl({
      url: 'pages/mbti/MBTIResultPage',
      params: { result: result }
    });
  }
}
