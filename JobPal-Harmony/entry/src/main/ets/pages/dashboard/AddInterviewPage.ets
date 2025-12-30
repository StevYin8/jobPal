import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Interview, InterviewType, InterviewTypeUtil, InterviewStatus, Job } from '../../models/Job';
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
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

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
  @State isSaving: boolean = false;
  @State isEditMode: boolean = false;
  @State editInterviewId: string = '';
  @State interviewForm: InterviewForm = InterviewForm.ONLINE;
  @State onlineUrl: string = '';
  @State offlineAddress: string = '';
  @State showCustomTypeDialog: boolean = false;
  @State newCustomType: string = '';
  @State customTypes: string[] = [];
  @State jobs: Job[] = [];
  @State showSheet: boolean = false;
  @State activeSheet: string = ''; // 'date', 'startTime', 'endTime', 'job'
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.jobs = dataManager.getJobs().filter(j => !j.isArchived);

    const params = router.getParams() as RouterParams;
    if (params) {
      this.jobId = params.jobId || '';
      this.companyName = params.companyName || '';
      this.jobPosition = params.position || '';

      if (params.isEdit && params.interviewId) {
        this.isEditMode = true;
        this.editInterviewId = params.interviewId;
        this.loadInterviewData(params.interviewId);
      }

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
    if (data.date) {
      const parsed = new Date(data.date);
      if (!isNaN(parsed.getTime())) {
        this.interviewDate = parsed;
      }
    }
    if (data.startTime) this.startTime = data.startTime;
    if (data.endTime) this.endTime = data.endTime;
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
    if (data.interviewForm === 'online' || data.onlineUrl) {
      this.interviewForm = InterviewForm.ONLINE;
      if (data.onlineUrl) this.onlineUrl = data.onlineUrl;
    } else if (data.interviewForm === 'offline' || data.location) {
      this.interviewForm = InterviewForm.OFFLINE;
      if (data.location) this.offlineAddress = data.location;
    }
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
          if (!this.isEditMode) {
            // TODO: 下个版本恢复 AI 智能解析入口
            // Row() {
            //   Column() {
            //     Text('✨').fontSize(24)
            //   }
            //   .width(50).height(50).backgroundColor('#007AFF20').borderRadius(25).justifyContent(FlexAlign.Center)

            //   Column() {
            //     Text('AI 智能解析').fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY)
            //     Text('粘贴面试通知，自动填充信息').fontSize(13).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 4 })
            //   }
            //   .alignItems(HorizontalAlign.Start).margin({ left: 16 }).layoutWeight(1)

            //   Text('>').fontSize(18).fontColor(AppColors.TEXT_TERTIARY)
            // }
            // .width('100%').padding(16).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 16 })
            // .onClick(() => {
            //   router.pushUrl({
            //     url: 'pages/ai/AIParseForAddInterviewPage',
            //     params: { jobId: this.jobId, companyName: this.companyName, position: this.jobPosition }
            //   });
            // })
          }

          this.SectionHeaderRequired('关联职位')
          Row() {
            if (this.jobId && this.companyName) {
              Column() {
                Text(this.companyName).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY)
                Text(this.jobPosition).fontSize(13).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start).layoutWeight(1)
              Text('更换').fontSize(14).fontColor('#007AFF')
            } else {
              Text('请选择关联的职位').fontSize(15).fontColor(AppColors.TEXT_TERTIARY).layoutWeight(1)
              Text('>').fontSize(14).fontColor(AppColors.TEXT_TERTIARY)
            }
          }
          .width('100%').padding(16).backgroundColor(this.jobId ? '#F0F8FF' : '#FFFFFF').borderRadius(12).margin({ bottom: 16 })
          .onClick(() => { this.activeSheet = 'job'; this.showSheet = true; })

          this.SectionHeader('面试类型')
          Column() {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(InterviewTypeUtil.getAllTypes(), (type: InterviewType) => {
                Text(InterviewTypeUtil.getDisplayName(type))
                  .fontSize(14).fontColor(this.selectedType === type ? '#FFFFFF' : '#666666')
                  .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                  .backgroundColor(this.selectedType === type ? '#007AFF' : '#F0F0F0')
                  .borderRadius(20).margin({ right: 8, bottom: 8 })
                  .onClick(() => { this.selectedType = type; })
              })
            }.width('100%')
          }
          .width('100%').padding(16).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 12 }).alignItems(HorizontalAlign.Start)

          this.SectionHeader('面试时间')
          Column() {
            Row() {
              Text('日期').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).width(60)
              Text(this.formatDate(this.interviewDate)).fontSize(15).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
              Text('>').fontSize(14).fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .height(50)
            .hitTestBehavior(HitTestMode.Block)
            .onClick(() => { this.activeSheet = 'date'; this.showSheet = true; })

            Divider().color(AppColors.SEPARATOR)

            Row() {
              Text('开始').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).width(60)
              Text(this.startTime).fontSize(15).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
              Text('>').fontSize(14).fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .height(50)
            .hitTestBehavior(HitTestMode.Block)
            .onClick(() => { this.activeSheet = 'startTime'; this.showSheet = true; })

            Divider().color(AppColors.SEPARATOR)

            Row() {
              Text('结束').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).width(60)
              Text(this.endTime).fontSize(15).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
              Text('>').fontSize(14).fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .height(50)
            .hitTestBehavior(HitTestMode.Block)
            .onClick(() => { this.activeSheet = 'endTime'; this.showSheet = true; })
          }
          .width('100%').padding({ left: 16, right: 16 }).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 12 })

          this.SectionHeader('面试形式')
          Column() {
            Row({ space: 16 }) {
              this.FormTypeButton('线上', InterviewForm.ONLINE)
              this.FormTypeButton('线下', InterviewForm.OFFLINE)
            }.width('100%').margin({ bottom: 12 })

            if (this.interviewForm === InterviewForm.ONLINE) {
              Row({ space: 12 }) {
                Text('🔗').fontSize(16)
                TextInput({ placeholder: '输入视频会议链接', text: this.onlineUrl })
                  .layoutWeight(1).height(44).fontSize(15).backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(8).padding({ left: 12, right: 12 })
                  .onChange((value: string) => { this.onlineUrl = value; })
              }
            } else {
              Row({ space: 12 }) {
                Text('📍').fontSize(16)
                TextInput({ placeholder: '输入面试地址', text: this.offlineAddress })
                  .layoutWeight(1).height(44).fontSize(15).backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(8).padding({ left: 12, right: 12 })
                  .onChange((value: string) => { this.offlineAddress = value; })
              }
            }
          }
          .width('100%').padding(16).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 12 }).alignItems(HorizontalAlign.Start)

          this.SectionHeader('备注（选填）')
          Column() {
            TextArea({ placeholder: '添加面试相关备注...', text: this.notes })
              .width('100%').height(100).fontSize(14).backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(8)
              .onChange((value: string) => { this.notes = value; })
          }
          .width('100%').padding(16).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 24 })

          Button(this.isSaving ? '保存中...' : (this.isEditMode ? '更新面试' : '保存面试'))
            .width('100%').height(50).fontSize(16).fontColor('#FFFFFF').backgroundColor('#007AFF').borderRadius(25)
            .enabled(!this.isSaving).margin({ bottom: 40 })
            .onClick(() => { this.saveInterview(); })
        }
        .width('100%').padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%').height('100%').backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title(this.isEditMode ? '编辑面试' : '添加面试')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showSheet, this.UnifiedSheet(), {
      height: this.activeSheet === 'job' ? SheetSize.MEDIUM : 380,
      showClose: true,
      backgroundColor: Color.White,
      onDisappear: () => {
        this.activeSheet = '';
      }
    })
  }

  @Builder
  UnifiedSheet() {
    if (this.activeSheet === 'date') {
      this.DatePickerSheet()
    } else if (this.activeSheet === 'startTime') {
      this.StartTimePickerSheet()
    } else if (this.activeSheet === 'endTime') {
      this.EndTimePickerSheet()
    } else if (this.activeSheet === 'job') {
      this.JobPickerSheet()
    }
  }

  @Builder
  SectionHeader(title: string) {
    Text(title).fontSize(13).fontColor(AppColors.TEXT_TERTIARY).fontWeight(FontWeight.Medium).margin({ top: 8, bottom: 8, left: 4 })
  }

  @Builder
  SectionHeaderRequired(title: string) {
    Row() {
      Text(title).fontSize(13).fontColor(AppColors.TEXT_TERTIARY).fontWeight(FontWeight.Medium)
      Text(' *').fontSize(13).fontColor('#FF3B30').fontWeight(FontWeight.Medium)
    }.margin({ top: 8, bottom: 8, left: 4 })
  }

  @Builder
  DatePickerSheet() {
    Column({ space: 20 }) {
      Text('选择日期')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 24 })

      DatePicker({
        start: new Date(2020, 0, 1),
        end: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
        selected: this.interviewDate
      })
        .onChange((value: DatePickerResult) => {
          this.interviewDate = new Date(value.year ?? 2025, value.month ?? 0, value.day ?? 1);
        })

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#007AFF')
        .borderRadius(12)
        .margin({ bottom: 34 })
        .onClick(() => {
          this.showSheet = false;
        })
    }
    .width('100%')
    .backgroundColor(Color.White)
  }

  @Builder
  StartTimePickerSheet() {
    Column({ space: 20 }) {
      Text('选择开始时间')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 24 })

      TimePicker({ selected: this.parseTime(this.startTime) })
        .useMilitaryTime(true)
        .onChange((value: TimePickerResult) => {
          const timeStr = `${value.hour.toString().padStart(2, '0')}:${value.minute.toString().padStart(2, '0')}`;
          this.startTime = timeStr;
        })

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#007AFF')
        .borderRadius(12)
        .margin({ bottom: 34 })
        .onClick(() => {
          this.showSheet = false;
        })
    }
    .width('100%')
    .backgroundColor(Color.White)
  }

  @Builder
  EndTimePickerSheet() {
    Column({ space: 20 }) {
      Text('选择结束时间')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 24 })

      TimePicker({ selected: this.parseTime(this.endTime) })
        .useMilitaryTime(true)
        .onChange((value: TimePickerResult) => {
          const timeStr = `${value.hour.toString().padStart(2, '0')}:${value.minute.toString().padStart(2, '0')}`;
          this.endTime = timeStr;
        })

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#007AFF')
        .borderRadius(12)
        .margin({ bottom: 34 })
        .onClick(() => {
          const startParts = this.startTime.split(':');
          const endParts = this.endTime.split(':');
          const startMinutes = parseInt(startParts[0]) * 60 + parseInt(startParts[1]);
          const endMinutes = parseInt(endParts[0]) * 60 + parseInt(endParts[1]);
          if (endMinutes < startMinutes) {
            this.endTime = this.startTime;
            promptAction.showToast({ message: '结束时间不能早于开始时间，已自动调整', duration: 2000 });
          }
          this.showSheet = false;
        })
    }
    .width('100%')
    .backgroundColor(Color.White)
  }

  @Builder
  JobPickerSheet() {
    Column() {
      if (this.jobs.length === 0) {
        Column() {
          Text('📋').fontSize(48).margin({ bottom: 16 })
          Text('暂无职位').fontSize(18).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 8 })
          Text('请先在首页添加职位，再来添加面试').fontSize(14).fontColor(AppColors.TEXT_TERTIARY).textAlign(TextAlign.Center)
          Button('去添加职位').width(160).height(44).fontSize(16).fontColor('#FFFFFF').backgroundColor('#007AFF').borderRadius(22).margin({ top: 24 })
            .onClick(() => { this.showSheet = false; router.pushUrl({ url: 'pages/dashboard/AddJobPage' }); })
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(40)
      } else {
        List({ space: 8 }) {
          ForEach(this.jobs, (job: Job) => {
            ListItem() {
              Row() {
                Column() {
                  Text(job.companyName.charAt(0).toUpperCase()).fontSize(18).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
                }.width(44).height(44).backgroundColor('#007AFF').borderRadius(22).justifyContent(FlexAlign.Center).margin({ right: 12 })
                Column() {
                  Text(job.companyName).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY)
                  Text(job.position).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 2 })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                if (this.jobId === job.id) {
                  Text('✓').fontSize(18).fontColor('#007AFF').fontWeight(FontWeight.Bold)
                } else {
                  Text('>').fontSize(16).fontColor(AppColors.TEXT_TERTIARY)
                }
              }
              .width('100%').padding(12).backgroundColor(this.jobId === job.id ? '#F0F8FF' : '#FFFFFF').borderRadius(12)
              .onClick(() => { this.jobId = job.id; this.companyName = job.companyName; this.jobPosition = job.position; this.showSheet = false; })
            }
          }, (job: Job) => job.id)
        }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 20 })
      }
    }.width('100%').height('100%')
  }

  @Builder
  FormTypeButton(title: string, form: InterviewForm) {
    Text(title).fontSize(14).fontColor(this.interviewForm === form ? '#FFFFFF' : '#666666')
      .padding({ left: 24, right: 24, top: 10, bottom: 10 })
      .backgroundColor(this.interviewForm === form ? '#007AFF' : '#F0F0F0').borderRadius(20)
      .onClick(() => { this.interviewForm = form; })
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

  getLocation(): string {
    return this.interviewForm === InterviewForm.ONLINE ? this.onlineUrl : this.offlineAddress;
  }

  async saveInterview(): Promise<void> {
    if (!this.jobId) {
      promptAction.showToast({ message: '请先选择关联的职位', duration: 2000 });
      return;
    }

    if (!this.validateTime()) {
      promptAction.showToast({ message: '开始时间不能晚于结束时间', duration: 2000 });
      return;
    }

    this.isSaving = true;

    try {
      const location = this.getLocation();

      if (this.isEditMode) {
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
        const interview = new Interview(
          this.jobId, this.companyName, this.jobPosition, this.interviewDate,
          this.startTime, this.endTime, location, this.selectedType, this.customTypeName, this.notes
        );
        await dataManager.addInterview(this.jobId, interview);
      }

      promptAction.showToast({ message: this.isEditMode ? '面试更新成功' : '面试添加成功', duration: 2000 });
      router.back();
    } catch (error) {
      console.error('Save interview error:', JSON.stringify(error));
      promptAction.showToast({ message: '保存失败，请重试', duration: 2000 });
    } finally {
      this.isSaving = false;
    }
  }

  validateTime(): boolean {
    const start = this.parseTime(this.startTime);
    const end = this.parseTime(this.endTime);
    return start.getTime() <= end.getTime();
  }
}
