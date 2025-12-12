import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, DescriptionType } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  jobId?: string;
  isEdit?: boolean;
  parsedData?: ParsedDataParams;
}

interface ParsedDataParams {
  companyName?: string;
  position?: string;
  salary?: string;
  location?: string;
  description?: string;
  jobUrl?: string;
}

@Entry
@Component
struct AddJobPageEntry {
  @State isEditMode: boolean = false;
  @State editJobId: string = '';
  @State companyName: string = '';
  @State jobPosition: string = '';
  @State salary: string = '';
  @State location: string = '';
  @State description: string = '';
  @State notes: string = '';
  @State contactPerson: string = '';
  @State contactEmail: string = '';
  @State contactPhone: string = '';
  @State jobUrl: string = '';
  @State selectedStatus: JobStatus = JobStatus.WISHLIST;
  @State applicationDate: Date = new Date();
  @State showDatePicker: boolean = false;
  @State showApplicationDatePicker: boolean = false;
  @State isSaving: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      if (params.isEdit && params.jobId) {
        this.isEditMode = true;
        this.editJobId = params.jobId;
        this.loadJobData(params.jobId);
      }
      // 处理AI解析返回的数据
      if (params.parsedData) {
        this.fillParsedData(params.parsedData);
      }
    }
  }

  onPageShow(): void {
    // 检查是否有解析数据传入
    const params = router.getParams() as RouterParams;
    if (params?.parsedData) {
      this.fillParsedData(params.parsedData);
    }
  }

  fillParsedData(data: ParsedDataParams): void {
    if (data.companyName) this.companyName = data.companyName;
    if (data.position) this.jobPosition = data.position;
    if (data.salary) this.salary = data.salary;
    if (data.location) this.location = data.location;
    if (data.description) this.description = data.description;
    if (data.jobUrl) this.jobUrl = data.jobUrl;
  }

  loadJobData(jobId: string): void {
    const job = dataManager.getJobById(jobId);
    if (job) {
      this.companyName = job.companyName;
      this.jobPosition = job.position;
      this.salary = job.salary || '';
      this.location = job.location || '';
      this.description = job.description || '';
      this.notes = job.notes || '';
      this.contactPerson = job.contactPerson || '';
      this.contactEmail = job.contactEmail || '';
      this.contactPhone = job.contactPhone || '';
      this.jobUrl = job.jobUrl || '';
      this.selectedStatus = job.status;
      this.applicationDate = job.applicationDate || new Date();
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // AI 智能解析入口（仅新增模式显示）- iOS风格
          if (!this.isEditMode) {
            Row() {
              Column() {
                Text('✨')
                  .fontSize(24)
              }
              .width(50)
              .height(50)
              .backgroundColor('#E1F0FF')
              .borderRadius(12)
              .justifyContent(FlexAlign.Center)

              Column() {
                Text('AI 智能解析')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Text('粘贴职位描述或链接，自动填充表单')
                  .fontSize(14)
                  .fontColor('#8E8E93')
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 16 })
              .layoutWeight(1)

              Image($r('sys.symbol.chevron_right'))
                .width(14)
                .height(14)
                .fillColor('#C7C7CC')
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .onClick(() => {
              router.pushUrl({ url: 'pages/ai/AIParseForAddJobPage' });
            })
          }

          // 基本信息部分
          this.SectionHeader('基本信息')

          // 公司名称
          this.InputField('公司名称', '请输入公司名称', this.companyName, (value: string) => {
            this.companyName = value;
          }, true)

          // 职位名称
          this.InputField('职位名称', '请输入职位名称', this.jobPosition, (value: string) => {
            this.jobPosition = value;
          }, true)

          // 薪资
          this.InputField('薪资范围', '如：15-25K', this.salary, (value: string) => {
            this.salary = value;
          })

          // 工作地点
          this.InputField('工作地点', '请输入工作地点', this.location, (value: string) => {
            this.location = value;
          })

          // 职位状态 - iOS风格滑块
          Column() {
            Text('职位状态')
              .fontSize(14)
              .fontColor('#8E8E93')
              .margin({ bottom: 16 })

            // 滑块式状态选择器
            Row() {
              ForEach([JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER], (status: JobStatus, index: number) => {
                Row() {
                  // 圆点 - 第一个圆点为橙色
                  Column() {
                    Circle()
                      .width(this.selectedStatus === status ? 14 : 10)
                      .height(this.selectedStatus === status ? 14 : 10)
                      .fill(this.getStatusIndex(this.selectedStatus) >= index ? (index === 0 ? '#FF9500' : '#007AFF') : '#D1D1D6')
                  }
                  .width(24)
                  .height(24)
                  .justifyContent(FlexAlign.Center)
                  .onClick(() => {
                    this.selectedStatus = status;
                  })

                  // 连接线
                  if (index < 3) {
                    Row()
                      .layoutWeight(1)
                      .height(2)
                      .backgroundColor(this.getStatusIndex(this.selectedStatus) > index ? '#007AFF' : '#D1D1D6')
                  }
                }
                .layoutWeight(index < 3 ? 1 : 0)
              })
            }
            .width('100%')
            .padding({ left: 8, right: 8 })

            // 状态文字
            Row() {
              ForEach(['意愿', '申请', '面试', '录用'], (label: string, index: number) => {
                Text(label)
                  .fontSize(12)
                  .fontColor('#8E8E93')
                  .layoutWeight(1)
                  .textAlign(index === 0 ? TextAlign.Start : (index === 3 ? TextAlign.End : TextAlign.Center))
              })
            }
            .width('100%')
            .margin({ top: 8 })
            .padding({ left: 4, right: 4 })

            // 申请日期（仅非愿望清单状态显示）
            if (this.selectedStatus !== JobStatus.WISHLIST) {
              Row() {
                Text('申请日期')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width(80)

                Text(this.formatApplicationDate(this.applicationDate))
                  .fontSize(15)
                  .fontColor('#000000')
                  .layoutWeight(1)

                Text('>')
                  .fontSize(14)
                  .fontColor('#CCCCCC')
              }
              .width('100%')
              .height(44)
              .margin({ top: 12 })
              .onClick(() => {
                this.showApplicationDatePicker = true;
              })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

          // 职位描述部分
          this.SectionHeader('职位描述')

          Column() {
            TextArea({ placeholder: '输入或粘贴职位描述...', text: this.description })
              .width('100%')
              .height(120)
              .fontSize(14)
              .backgroundColor(Color.Transparent)
              .onChange((value: string) => {
                this.description = value;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })

          // 联系人信息
          this.SectionHeader('联系人信息（选填）')

          this.InputField('联系人', '请输入联系人姓名', this.contactPerson, (value: string) => {
            this.contactPerson = value;
          })

          this.InputField('邮箱', '请输入邮箱地址', this.contactEmail, (value: string) => {
            this.contactEmail = value;
          })

          this.InputField('电话', '请输入电话号码', this.contactPhone, (value: string) => {
            this.contactPhone = value;
          })

          // 其他信息
          this.SectionHeader('其他信息（选填）')

          this.InputField('职位链接', '请输入职位链接', this.jobUrl, (value: string) => {
            this.jobUrl = value;
          })

          Column() {
            Text('备注')
              .fontSize(14)
              .fontColor('#666666')
              .margin({ bottom: 8 })

            TextArea({ placeholder: '添加任何备注信息...', text: this.notes })
              .width('100%')
              .height(80)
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
          .alignItems(HorizontalAlign.Start)

          // 保存按钮 - iOS风格
          Button(this.isSaving ? '保存中...' : '保存')
            .width('100%')
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(this.canSave() ? '#007AFF' : '#C7C7CC')
            .borderRadius(12)
            .enabled(this.canSave() && !this.isSaving)
            .margin({ bottom: 40 })
            .onClick(() => {
              this.saveJob();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F2F2F7')
    }
    .title(this.isEditMode ? '编辑职位' : '添加职位')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showApplicationDatePicker, this.ApplicationDatePickerSheet(), {
      height: 300,
      showClose: true
    })
  }

  @Builder
  ApplicationDatePickerSheet() {
    Column() {
      Text('选择申请日期')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      DatePicker({
        start: new Date(2020, 0, 1),
        end: new Date(),
        selected: this.applicationDate
      })
        .onChange((value: DatePickerResult) => {
          this.applicationDate = new Date(value.year ?? 2025, value.month ?? 0, value.day ?? 1);
        })

      Button('确定')
        .width('90%')
        .height(44)
        .margin({ top: 20 })
        .onClick(() => {
          this.showApplicationDatePicker = false;
        })
    }
    .width('100%')
  }

  formatApplicationDate(date: Date): string {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor('#8E8E93')
      .fontWeight(FontWeight.Medium)
      .margin({ top: 16, bottom: 8, left: 16 })
  }

  @Builder
  InputField(label: string, placeholder: string, value: string, onChange: (value: string) => void, required: boolean = false) {
    Column() {
      Row() {
        Text(label)
          .fontSize(14)
          .fontColor('#8E8E93')

        if (required) {
          Text(' *')
            .fontSize(14)
            .fontColor('#FF3B30')
        }
      }
      .margin({ bottom: 8 })

      TextInput({ placeholder: placeholder, text: value })
        .width('100%')
        .height(44)
        .fontSize(17)
        .backgroundColor('#F2F2F7')
        .borderRadius(10)
        .padding({ left: 12, right: 12 })
        .caretColor('#007AFF')
        .placeholderColor('#C7C7CC')
        .onChange(onChange)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .margin({ bottom: 1 })
    .alignItems(HorizontalAlign.Start)
  }

  getStatusIndex(status: JobStatus): number {
    const statusOrder = [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER];
    return statusOrder.indexOf(status);
  }

  canSave(): boolean {
    return this.companyName.trim().length > 0 && this.jobPosition.trim().length > 0;
  }

  async saveJob(): Promise<void> {
    if (!this.canSave()) return;

    this.isSaving = true;

    try {
      if (this.isEditMode) {
        // 编辑模式：更新现有职位
        const existingJob = dataManager.getJobById(this.editJobId);
        if (existingJob) {
          existingJob.companyName = this.companyName.trim();
          existingJob.position = this.jobPosition.trim();
          existingJob.salary = this.salary.trim();
          existingJob.location = this.location.trim();
          existingJob.description = this.description.trim();
          existingJob.notes = this.notes.trim();
          existingJob.contactPerson = this.contactPerson.trim();
          existingJob.contactEmail = this.contactEmail.trim();
          existingJob.contactPhone = this.contactPhone.trim();
          existingJob.jobUrl = this.jobUrl.trim();
          existingJob.status = this.selectedStatus;
          if (this.selectedStatus !== JobStatus.WISHLIST) {
            existingJob.applicationDate = this.applicationDate;
          }
          await dataManager.updateJob(existingJob);
        }
      } else {
        // 新增模式
        const job = new Job(
          this.companyName.trim(),
          this.jobPosition.trim(),
          this.salary.trim(),
          undefined,
          this.selectedStatus,
          [],
          this.selectedStatus !== JobStatus.WISHLIST ? this.applicationDate : undefined,
          this.location.trim() || undefined,
          this.description.trim() || undefined,
          this.notes.trim() || undefined,
          this.contactPerson.trim() || undefined,
          this.contactEmail.trim() || undefined,
          this.contactPhone.trim() || undefined,
          false,
          false,
          undefined,
          false,
          this.jobUrl.trim() || undefined,
          DescriptionType.TEXT,
          undefined,
          undefined,
          new Date()
        );
        await dataManager.addJob(job);
      }

      router.back();
    } catch (error) {
      console.error('Save job error:', JSON.stringify(error));
    } finally {
      this.isSaving = false;
    }
  }
}
