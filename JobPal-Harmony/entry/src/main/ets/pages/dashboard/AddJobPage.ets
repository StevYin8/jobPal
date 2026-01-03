import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, DescriptionType } from '../../models/Job';
import { dataManager } from '../../services/DataManager';
import { AppColors } from '../../constants/Colors';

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

interface StatusItem {
  status: JobStatus;
  label: string;
  color: string;
}

// 描述类型枚举
enum DescriptionInputType {
  TEXT = 'text',
  IMAGE = 'image'
}

@Entry
@Component
struct AddJobPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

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
  @State showApplicationDatePicker: boolean = false;
  @State isSaving: boolean = false;
  @State descriptionInputType: DescriptionInputType = DescriptionInputType.TEXT;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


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
        Column({ space: 0 }) {
          // TODO: 下个版本恢复 AI 智能解析入口
          // AI 智能解析入口（仅新增模式显示）- iOS风格
          // if (!this.isEditMode) {
          //   this.AIParseEntryCard()
          // }

          // 基本信息部分
          this.SectionHeader('基本信息')
          Column() {
            this.InputField('公司名称', '请输入公司名称', this.companyName, (value: string) => {
              this.companyName = value;
            }, true)
            this.Divider()
            this.InputField('职位名称', '请输入职位名称', this.jobPosition, (value: string) => {
              this.jobPosition = value;
            }, true)
            this.Divider()
            // 职位状态（移到基本信息部分，和iOS一致）
            this.StatusSelector()
            
            // 申请日期（仅非愿望清单状态显示）
            if (this.selectedStatus !== JobStatus.WISHLIST) {
              this.Divider()
              this.DatePickerField()
            }
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 薪资信息
          this.SectionHeader('薪资信息')
          Column() {
            this.InputField('薪资范围', '例如：20K-30K', this.salary, (value: string) => {
              this.salary = value;
            })
            Text('填写月薪范围，例如：20K-30K，25K以上等')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .padding({ left: 16, right: 16, bottom: 12 })
              .width('100%')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 工作地点
          this.SectionHeader('工作地点')
          Column() {
            this.InputField('地址', '请输入工作地点', this.location, (value: string) => {
              this.location = value;
            })
            Text('填写公司地址，方便后续导航')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .padding({ left: 16, right: 16, bottom: 12 })
              .width('100%')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 职位信息
          this.SectionHeader('职位信息')
          Column() {
            // 职位描述标签
            Text('职位描述')
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: 16, right: 16, top: 12 })

            // 文字/图片切换按钮
            this.DescriptionTypeSelector()

            // 根据类型显示不同内容
            if (this.descriptionInputType === DescriptionInputType.TEXT) {
              TextArea({ placeholder: '输入或粘贴职位描述...', text: this.description })
                .width('100%')
                .height(120)
                .fontSize(16)
                .backgroundColor(AppColors.BACKGROUND_SECONDARY)
                .borderRadius(10)
                .padding(12)
                .placeholderColor(AppColors.TEXT_DISABLED)
                .margin({ left: 16, right: 16, bottom: 12 })
                .onChange((value: string) => {
                  this.description = value;
                })
            } else {
              // 图片模式占位
              Column() {
                Text('🖼️')
                  .fontSize(32)
                Text('点击选择图片')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 8 })
                Text('最多可添加5张图片')
                  .fontSize(12)
                  .fontColor(AppColors.TEXT_TERTIARY)
                  .margin({ top: 4 })
              }
              .width('100%')
              .height(150)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(AppColors.BACKGROUND_SECONDARY)
              .borderRadius(10)
              .margin({ left: 16, right: 16, bottom: 12 })
              .border({
                width: 1,
                color: '#D1D1D6',
                style: BorderStyle.Dashed
              })
            }
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 职位链接
          this.SectionHeader('职位链接')
          Column() {
            this.InputField('职位 URL', '请输入职位链接', this.jobUrl, (value: string) => {
              this.jobUrl = value;
            })
            Text('粘贴职位来源的链接，方便后续查看')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .padding({ left: 16, right: 16, bottom: 12 })
              .width('100%')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 联系人信息
          this.SectionHeader('联系人信息（选填）')
          Column() {
            this.InputField('联系人', '请输入联系人姓名', this.contactPerson, (value: string) => {
              this.contactPerson = value;
            })
            this.Divider()
            this.InputField('邮箱', '请输入邮箱地址', this.contactEmail, (value: string) => {
              this.contactEmail = value;
            })
            this.Divider()
            this.InputField('电话', '请输入电话号码', this.contactPhone, (value: string) => {
              this.contactPhone = value;
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 备注
          this.SectionHeader('备注')
          Column() {
            this.TextAreaField('个人备注', '添加任何备注信息...', this.notes, (value: string) => {
              this.notes = value;
            }, 120)
            Text('可以记录一些个人想法或注意事项')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .padding({ left: 16, right: 16, bottom: 12 })
              .width('100%')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16 })

          // 保存按钮
          Button(this.isSaving ? '保存中...' : '保存')
            .width('100%')
            .height(50)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(this.canSave() ? AppColors.PRIMARY : AppColors.TEXT_DISABLED)
            .borderRadius(12)
            .enabled(this.canSave() && !this.isSaving)
            .margin({ top: 24, bottom: 40, left: 16, right: 16 })
            .onClick(() => {
              this.saveJob();
            })
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .scrollBar(BarState.Auto)
    }
    .title(this.isEditMode ? '编辑职位' : '添加职位')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showApplicationDatePicker, this.ApplicationDatePickerSheet(), {
      height: 320,
      showClose: true,
      backgroundColor: Color.White
    })
  }

  // AI解析入口卡片
  @Builder
  AIParseEntryCard() {
    Row({ space: 12 }) {
      // 渐变图标 - 使用魔法棒图标，和iOS一致
      Column() {
        Text('✨')
          .fontSize(22)
      }
      .width(44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .linearGradient({
        angle: 135,
        colors: [[0x9C27B0, 0.0], [0x2196F3, 1.0]]
      })
      .borderRadius(12)

      Column({ space: 4 }) {
        Text('AI 智能解析 JD')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
        Text('粘贴职位描述或链接，自动填充信息')
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor(AppColors.TEXT_DISABLED)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ top: 16, bottom: 8, left: 16, right: 16 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/ai/AIParseForAddJobPage' });
    })
  }

  // 分组标题
  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_SECONDARY)
      .fontWeight(FontWeight.Medium)
      .margin({ top: 20, bottom: 8, left: 16 })
  }

  // 描述类型选择器（文字/图片切换）
  @Builder
  DescriptionTypeSelector() {
    Row({ space: 0 }) {
      // 文字按钮
      Row({ space: 6 }) {
        Text('≡')
          .fontSize(14)
          .fontColor(this.descriptionInputType === DescriptionInputType.TEXT ? Color.White : '#000000')
        Text('文字')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.descriptionInputType === DescriptionInputType.TEXT ? Color.White : '#000000')
      }
      .layoutWeight(1)
      .height(36)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.descriptionInputType === DescriptionInputType.TEXT ? AppColors.PRIMARY : Color.Transparent)
      .borderRadius(8)
      .onClick(() => {
        this.descriptionInputType = DescriptionInputType.TEXT;
      })

      // 图片按钮
      Row({ space: 6 }) {
        Text('🖼')
          .fontSize(14)
        Text('图片')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.descriptionInputType === DescriptionInputType.IMAGE ? Color.White : '#000000')
      }
      .layoutWeight(1)
      .height(36)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.descriptionInputType === DescriptionInputType.IMAGE ? AppColors.PRIMARY : Color.Transparent)
      .borderRadius(8)
      .onClick(() => {
        this.descriptionInputType = DescriptionInputType.IMAGE;
      })
    }
    .width('100%')
    .padding(4)
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    .borderRadius(10)
    .margin({ left: 16, right: 16, top: 8, bottom: 12 })
  }

  // 表单卡片容器
  @Builder
  FormCard() {
    Column() {
      // Content will be added as children
    }
    .width('100%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ left: 16, right: 16 })
  }

  // 输入框
  @Builder
  InputField(label: string, placeholder: string, value: string, onChange: (value: string) => void, required: boolean = false) {
    Column({ space: 8 }) {
      Row({ space: 4 }) {
        Text(label)
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
        if (required) {
          Text('*')
            .fontSize(15)
            .fontColor('#FF3B30')
        }
      }
      .width('100%')

      TextInput({ placeholder: placeholder, text: value })
        .width('100%')
        .height(44)
        .fontSize(16)
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
        .borderRadius(10)
        .padding({ left: 12, right: 12 })
        .placeholderColor(AppColors.TEXT_DISABLED)
        .onChange(onChange)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  // 文本域
  @Builder
  TextAreaField(label: string, placeholder: string, value: string, onChange: (value: string) => void, height: number = 100) {
    Column({ space: 8 }) {
      Text(label)
        .fontSize(15)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width('100%')

      TextArea({ placeholder: placeholder, text: value })
        .width('100%')
        .height(height)
        .fontSize(16)
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
        .borderRadius(10)
        .padding(12)
        .placeholderColor(AppColors.TEXT_DISABLED)
        .onChange(onChange)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  // 分割线
  @Builder
  Divider() {
    Row()
      .width('100%')
      .height(0.5)
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      .margin({ left: 16 })
  }

  // 状态选择器 - iOS风格进度条
  @Builder
  StatusSelector() {
    Column({ space: 16 }) {
      Text('职位状态')
        .fontSize(15)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width('100%')

      // 进度条式状态选择器
      Column({ space: 12 }) {
        Row({ space: 0 }) {
          ForEach([
            { status: JobStatus.WISHLIST, label: '意愿', color: '#FF9500' },
            { status: JobStatus.APPLIED, label: '申请', color: AppColors.PRIMARY },
            { status: JobStatus.INTERVIEWING, label: '面试', color: '#9C27B0' },
            { status: JobStatus.OFFER, label: '录用', color: '#4CAF50' }
          ] as StatusItem[], (item: StatusItem, index: number) => {
            Row() {
              // 圆点
              Column() {
                Circle()
                  .width(this.selectedStatus === item.status ? 16 : 12)
                  .height(this.selectedStatus === item.status ? 16 : 12)
                  .fill(this.getStatusIndex(this.selectedStatus) >= index ? item.color : '#D1D1D6')
              }
              .width(28)
              .height(28)
              .justifyContent(FlexAlign.Center)
              .onClick(() => {
                this.selectedStatus = item.status;
              })

              // 连接线
              if (index < 3) {
                Row()
                  .layoutWeight(1)
                  .height(2)
                  .backgroundColor(this.getStatusIndex(this.selectedStatus) > index ? AppColors.PRIMARY : '#D1D1D6')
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
              .fontSize(13)
              .fontColor(this.getStatusIndex(this.selectedStatus) >= index ? '#000000' : AppColors.TEXT_SECONDARY)
              .fontWeight(this.getStatusIndex(this.selectedStatus) === index ? FontWeight.Medium : FontWeight.Regular)
              .layoutWeight(1)
              .textAlign(index === 0 ? TextAlign.Start : (index === 3 ? TextAlign.End : TextAlign.Center))
          })
        }
        .width('100%')
        .padding({ left: 4, right: 4 })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  // 日期选择器字段
  @Builder
  DatePickerField() {
    Row() {
      Text('申请日期')
        .fontSize(15)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Row({ space: 8 }) {
        Text(this.formatApplicationDate(this.applicationDate))
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
        Image($r('sys.symbol.chevron_right'))
          .width(12)
          .height(12)
          .fillColor(AppColors.TEXT_DISABLED)
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.showApplicationDatePicker = true;
    })
  }

  // 日期选择器弹窗
  @Builder
  ApplicationDatePickerSheet() {
    Column({ space: 20 }) {
      Text('选择申请日期')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 24 })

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
        .height(50)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(12)
        .margin({ bottom: 24 })
        .onClick(() => {
          this.showApplicationDatePicker = false;
        })
    }
    .width('100%')
    .backgroundColor(Color.White)
  }

  // 格式化日期
  formatApplicationDate(date: Date): string {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  // 获取状态索引
  getStatusIndex(status: JobStatus): number {
    const statusOrder = [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER];
    return statusOrder.indexOf(status);
  }

  // 是否可以保存
  canSave(): boolean {
    return this.companyName.trim().length > 0 && this.jobPosition.trim().length > 0;
  }

  // 保存职位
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
