import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { JobIntention, JobType, SalaryRange, PRESET_CITIES, PRESET_INDUSTRIES, PRESET_SALARY_RANGES } from '../../models/JobIntention';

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

  // 直接使用 @State 监听 intention 的各个字段
  @State jobType: JobType = JobType.FULL_TIME;
  @State workCities: string[] = [];
  @State desiredPosition: string = '';
  @State salaryRange: SalaryRange = new SalaryRange(0, 0);
  @State customSalary: string = '';
  @State industries: string[] = [];
  @State customIndustry: string = '';
  
  @State showJobTypeSheet: boolean = false;
  @State showCitySheet: boolean = false;
  @State showPositionSheet: boolean = false;
  @State showSalarySheet: boolean = false;
  @State showIndustrySheet: boolean = false;
  @State editingPosition: string = '';
  @State customCityInput: string = '';
  @State customSalaryInput: string = '';
  @State customIndustryInput: string = '';
  @State pendingWorkCities: string[] = [];
  @State pendingIndustries: string[] = [];
  
  private intention: JobIntention = new JobIntention();
  private readonly THEME_COLOR: string = '#007AFF';
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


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
      this.customSalary = saved.customSalary || '';
      this.industries = saved.industries ? saved.industries.slice() : [];
      this.customIndustry = saved.customIndustry || '';
    }
    this.editingPosition = this.desiredPosition;
    this.customSalaryInput = this.customSalary;
    this.customIndustryInput = this.customIndustry;
    this.pendingWorkCities = this.workCities.slice();
    this.pendingIndustries = this.industries.slice();
  }

  syncToIntention(): void {
    this.intention.jobType = this.jobType;
    this.intention.workCities = this.workCities.slice();
    this.intention.position = this.desiredPosition;
    this.intention.salaryRange = new SalaryRange(this.salaryRange.min, this.salaryRange.max);
    this.intention.customSalary = this.customSalary;
    this.intention.industries = this.industries.slice();
    this.intention.customIndustry = this.customIndustry;
    this.intention.updatedAt = new Date();
  }

  async saveData(): Promise<void> {
    this.syncToIntention();
    await dataManager.setJobIntention(this.intention);
    await dataManager.syncUserProfile();
    router.back();
  }

  getJobTypeOptions(): JobTypeOption[] {
    const options: JobTypeOption[] = [];
    options.push(new JobTypeOption(JobType.FULL_TIME, '全职'));
    options.push(new JobTypeOption(JobType.PART_TIME, '兼职'));
    options.push(new JobTypeOption(JobType.INTERNSHIP, '实习'));
    options.push(new JobTypeOption(JobType.FREELANCE, '自由职业'));
    return options;
  }

  closeAllSheets(): void {
    this.showJobTypeSheet = false;
    this.showCitySheet = false;
    this.showPositionSheet = false;
    this.showSalarySheet = false;
    this.showIndustrySheet = false;
  }

  prepareCitySheet(): void {
    this.pendingWorkCities = this.workCities.slice();
    this.customCityInput = '';
  }

  confirmCities(): void {
    this.workCities = this.pendingWorkCities.slice();
    this.showCitySheet = false;
  }

  prepareSalarySheet(): void {
    this.customSalaryInput = this.customSalary;
  }

  prepareIndustrySheet(): void {
    this.customIndustryInput = this.customIndustry;
    this.pendingIndustries = this.industries.slice();
  }

  confirmIndustries(): void {
    this.industries = this.pendingIndustries.slice();
    this.showIndustrySheet = false;
  }

  getJobTypeText(): string {
    switch (this.jobType) {
      case JobType.FULL_TIME:
        return '全职';
      case JobType.PART_TIME:
        return '兼职';
      case JobType.INTERNSHIP:
        return '实习';
      case JobType.FREELANCE:
        return '自由职业';
      default:
        return '全职';
    }
  }

  getCitiesDisplayText(): string {
    if (this.workCities.length === 0) {
      return '请选择';
    }
    if (this.workCities.length <= 2) {
      return this.workCities.join('、');
    }
    return this.workCities.slice(0, 2).join('、') + `等${this.workCities.length}个`;
  }

  getSalaryDisplayText(): string {
    if (this.customSalary) {
      return this.customSalary;
    }
    if (this.salaryRange.min === 0 && this.salaryRange.max === 0) {
      return '面议';
    }
    return `${this.salaryRange.min}-${this.salaryRange.max}K`;
  }

  getIndustryDisplayText(): string {
    if (this.customIndustry) {
      return this.customIndustry;
    }
    if (this.industries.length === 0) {
      return '不限';
    }
    if (this.industries.length <= 2) {
      return this.industries.join('、');
    }
    return this.industries.slice(0, 2).join('、') + `等${this.industries.length}个`;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          Scroll() {
            Column() {
              Text('完善期望获得求职机会')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .width('100%')
                .padding({ left: 16, top: 20, bottom: 16 })

              this.JobTypeRow()
              this.CitiesRow()
              this.PositionRow()
              this.SalaryRow()
              this.IndustryRow()
            }
            .width('100%')
          }
          .layoutWeight(1)

          Button('保存')
            .width('90%')
            .height(50)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(this.THEME_COLOR)
            .borderRadius(25)
            .margin({ bottom: 40 })
            .onClick(() => {
              this.saveData();
            })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)

        if (this.showJobTypeSheet) {
          this.SheetOverlay()
          this.JobTypeSheetContent()
        }

        if (this.showCitySheet) {
          this.SheetOverlay()
          this.CitySheetContent()
        }

        if (this.showPositionSheet) {
          this.SheetOverlay()
          this.PositionSheetContent()
        }

        if (this.showSalarySheet) {
          this.SheetOverlay()
          this.SalarySheetContent()
        }

        if (this.showIndustrySheet) {
          this.SheetOverlay()
          this.IndustrySheetContent()
        }
      }
    }
    .title('求职意向')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  SheetOverlay() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        this.closeAllSheets();
      })
  }

  @Builder
  JobTypeRow() {
    Column() {
      Row() {
        Text('求职类型')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.getJobTypeText())
          .fontSize(15)
          .fontColor('#007AFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })

        Image($r('sys.symbol.chevron_right'))
          .width(14)
          .height(14)
          .fillColor('#C7C7CC')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .onClick(() => {
        this.closeAllSheets();
        this.showJobTypeSheet = true;
      })

      Divider()
        .color(AppColors.SEPARATOR)
        .strokeWidth(0.5)
        .margin({ left: 16 })
    }
  }

  @Builder
  CitiesRow() {
    Column() {
      Row() {
        Text('工作城市')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.getCitiesDisplayText())
          .fontSize(15)
          .fontColor(this.getCitiesDisplayText() === '请选择' ? '#999999' : '#007AFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })

        Image($r('sys.symbol.chevron_right'))
          .width(14)
          .height(14)
          .fillColor('#C7C7CC')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .onClick(() => {
        this.closeAllSheets();
        this.prepareCitySheet();
        this.showCitySheet = true;
      })

      Divider()
        .color(AppColors.SEPARATOR)
        .strokeWidth(0.5)
        .margin({ left: 16 })
    }
  }

  @Builder
  PositionRow() {
    Column() {
      Row() {
        Text('期望职位')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.desiredPosition || '请选择')
          .fontSize(15)
          .fontColor(this.desiredPosition ? '#007AFF' : '#999999')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })

        Image($r('sys.symbol.chevron_right'))
          .width(14)
          .height(14)
          .fillColor('#C7C7CC')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .onClick(() => {
        this.closeAllSheets();
        this.editingPosition = this.desiredPosition;
        this.showPositionSheet = true;
      })

      Divider()
        .color(AppColors.SEPARATOR)
        .strokeWidth(0.5)
        .margin({ left: 16 })
    }
  }

  @Builder
  SalaryRow() {
    Column() {
      Row() {
        Text('薪资要求')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.getSalaryDisplayText())
          .fontSize(15)
          .fontColor('#007AFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })

        Image($r('sys.symbol.chevron_right'))
          .width(14)
          .height(14)
          .fillColor('#C7C7CC')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .onClick(() => {
        this.closeAllSheets();
        this.prepareSalarySheet();
        this.showSalarySheet = true;
      })

      Divider()
        .color(AppColors.SEPARATOR)
        .strokeWidth(0.5)
        .margin({ left: 16 })
    }
  }

  @Builder
  IndustryRow() {
    Column() {
      Row() {
        Text('期望行业')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.getIndustryDisplayText())
          .fontSize(15)
          .fontColor(this.getIndustryDisplayText() === '不限' ? '#999999' : '#007AFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })

        Image($r('sys.symbol.chevron_right'))
          .width(14)
          .height(14)
          .fillColor('#C7C7CC')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .onClick(() => {
        this.closeAllSheets();
        this.prepareIndustrySheet();
        this.showIndustrySheet = true;
      })

      Divider()
        .color(AppColors.SEPARATOR)
        .strokeWidth(0.5)
        .margin({ left: 16 })
    }
  }

  @Builder
  JobTypeSheetContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text('选择求职类型')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showJobTypeSheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 16 })

      ForEach(this.getJobTypeOptions(), (item: JobTypeOption) => {
        Row() {
          Text(item.label)
            .fontSize(16)
            .fontColor(this.jobType === item.type ? this.THEME_COLOR : '#333333')
            .fontWeight(this.jobType === item.type ? FontWeight.Medium : FontWeight.Normal)
          Blank()
          if (this.jobType === item.type) {
            Image($r('sys.symbol.checkmark'))
              .width(20)
              .height(20)
              .fillColor(this.THEME_COLOR)
          }
        }
        .width('100%')
        .height(54)
        .padding({ left: 20, right: 20 })
        .backgroundColor(this.jobType === item.type ? '#F0F7FF' : '#FFFFFF')
        .borderRadius(8)
        .margin({ left: 16, right: 16, bottom: 8 })
        .onClick(() => {
          this.jobType = item.type;
          this.showJobTypeSheet = false;
        })
      })
      
      Column().height(20)
    }
    .width('100%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '55%' })
  }

  @Builder
  CitySheetContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text('选择工作城市')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Text(`${this.pendingWorkCities.length}/9`)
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

      // 自定义城市输入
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
          .enabled(this.customCityInput.trim().length > 0 && this.pendingWorkCities.length < 9)
          .onClick(() => {
            const city = this.customCityInput.trim();
            if (city && !this.pendingWorkCities.includes(city) && this.pendingWorkCities.length < 9) {
              const newCities = this.pendingWorkCities.slice();
              newCities.push(city);
              this.pendingWorkCities = newCities;
              this.customCityInput = '';
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })

      // 已选城市标签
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
                } else if (this.pendingWorkCities.length < 9) {
                  const newCities = this.pendingWorkCities.slice();
                  newCities.push(city);
                  this.pendingWorkCities = newCities;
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
          this.confirmCities();
        })
    }
    .width('100%')
    .height('75%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '25%' })
  }

  @Builder
  PositionSheetContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text('输入期望职位')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showPositionSheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 20 })

      TextInput({ text: this.editingPosition, placeholder: '如：Java开发工程师' })
        .width('90%')
        .height(50)
        .fontSize(16)
        .backgroundColor('#F8F8F8')
        .borderRadius(12)
        .padding({ left: 16, right: 16 })
        .onChange((value: string) => {
          this.editingPosition = value;
        })

      Button('确定')
        .width('90%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.THEME_COLOR)
        .borderRadius(25)
        .margin({ top: 24, bottom: 34 })
        .onClick(() => {
          this.desiredPosition = this.editingPosition;
          this.showPositionSheet = false;
        })
    }
    .width('100%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '35%' })
  }

  @Builder
  SalarySheetContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text('选择薪资要求')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showSalarySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 16 })

      // 自定义薪资输入
      Row() {
        TextInput({ placeholder: '自定义薪资（如：20-30K）', text: this.customSalaryInput })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor('#F8F8F8')
          .borderRadius(10)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.customSalaryInput = value;
          })

        Button('确定')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(10)
          .margin({ left: 10 })
          .padding({ left: 20, right: 20 })
          .onClick(() => {
            this.customSalary = this.customSalaryInput.trim();
            if (this.customSalary) {
              this.salaryRange = new SalaryRange(0, 0);
            }
            this.showSalarySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })

      Text('常用薪资范围')
        .fontSize(13)
        .fontColor(AppColors.TEXT_SECONDARY)
        .width('100%')
        .padding({ left: 20, bottom: 10 })

      Scroll() {
        Column() {
          ForEach(PRESET_SALARY_RANGES, (range: SalaryRange) => {
            Row() {
              Text(range.min === 0 && range.max === 0 ? '面议' : `${range.min}-${range.max}K`)
                .fontSize(16)
                .fontColor(!this.customSalary && 
                          this.salaryRange.min === range.min && 
                          this.salaryRange.max === range.max ? this.THEME_COLOR : '#333333')
                .fontWeight(!this.customSalary && 
                           this.salaryRange.min === range.min && 
                           this.salaryRange.max === range.max ? FontWeight.Medium : FontWeight.Normal)
              Blank()
              if (!this.customSalary && 
                  this.salaryRange.min === range.min && 
                  this.salaryRange.max === range.max) {
                Image($r('sys.symbol.checkmark'))
                  .width(20)
                  .height(20)
                  .fillColor(this.THEME_COLOR)
              }
            }
            .width('100%')
            .height(54)
            .padding({ left: 20, right: 20 })
            .backgroundColor(!this.customSalary && 
                            this.salaryRange.min === range.min && 
                            this.salaryRange.max === range.max ? '#F0F7FF' : '#FFFFFF')
            .borderRadius(8)
            .margin({ left: 16, right: 16, bottom: 8 })
            .onClick(() => {
              this.salaryRange = new SalaryRange(range.min, range.max);
              this.customSalary = '';
              this.customSalaryInput = '';
              this.showSalarySheet = false;
            })
          })
        }
      }
      .layoutWeight(1)
      
      Column().height(20)
    }
    .width('100%')
    .height('70%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '30%' })
  }

  @Builder
  IndustrySheetContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text('选择期望行业')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Text(`${this.pendingIndustries.length}/5`)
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

      // 自定义行业输入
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
          .enabled(this.customIndustryInput.trim().length > 0 && this.pendingIndustries.length < 5)
          .onClick(() => {
            const industry = this.customIndustryInput.trim();
            if (industry && !this.pendingIndustries.includes(industry) && this.pendingIndustries.length < 5) {
              const newIndustries = this.pendingIndustries.slice();
              newIndustries.push(industry);
              this.pendingIndustries = newIndustries;
              this.customIndustryInput = '';
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })

      // 已选行业标签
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
          ForEach(PRESET_INDUSTRIES, (industry: string) => {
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
                } else if (this.pendingIndustries.length < 5) {
                  const newIndustries = this.pendingIndustries.slice();
                  newIndustries.push(industry);
                  this.pendingIndustries = newIndustries;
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
          this.confirmIndustries();
        })
    }
    .width('100%')
    .height('75%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '25%' })
  }
}
