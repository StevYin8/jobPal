import { router } from '@kit.ArkUI';
import { Interview, InterviewType, InterviewTypeUtil, InterviewStatus } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  jobId: string;
  companyName: string;
  position: string;
}

@Entry
@Component
struct AddInterviewPageEntry {
  @State jobId: string = '';
  @State companyName: string = '';
  @State jobPosition: string = '';
  @State interviewDate: Date = new Date();
  @State startTime: string = '10:00';
  @State endTime: string = '11:00';
  @State location: string = '';
  @State selectedType: InterviewType = InterviewType.PHONE;
  @State customTypeName: string = '';
  @State notes: string = '';
  @State showDatePicker: boolean = false;
  @State showTimePicker: boolean = false;
  @State isStartTime: boolean = true;
  @State isSaving: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      this.jobId = params.jobId || '';
      this.companyName = params.companyName || '';
      this.jobPosition = params.position || '';
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 职位信息提示
          Row() {
            Column() {
              Text(this.companyName)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
              Text(this.jobPosition)
                .fontSize(13)
                .fontColor('#666666')
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#F0F8FF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 面试类型
          this.SectionHeader('面试类型')
          Column() {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(InterviewTypeUtil.getAllTypes(), (type: InterviewType) => {
                Text(InterviewTypeUtil.getDisplayName(type))
                  .fontSize(14)
                  .fontColor(this.selectedType === type ? '#FFFFFF' : '#666666')
                  .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                  .backgroundColor(this.selectedType === type ? '#007AFF' : '#F0F0F0')
                  .borderRadius(20)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.selectedType = type;
                  })
              })
            }
            .width('100%')

          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

          // 面试时间
          this.SectionHeader('面试时间')
          Column() {
            // 日期选择
            Row() {
              Text('日期')
                .fontSize(14)
                .fontColor('#666666')
                .width(60)

              Text(this.formatDate(this.interviewDate))
                .fontSize(15)
                .fontColor('#000000')
                .layoutWeight(1)

              Text('>')
                .fontSize(14)
                .fontColor('#CCCCCC')
            }
            .width('100%')
            .height(50)
            .onClick(() => {
              this.showDatePicker = true;
            })

            Divider().color('#F0F0F0')

            // 开始时间
            Row() {
              Text('开始')
                .fontSize(14)
                .fontColor('#666666')
                .width(60)

              Text(this.startTime)
                .fontSize(15)
                .fontColor('#000000')
                .layoutWeight(1)

              Text('>')
                .fontSize(14)
                .fontColor('#CCCCCC')
            }
            .width('100%')
            .height(50)
            .onClick(() => {
              this.isStartTime = true;
              this.showTimePicker = true;
            })

            Divider().color('#F0F0F0')

            // 结束时间
            Row() {
              Text('结束')
                .fontSize(14)
                .fontColor('#666666')
                .width(60)

              Text(this.endTime)
                .fontSize(15)
                .fontColor('#000000')
                .layoutWeight(1)

              Text('>')
                .fontSize(14)
                .fontColor('#CCCCCC')
            }
            .width('100%')
            .height(50)
            .onClick(() => {
              this.isStartTime = false;
              this.showTimePicker = true;
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })

          // 面试地点
          this.SectionHeader('面试地点')
          Column() {
            TextInput({ placeholder: '输入地点或视频会议链接', text: this.location })
              .width('100%')
              .height(44)
              .fontSize(15)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.location = value;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })

          // 备注
          this.SectionHeader('备注（选填）')
          Column() {
            TextArea({ placeholder: '添加面试相关备注...', text: this.notes })
              .width('100%')
              .height(100)
              .fontSize(14)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .onChange((value: string) => {
                this.notes = value;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 保存按钮
          Button(this.isSaving ? '保存中...' : '保存面试')
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .backgroundColor('#007AFF')
            .borderRadius(25)
            .enabled(!this.isSaving)
            .margin({ bottom: 40 })
            .onClick(() => {
              this.saveInterview();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('添加面试')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showDatePicker, this.DatePickerSheet(), {
      height: 300,
      showClose: true
    })
    .bindSheet($$this.showTimePicker, this.TimePickerSheet(), {
      height: 300,
      showClose: true
    })
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor('#999999')
      .fontWeight(FontWeight.Medium)
      .margin({ top: 8, bottom: 8, left: 4 })
  }

  @Builder
  DatePickerSheet() {
    Column() {
      Text('选择日期')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      DatePicker({
        start: new Date(),
        end: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
        selected: this.interviewDate
      })
        .onChange((value: DatePickerResult) => {
          this.interviewDate = new Date(value.year ?? 2025, value.month ?? 0, value.day ?? 1);
        })

      Button('确定')
        .width('90%')
        .height(44)
        .margin({ top: 20 })
        .onClick(() => {
          this.showDatePicker = false;
        })
    }
    .width('100%')
  }

  @Builder
  TimePickerSheet() {
    Column() {
      Text(this.isStartTime ? '选择开始时间' : '选择结束时间')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      TimePicker({
        selected: this.parseTime(this.isStartTime ? this.startTime : this.endTime)
      })
        .useMilitaryTime(true)
        .onChange((value: TimePickerResult) => {
          const timeStr = `${value.hour.toString().padStart(2, '0')}:${value.minute.toString().padStart(2, '0')}`;
          if (this.isStartTime) {
            this.startTime = timeStr;
          } else {
            this.endTime = timeStr;
          }
        })

      Button('确定')
        .width('90%')
        .height(44)
        .margin({ top: 20 })
        .onClick(() => {
          this.showTimePicker = false;
        })
    }
    .width('100%')
  }

  parseTime(timeStr: string): Date {
    const parts = timeStr.split(':');
    const date = new Date();
    date.setHours(parseInt(parts[0]), parseInt(parts[1]), 0, 0);
    return date;
  }

  formatDate(date: Date): string {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    const weekDays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const weekDay = weekDays[date.getDay()];
    return `${year}-${month}-${day} ${weekDay}`;
  }

  async saveInterview(): Promise<void> {
    this.isSaving = true;

    try {
      const interview = new Interview(
        this.jobId,
        this.companyName,
        this.jobPosition,
        this.interviewDate,
        this.startTime,
        this.endTime,
        this.location,
        this.selectedType,
        InterviewStatus.SCHEDULED,
        undefined,
        this.notes
      );

      await dataManager.addInterview(this.jobId, interview);
      router.back();
    } catch (error) {
      console.error('Save interview error:', JSON.stringify(error));
    } finally {
      this.isSaving = false;
    }
  }
}
