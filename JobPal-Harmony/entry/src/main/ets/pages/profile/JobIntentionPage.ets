import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { JobIntention, JobType, SalaryRange, PRESET_CITIES, PRESET_INDUSTRIES, PRESET_SALARY_RANGES } from '../../models/JobIntention';

// 求职类型选项
class JobTypeOption {
  type: JobType = JobType.FULL_TIME;
  label: string = '';

  constructor(type: JobType, label: string) {
    this.type = type;
    this.label = label;
  }
}

@Entry
@Component
struct JobIntentionPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  // 表单状态
  @State jobType: JobType = JobType.FULL_TIME;
  @State workCities: string[] = [];
  @State desiredPosition: string = '';
  @State salaryRange: SalaryRange = new SalaryRange(0, 0);
  @State industries: string[] = [];

  // 弹窗状态
  @State showCitySheet: boolean = false;
  @State showIndustrySheet: boolean = false;
  @State pendingWorkCities: string[] = [];
  @State pendingIndustries: string[] = [];
  @State customCityInput: string = '';
  @State customIndustryInput: string = '';

  private intention: JobIntention = new JobIntention();
  private readonly THEME_COLOR: string = '#007AFF';
  private readonly MAX_CITIES: number = 3;
  private readonly MAX_INDUSTRIES: number = 2;

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadData();
  }

  loadData(): void {
    const saved = dataManager.jobIntention;
    if (saved) {
      this.intention = saved;
      this.jobType = saved.jobType;
      this.workCities = saved.workCities.slice();
      this.desiredPosition = saved.position;
      this.salaryRange = new SalaryRange(saved.salaryRange.min, saved.salaryRange.max);
      this.industries = saved.industries ? saved.industries.slice() : [];
    }
    this.pendingWorkCities = this.workCities.slice();
    this.pendingIndustries = this.industries.slice();
  }

  syncToIntention(): void {
    this.intention.jobType = this.jobType;
    this.intention.workCities = this.workCities.slice();
    this.intention.position = this.desiredPosition;
    this.intention.salaryRange = new SalaryRange(this.salaryRange.min, this.salaryRange.max);
    this.intention.industries = this.industries.slice();
    this.intention.updatedAt = new Date();
  }

  async saveData(): Promise<void> {
    this.syncToIntention();
    await dataManager.setJobIntention(this.intention);
    await dataManager.syncUserProfile();
    router.back();
  }

  getJobTypeOptions(): JobTypeOption[] {
    return [
      new JobTypeOption(JobType.FULL_TIME, '全职'),
      new JobTypeOption(JobType.PART_TIME, '兼职'),
      new JobTypeOption(JobType.INTERNSHIP, '实习'),
      new JobTypeOption(JobType.FREELANCE, '自由职业')
    ];
  }

  getJobTypeText(): string {
    switch (this.jobType) {
      case JobType.FULL_TIME: return '全职';
      case JobType.PART_TIME: return '兼职';
      case JobType.INTERNSHIP: return '实习';
      case JobType.FREELANCE: return '自由职业';
      default: return '全职';
    }
  }

  getSalaryText(): string {
    if (this.salaryRange.min === 0 && this.salaryRange.max === 0) {
      return '面议';
    }
    return `${this.salaryRange.min}-${this.salaryRange.max}K`;
  }

  build() {
    Navigation() {
      Stack() {
        Scroll() {
          Column() {
            // 名片预览卡
            this.PreviewCard()

            // 编辑区域
            Column() {
              // 期望职位
              this.PositionSection()

              // 工作城市
              this.CitiesSection()

              // 期望薪资
              this.SalarySection()

              // 期望行业
              this.IndustrySection()

              // 求职类型
              this.JobTypeSection()
            }
            .width('100%')
            .padding({ top: 8 })

            // 底部间距
            Column().height(100)
          }
          .width('100%')
          .padding(16)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

        // 底部保存按钮
        Column() {
          Button('保存')
            .width('90%')
            .height(50)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(this.THEME_COLOR)
            .borderRadius(25)
            .onClick(() => this.saveData())
        }
        .width('100%')
        .padding({ bottom: 34 })
        .position({ x: 0, y: '100%' })
        .translate({ y: -84 })
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

        // 城市选择弹窗
        if (this.showCitySheet) {
          this.SheetOverlay()
          this.CitySheetContent()
        }

        // 行业选择弹窗
        if (this.showIndustrySheet) {
          this.SheetOverlay()
          this.IndustrySheetContent()
        }
      }
    }
    .title('求职名片')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  // 名片预览卡
  @Builder
  PreviewCard() {
    Column() {
      // 期望职位
      Row() {
        Text('🎯')
          .fontSize(24)
          .margin({ right: 10 })
        Text(this.desiredPosition || '未设置职位')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.desiredPosition ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')

      // 标签行
      if (this.workCities.length > 0 || this.salaryRange.min > 0 || this.salaryRange.max > 0 ||
          this.industries.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          // 城市
          ForEach(this.workCities, (city: string) => {
            Text(city)
              .fontSize(13)
              .fontColor('#5856D6')
              .backgroundColor('rgba(88, 86, 214, 0.1)')
              .borderRadius(14)
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .margin({ right: 8, top: 12 })
          })

          // 薪资
          Text(this.getSalaryText())
            .fontSize(13)
            .fontColor('#34C759')
            .backgroundColor('rgba(52, 199, 89, 0.1)')
            .borderRadius(14)
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .margin({ right: 8, top: 12 })

          // 行业
          ForEach(this.industries, (industry: string) => {
            Text(industry)
              .fontSize(13)
              .fontColor('#FF9500')
              .backgroundColor('rgba(255, 149, 0, 0.1)')
              .borderRadius(14)
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .margin({ right: 8, top: 12 })
          })

          // 求职类型
          Text(this.getJobTypeText())
            .fontSize(13)
            .fontColor(this.THEME_COLOR)
            .backgroundColor('rgba(0, 122, 255, 0.1)')
            .borderRadius(14)
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .margin({ top: 12 })
        }
        .width('100%')
      } else {
        Text('完善下方信息，预览你的求职名片')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .shadow({ radius: 8, color: 'rgba(0, 0, 0, 0.05)', offsetY: 2 })
  }

  // 期望职位
  @Builder
  PositionSection() {
    Column() {
      Text('期望职位')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 10 })

      TextInput({ text: this.desiredPosition, placeholder: '如：高级前端工程师' })
        .width('100%')
        .height(48)
        .fontSize(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .padding({ left: 16, right: 16 })
        .onChange((value: string) => {
          this.desiredPosition = value;
        })
    }
    .width('100%')
    .margin({ top: 20 })
  }

  // 工作城市
  @Builder
  CitiesSection() {
    Column() {
      Row() {
        Text('工作城市')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(`最多${this.MAX_CITIES}个`)
          .fontSize(12)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .margin({ bottom: 10 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.workCities, (city: string) => {
          Row() {
            Text(city)
              .fontSize(14)
              .fontColor('#5856D6')
            Image($r('sys.symbol.xmark'))
              .width(12)
              .height(12)
              .fillColor('#5856D6')
              .margin({ left: 6 })
          }
          .backgroundColor('rgba(88, 86, 214, 0.1)')
          .borderRadius(16)
          .padding({ left: 14, right: 12, top: 8, bottom: 8 })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.workCities = this.workCities.filter(c => c !== city);
          })
        })

        // 添加按钮
        if (this.workCities.length < this.MAX_CITIES) {
          Row() {
            Text('+')
              .fontSize(16)
              .fontColor(AppColors.TEXT_TERTIARY)
            Text(' 添加城市')
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
          }
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(16)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .border({ width: 1, color: '#E5E5EA', style: BorderStyle.Dashed })
          .onClick(() => {
            this.pendingWorkCities = this.workCities.slice();
            this.customCityInput = '';
            this.showCitySheet = true;
          })
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ top: 24 })
  }

  // 期望薪资
  @Builder
  SalarySection() {
    Column() {
      Text('期望薪资')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 10 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PRESET_SALARY_RANGES, (range: SalaryRange) => {
          Text(range.min === 0 && range.max === 0 ? '面议' : `${range.min}-${range.max}K`)
            .fontSize(14)
            .fontColor(this.salaryRange.min === range.min && this.salaryRange.max === range.max ?
              '#FFFFFF' : AppColors.TEXT_PRIMARY)
            .backgroundColor(this.salaryRange.min === range.min && this.salaryRange.max === range.max ?
              this.THEME_COLOR : AppColors.BACKGROUND_CARD)
            .borderRadius(16)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => {
              this.salaryRange = new SalaryRange(range.min, range.max);
            })
        })
      }
      .width('100%')
    }
    .width('100%')
    .margin({ top: 24 })
  }

  // 期望行业
  @Builder
  IndustrySection() {
    Column() {
      Row() {
        Text('期望行业')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(`最多${this.MAX_INDUSTRIES}个`)
          .fontSize(12)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .margin({ bottom: 10 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.industries, (industry: string) => {
          Row() {
            Text(industry)
              .fontSize(14)
              .fontColor('#FF9500')
            Image($r('sys.symbol.xmark'))
              .width(12)
              .height(12)
              .fillColor('#FF9500')
              .margin({ left: 6 })
          }
          .backgroundColor('rgba(255, 149, 0, 0.1)')
          .borderRadius(16)
          .padding({ left: 14, right: 12, top: 8, bottom: 8 })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.industries = this.industries.filter(i => i !== industry);
          })
        })

        // 添加按钮
        if (this.industries.length < this.MAX_INDUSTRIES) {
          Row() {
            Text('+')
              .fontSize(16)
              .fontColor(AppColors.TEXT_TERTIARY)
            Text(' 添加行业')
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
          }
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(16)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .border({ width: 1, color: '#E5E5EA', style: BorderStyle.Dashed })
          .onClick(() => {
            this.pendingIndustries = this.industries.slice();
            this.customIndustryInput = '';
            this.showIndustrySheet = true;
          })
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ top: 24 })
  }

  // 求职类型
  @Builder
  JobTypeSection() {
    Column() {
      Text('求职类型')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 10 })

      Row({ space: 8 }) {
        ForEach(this.getJobTypeOptions(), (option: JobTypeOption) => {
          Text(option.label)
            .fontSize(14)
            .fontColor(this.jobType === option.type ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
            .backgroundColor(this.jobType === option.type ? this.THEME_COLOR : AppColors.BACKGROUND_CARD)
            .borderRadius(16)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .onClick(() => {
              this.jobType = option.type;
            })
        })
      }
      .width('100%')
    }
    .width('100%')
    .margin({ top: 24 })
  }

  @Builder
  SheetOverlay() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        this.showCitySheet = false;
        this.showIndustrySheet = false;
      })
  }

  // 城市选择弹窗
  @Builder
  CitySheetContent() {
    Column() {
      // 拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      // 标题栏
      Row() {
        Text('选择工作城市')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Text(`${this.pendingWorkCities.length}/${this.MAX_CITIES}`)
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ right: 12 })
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showCitySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 12 })

      // 自定义输入
      Row() {
        TextInput({ placeholder: '输入其他城市', text: this.customCityInput })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor('#F8F8F8')
          .borderRadius(10)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.customCityInput = value;
          })

        Button('添加')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(10)
          .margin({ left: 10 })
          .padding({ left: 20, right: 20 })
          .enabled(this.customCityInput.trim().length > 0 && this.pendingWorkCities.length < this.MAX_CITIES)
          .onClick(() => {
            const city = this.customCityInput.trim();
            if (city && !this.pendingWorkCities.includes(city)) {
              this.pendingWorkCities = [...this.pendingWorkCities, city];
              this.customCityInput = '';
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })

      // 已选城市
      if (this.pendingWorkCities.length > 0) {
        Column() {
          Text('已选城市')
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 8 })

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.pendingWorkCities, (city: string) => {
              Row() {
                Text(city)
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                Image($r('sys.symbol.xmark'))
                  .width(12)
                  .height(12)
                  .fillColor('#FFFFFF')
                  .margin({ left: 6 })
              }
              .backgroundColor(this.THEME_COLOR)
              .borderRadius(18)
              .padding({ left: 14, right: 12, top: 7, bottom: 7 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.pendingWorkCities = this.pendingWorkCities.filter(c => c !== city);
              })
            })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 16 })
      }

      Text('热门城市')
        .fontSize(13)
        .fontColor(AppColors.TEXT_SECONDARY)
        .width('100%')
        .padding({ left: 20, bottom: 10 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(PRESET_CITIES, (city: string) => {
            Text(city)
              .fontSize(14)
              .fontColor(this.pendingWorkCities.includes(city) ? '#FFFFFF' : '#333333')
              .backgroundColor(this.pendingWorkCities.includes(city) ? this.THEME_COLOR : '#F8F8F8')
              .borderRadius(18)
              .padding({ left: 18, right: 18, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                if (this.pendingWorkCities.includes(city)) {
                  this.pendingWorkCities = this.pendingWorkCities.filter(c => c !== city);
                } else if (this.pendingWorkCities.length < this.MAX_CITIES) {
                  this.pendingWorkCities = [...this.pendingWorkCities, city];
                }
              })
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.THEME_COLOR)
        .borderRadius(25)
        .margin({ top: 16, bottom: 34 })
        .onClick(() => {
          this.workCities = this.pendingWorkCities.slice();
          this.showCitySheet = false;
        })
    }
    .width('100%')
    .height('70%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '30%' })
  }

  // 行业选择弹窗
  @Builder
  IndustrySheetContent() {
    Column() {
      // 拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      // 标题栏
      Row() {
        Text('选择期望行业')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Text(`${this.pendingIndustries.length}/${this.MAX_INDUSTRIES}`)
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ right: 12 })
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showIndustrySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 12 })

      // 自定义输入
      Row() {
        TextInput({ placeholder: '输入其他行业', text: this.customIndustryInput })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor('#F8F8F8')
          .borderRadius(10)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.customIndustryInput = value;
          })

        Button('添加')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(10)
          .margin({ left: 10 })
          .padding({ left: 20, right: 20 })
          .enabled(this.customIndustryInput.trim().length > 0 && this.pendingIndustries.length < this.MAX_INDUSTRIES)
          .onClick(() => {
            const industry = this.customIndustryInput.trim();
            if (industry && !this.pendingIndustries.includes(industry)) {
              this.pendingIndustries = [...this.pendingIndustries, industry];
              this.customIndustryInput = '';
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })

      // 已选行业
      if (this.pendingIndustries.length > 0) {
        Column() {
          Text('已选行业')
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
            .width('100%')
            .margin({ bottom: 8 })

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.pendingIndustries, (industry: string) => {
              Row() {
                Text(industry)
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                Image($r('sys.symbol.xmark'))
                  .width(12)
                  .height(12)
                  .fillColor('#FFFFFF')
                  .margin({ left: 6 })
              }
              .backgroundColor(this.THEME_COLOR)
              .borderRadius(18)
              .padding({ left: 14, right: 12, top: 7, bottom: 7 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.pendingIndustries = this.pendingIndustries.filter(i => i !== industry);
              })
            })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 16 })
      }

      Text('热门行业')
        .fontSize(13)
        .fontColor(AppColors.TEXT_SECONDARY)
        .width('100%')
        .padding({ left: 20, bottom: 10 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(PRESET_INDUSTRIES.filter(i => i !== '不限'), (industry: string) => {
            Text(industry)
              .fontSize(14)
              .fontColor(this.pendingIndustries.includes(industry) ? '#FFFFFF' : '#333333')
              .backgroundColor(this.pendingIndustries.includes(industry) ? this.THEME_COLOR : '#F8F8F8')
              .borderRadius(18)
              .padding({ left: 18, right: 18, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                if (this.pendingIndustries.includes(industry)) {
                  this.pendingIndustries = this.pendingIndustries.filter(i => i !== industry);
                } else if (this.pendingIndustries.length < this.MAX_INDUSTRIES) {
                  this.pendingIndustries = [...this.pendingIndustries, industry];
                }
              })
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.THEME_COLOR)
        .borderRadius(25)
        .margin({ top: 16, bottom: 34 })
        .onClick(() => {
          this.industries = this.pendingIndustries.slice();
          this.showIndustrySheet = false;
        })
    }
    .width('100%')
    .height('70%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '30%' })
  }
}
