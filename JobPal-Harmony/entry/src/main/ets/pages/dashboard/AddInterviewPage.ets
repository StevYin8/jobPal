import { router } from '@kit.ArkUI';
import { Interview, InterviewType, InterviewTypeUtil, InterviewStatus } from '../../models/Job';
import { dataManager } from '../../services/DataManager';
import { promptAction } from '@kit.ArkUI';

interface RouterParams {
  jobId: string;
  companyName: string;
  position: string;
  interviewId?: string;
  isEdit?: boolean;
  parsedData?: ParsedInterviewData;
}

interface ParsedInterviewData {
  date?: string;
  startTime?: string;
  endTime?: string;
  interviewType?: string;
  interviewForm?: string;
  location?: string;
  onlineUrl?: string;
  notes?: string;
}

enum InterviewForm {
  ONLINE = 'online',
  OFFLINE = 'offline'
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
  @State isEditMode: boolean = false;
  @State editInterviewId: string = '';
  @State interviewForm: InterviewForm = InterviewForm.ONLINE;
  @State onlineUrl: string = '';
  @State offlineAddress: string = '';
  @State showCustomTypeDialog: boolean = false;
  @State newCustomType: string = '';
  @State customTypes: string[] = [];

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      this.jobId = params.jobId || '';
      this.companyName = params.companyName || '';
      this.jobPosition = params.position || '';

      // 编辑模式
      if (params.isEdit && params.interviewId) {
        this.isEditMode = true;
        this.editInterviewId = params.interviewId;
        this.loadInterviewData(params.interviewId);
      }

      // 处理AI解析返回的数据
      if (params.parsedData) {
        this.fillParsedData(params.parsedData);
      }
    }
  }

  onPageShow(): void {
    const params = router.getParams() as RouterParams;
    if (params?.parsedData) {
      this.fillParsedData(params.parsedData);
    }
  }

  fillParsedData(data: ParsedInterviewData): void {
    // 解析日期
    if (data.date) {
      const parsed = new Date(data.date);
      if (!isNaN(parsed.getTime())) {
        this.interviewDate = parsed;
      }
    }
    // 解析时间
    if (data.startTime) this.startTime = data.startTime;
    if (data.endTime) this.endTime = data.endTime;
    // 解析面试类型
    if (data.interviewType) {
      const typeMap: Record<string, InterviewType> = {
        '电话': InterviewType.PHONE,
        '视频': InterviewType.VIDEO,
        '现场': InterviewType.ONSITE,
        '技术': InterviewType.TECHNICAL,
        'HR': InterviewType.HR,
        '群面': InterviewType.GROUP
      };
      const matchedType = typeMap[data.interviewType];
      if (matchedType) {
        this.selectedType = matchedType;
      }
    }
    // 解析面试形式
    if (data.interviewForm === 'online' || data.onlineUrl) {
      this.interviewForm = InterviewForm.ONLINE;
      if (data.onlineUrl) this.onlineUrl = data.onlineUrl;
    } else if (data.interviewForm === 'offline' || data.location) {
      this.interviewForm = InterviewForm.OFFLINE;
      if (data.location) this.offlineAddress = data.location;
    }
    // 解析备注
    if (data.notes) this.notes = data.notes;
  }

  loadInterviewData(interviewId: string): void {
    const interview = dataManager.getInterviewById(interviewId);
    if (interview) {
      this.interviewDate = interview.date;
      this.startTime = interview.startTime;
      this.endTime = interview.endTime;
      this.selectedType = interview.type;
      this.customTypeName = interview.customTypeName || '';
      this.notes = interview.notes || '';

      // 判断线上/线下
      const loc = interview.location?.toLowerCase() || '';
      if (loc.includes('http') || loc.includes('zoom') || loc.includes('线上')) {
        this.interviewForm = InterviewForm.ONLINE;
        this.onlineUrl = interview.location || '';
      } else {
        this.interviewForm = InterviewForm.OFFLINE;
        this.offlineAddress = interview.location || '';
      }
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // AI 智能解析入口（仅新增模式显示）
          if (!this.isEditMode) {
            Row() {
              Column() {
                Text('✨')
                  .fontSize(24)
              }
              .width(50)
              .height(50)
              .backgroundColor('#007AFF20')
              .borderRadius(25)
              .justifyContent(FlexAlign.Center)

              Column() {
                Text('AI 智能解析')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Text('粘贴面试通知，自动填充信息')
                  .fontSize(13)
                  .fontColor('#666666')
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 16 })
              .layoutWeight(1)

              Text('>')
                .fontSize(18)
                .fontColor('#CCCCCC')
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .onClick(() => {
              router.pushUrl({
                url: 'pages/ai/AIParseForAddInterviewPage',
                params: {
                  jobId: this.jobId,
                  companyName: this.companyName,
                  position: this.jobPosition
                }
              });
            })
          }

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

          // 面试形式
          this.SectionHeader('面试形式')
          Column() {
            Row({ space: 16 }) {
              this.FormTypeButton('线上', InterviewForm.ONLINE)
              this.FormTypeButton('线下', InterviewForm.OFFLINE)
            }
            .width('100%')
            .margin({ bottom: 12 })

            if (this.interviewForm === InterviewForm.ONLINE) {
              Row({ space: 12 }) {
                Text('🔗')
                  .fontSize(16)
                TextInput({ placeholder: '输入视频会议链接', text: this.onlineUrl })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(15)
                  .backgroundColor('#F5F5F5')
                  .borderRadius(8)
                  .padding({ left: 12, right: 12 })
                  .onChange((value: string) => {
                    this.onlineUrl = value;
                  })
              }
            } else {
              Row({ space: 12 }) {
                Text('📍')
                  .fontSize(16)
                TextInput({ placeholder: '输入面试地址', text: this.offlineAddress })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(15)
                  .backgroundColor('#F5F5F5')
                  .borderRadius(8)
                  .padding({ left: 12, right: 12 })
                  .onChange((value: string) => {
                    this.offlineAddress = value;
                  })
              }
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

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
          Button(this.isSaving ? '保存中...' : (this.isEditMode ? '更新面试' : '保存面试'))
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
    .title(this.isEditMode ? '编辑面试' : '添加面试')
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

  @Builder
  FormTypeButton(title: string, form: InterviewForm) {
    Text(title)
      .fontSize(14)
      .fontColor(this.interviewForm === form ? '#FFFFFF' : '#666666')
      .padding({ left: 24, right: 24, top: 10, bottom: 10 })
      .backgroundColor(this.interviewForm === form ? '#007AFF' : '#F0F0F0')
      .borderRadius(20)
      .onClick(() => {
        this.interviewForm = form;
      })
  }

  getLocation(): string {
    if (this.interviewForm === InterviewForm.ONLINE) {
      return this.onlineUrl;
    } else {
      return this.offlineAddress;
    }
  }

  async saveInterview(): Promise<void> {
    // 验证时间
    if (!this.validateTime()) {
      promptAction.showToast({
        message: '开始时间不能晚于结束时间',
        duration: 2000
      });
      return;
    }

    this.isSaving = true;

    try {
      const location = this.getLocation();

      if (this.isEditMode) {
        // 编辑模式
        const existingInterview = dataManager.getInterviewById(this.editInterviewId);
        if (existingInterview) {
          existingInterview.date = this.interviewDate;
          existingInterview.startTime = this.startTime;
          existingInterview.endTime = this.endTime;
          existingInterview.location = location;
          existingInterview.type = this.selectedType;
          existingInterview.customTypeName = this.customTypeName;
          existingInterview.notes = this.notes;
          await dataManager.updateInterview(this.jobId, existingInterview);
        }
      } else {
        // 新增模式
        const interview = new Interview(
          this.jobId,
          this.companyName,
          this.jobPosition,
          this.interviewDate,
          this.startTime,
          this.endTime,
          location,
          this.selectedType,
          this.customTypeName,
          this.notes
        );

        await dataManager.addInterview(this.jobId, interview);
      }

      promptAction.showToast({
        message: this.isEditMode ? '面试更新成功' : '面试添加成功',
        duration: 2000
      });

      router.back();
    } catch (error) {
      console.error('Save interview error:', JSON.stringify(error));
      promptAction.showToast({
        message: '保存失败，请重试',
        duration: 2000
      });
    } finally {
      this.isSaving = false;
    }
  }

  // 验证时间
  validateTime(): boolean {
    const start = this.parseTime(this.startTime);
    const end = this.parseTime(this.endTime);
    return start.getTime() < end.getTime();
  }
}
