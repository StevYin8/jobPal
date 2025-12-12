import { router } from '@kit.ArkUI';
import { MBTIQuestion, MBTIAnswer, MBTIQuestions, calculateMBTIResult, MBTIResult } from '../../models/MBTIModel';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct MBTITestPageEntry {
  @State currentIndex: number = 0;
  @State answers: MBTIAnswer[] = [];
  @State selectedOption: string = '';
  @State showExitDialog: boolean = false;

  get currentQuestion(): MBTIQuestion {
    return MBTIQuestions[this.currentIndex];
  }

  get progress(): number {
    return (this.currentIndex + 1) / MBTIQuestions.length;
  }

  get isLastQuestion(): boolean {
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
              .fontColor('#999999')
          }
          .margin({ bottom: 8 })

          Row() {
            Row()
              .width(`${this.progress * 100}%`)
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
              .fontColor('#333333')
              .lineHeight(32)
              .width('100%')
              .margin({ top: 40, bottom: 40 })

            // 选项
            Column({ space: 16 }) {
              this.OptionButton('A', this.currentQuestion.optionA)
              this.OptionButton('B', this.currentQuestion.optionB)
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
        }
        .layoutWeight(1)

        // 底部导航
        Row({ space: 16 }) {
          // 上一题按钮
          Button('上一题')
            .width(100)
            .height(50)
            .fontSize(16)
            .fontColor(this.currentIndex > 0 ? '#007AFF' : '#CCCCCC')
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: this.currentIndex > 0 ? '#007AFF' : '#E5E5E5' })
            .borderRadius(25)
            .enabled(this.currentIndex > 0)
            .onClick(() => {
              this.goToPrevious();
            })

          // 下一题/完成按钮
          Button(this.isLastQuestion ? '完成测评' : '下一题')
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
      .backgroundColor('#F7F7F7')
    }
    .title('性格测评')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showExitDialog, this.ExitDialogSheet(), {
      height: 220,
      showClose: true
    })
  }

  @Builder
  OptionButton(option: string, text: string) {
    Row() {
      // 选项标识
      Column() {
        Text(option)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.selectedOption === option ? '#FFFFFF' : '#007AFF')
      }
      .width(36)
      .height(36)
      .backgroundColor(this.selectedOption === option ? '#007AFF' : '#007AFF20')
      .borderRadius(18)
      .justifyContent(FlexAlign.Center)

      // 选项文本
      Text(text)
        .fontSize(16)
        .fontColor(this.selectedOption === option ? '#007AFF' : '#333333')
        .fontWeight(this.selectedOption === option ? FontWeight.Medium : FontWeight.Normal)
        .margin({ left: 16 })
        .layoutWeight(1)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.selectedOption === option ? '#007AFF10' : '#FFFFFF')
    .border({ width: 2, color: this.selectedOption === option ? '#007AFF' : '#E5E5E5' })
    .borderRadius(16)
    .onClick(() => {
      this.selectedOption = option;
    })
  }

  @Builder
  ExitDialogSheet() {
    Column() {
      Text('确定要退出吗？')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 20 })

      Text('退出后当前进度将不会保存')
        .fontSize(14)
        .fontColor('#666666')
        .margin({ top: 8 })

      Row({ space: 16 }) {
        Button('继续答题')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#007AFF')
          .fontColor(Color.White)
          .onClick(() => {
            this.showExitDialog = false;
          })

        Button('退出')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#F5F5F5')
          .fontColor('#666666')
          .onClick(() => {
            this.showExitDialog = false;
            router.back();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 30 })
    }
    .width('100%')
  }

  goToPrevious(): void {
    if (this.currentIndex > 0) {
      this.currentIndex--;
      // 恢复之前的选择
      const prevAnswer = this.answers.find(a => a.questionId === this.currentQuestion.id);
      this.selectedOption = prevAnswer?.selectedOption || '';
    }
  }

  goToNext(): void {
    if (!this.selectedOption) return;

    // 保存当前答案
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

    if (this.isLastQuestion) {
      // 完成测评，计算结果
      this.completeTest();
    } else {
      // 下一题
      this.currentIndex++;
      // 检查是否有之前的答案
      const nextAnswer = this.answers.find(a => a.questionId === MBTIQuestions[this.currentIndex].id);
      this.selectedOption = nextAnswer?.selectedOption || '';
    }
  }

  completeTest(): void {
    const result = calculateMBTIResult(this.answers);
    // 保存结果
    dataManager.saveMBTIResult(result);
    // 跳转到结果页
    router.replaceUrl({
      url: 'pages/mbti/MBTIResultPage',
      params: { result: result }
    });
  }
}
