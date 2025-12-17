import { router } from '@kit.ArkUI';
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
  @State intention: JobIntention = new JobIntention();
  @State showJobTypeSheet: boolean = false;
  @State showCitySheet: boolean = false;
  @State showPositionSheet: boolean = false;
  @State showSalarySheet: boolean = false;
  @State showIndustrySheet: boolean = false;
  @State editingPosition: string = '';
  @State customCityInput: string = '';
  @State customSalaryInput: string = '';
  @State customIndustryInput: string = '';
  private readonly THEME_COLOR: string = '#007AFF';

  aboutToAppear(): void {
    this.loadData();
  }

  // ArkUI 对 class 内部字段变更不一定触发刷新，这里通过重新赋值一个新对象强制刷新
  rebuildIntention(): void {
    const src = this.intention;
    const next = new JobIntention();
    next.id = src.id;
    next.jobType = src.jobType;
    next.workCities = src.workCities.slice();
    next.position = src.position;
    next.positionTags = src.positionTags.slice();
    next.salaryRange = new SalaryRange(src.salaryRange.min, src.salaryRange.max);
    next.customSalary = src.customSalary;
    next.industry = src.industry;
    next.customIndustry = src.customIndustry;
    next.createdAt = src.createdAt;
    next.updatedAt = src.updatedAt;
    this.intention = next;
  }

  loadData(): void {
    const saved = dataManager.jobIntention;
    if (saved) {
      this.intention.id = saved.id;
      this.intention.jobType = saved.jobType;
      this.intention.workCities = saved.workCities.slice();
      this.intention.position = saved.position;
      this.intention.positionTags = saved.positionTags.slice();
      this.intention.salaryRange = new SalaryRange(saved.salaryRange.min, saved.salaryRange.max);
      this.intention.customSalary = saved.customSalary || '';
      this.intention.industry = saved.industry;
      this.intention.customIndustry = saved.customIndustry || '';
      this.intention.createdAt = saved.createdAt;
      this.intention.updatedAt = saved.updatedAt;
    }
    this.editingPosition = this.intention.position;
    this.customSalaryInput = this.intention.customSalary;
    this.customIndustryInput = this.intention.customIndustry;
    this.rebuildIntention();
  }

  async saveData(): Promise<void> {
    await dataManager.setJobIntention(this.intention);
    // 同步到后端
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

  getCitiesDisplayText(): string {
    if (this.intention.workCities.length === 0) {
      return '请选择';
    }
    if (this.intention.workCities.length <= 2) {
      return this.intention.workCities.join('、');
    }
    return this.intention.workCities.slice(0, 2).join('、') + `等${this.intention.workCities.length}个`;
  }

  getSalaryDisplayText(): string {
    if (this.intention.customSalary) {
      return this.intention.customSalary;
    }
    return this.intention.getSalaryText();
  }

  getIndustryDisplayText(): string {
    if (this.intention.customIndustry) {
      return this.intention.customIndustry;
    }
    return this.intention.industry || '不限';
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          Scroll() {
            Column() {
              Text('完善期望获得求职机会')
                .fontSize(14)
                .fontColor('#666666')
                .width('100%')
                .padding({ left: 16, top: 16, bottom: 8 })

              this.SettingRow('求职类型', this.intention.getJobTypeText(), true, () => {
                this.closeAllSheets();
                this.showJobTypeSheet = true;
              })

              this.SettingRow('工作城市', this.getCitiesDisplayText(), false, () => {
                this.closeAllSheets();
                this.showCitySheet = true;
              })

              this.SettingRow('期望职位', this.intention.position || '请选择', false, () => {
                this.closeAllSheets();
                this.editingPosition = this.intention.position;
                this.showPositionSheet = true;
              })

              this.SettingRow('薪资要求', this.getSalaryDisplayText(), false, () => {
                this.closeAllSheets();
                this.customSalaryInput = this.intention.customSalary;
                this.showSalarySheet = true;
              })

              this.SettingRow('期望行业', this.getIndustryDisplayText(), false, () => {
                this.closeAllSheets();
                this.customIndustryInput = this.intention.customIndustry;
                this.showIndustrySheet = true;
              })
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
        .backgroundColor('#F7F7F7')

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
      .backgroundColor('#00000060')
      .onClick(() => {
        this.closeAllSheets();
      })
  }

  @Builder
  SettingRow(title: string, value: string, showTag: boolean, onClick: () => void) {
    Row() {
      Text(title)
        .fontSize(15)
        .fontColor('#333333')

      Blank()

      if (showTag && this.intention.jobType === JobType.FULL_TIME) {
        Text('全职')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(4)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      } else {
        Text(value)
          .fontSize(15)
          .fontColor(value.includes('请选择') || value.includes('未设置') ? '#999999' : '#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 200 })
      }

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
        .margin({ left: 8 })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .backgroundColor('#FFFFFF')
    .onClick(onClick)
  }

  @Builder
  JobTypeSheetContent() {
    Column() {
      Row() {
        Text('选择求职类型')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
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
      .padding({ left: 20, right: 20, top: 20, bottom: 16 })

      ForEach(this.getJobTypeOptions(), (item: JobTypeOption) => {
        Row() {
          Text(item.label)
            .fontSize(16)
            .fontColor('#333333')
          Blank()
          if (this.intention.jobType === item.type) {
            Image($r('sys.symbol.checkmark'))
              .width(20)
              .height(20)
              .fillColor(this.THEME_COLOR)
          }
        }
        .width('100%')
        .height(54)
        .padding({ left: 20, right: 20 })
        .backgroundColor(this.intention.jobType === item.type ? '#F0F7FF' : '#FFFFFF')
        .onClick(() => {
          this.intention.jobType = item.type;
          this.rebuildIntention();
          this.showJobTypeSheet = false;
        })
      })

      Column().height(34)
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 20, topRight: 20 })
    .position({ x: 0, y: '55%' })
  }

  @Builder
  CitySheetContent() {
    Column() {
      Row() {
        Text('选择工作城市')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
        Blank()
        Text(`${this.intention.workCities.length}/9`)
          .fontSize(14)
          .fontColor('#999999')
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
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })

      // 自定义城市输入
      Row() {
        TextInput({ placeholder: '输入其他城市', text: this.customCityInput })
          .layoutWeight(1)
          .height(40)
          .fontSize(15)
          .backgroundColor('#F5F5F5')
          .borderRadius(8)
          .onChange((value: string) => {
            this.customCityInput = value;
          })

        Button('添加')
          .height(40)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(8)
          .margin({ left: 8 })
          .enabled(this.customCityInput.trim().length > 0 && this.intention.workCities.length < 9)
          .onClick(() => {
            const city = this.customCityInput.trim();
            if (city && !this.intention.workCities.includes(city) && this.intention.workCities.length < 9) {
              const newCities = this.intention.workCities.slice();
              newCities.push(city);
              this.intention.workCities = newCities;
              this.customCityInput = '';
              this.rebuildIntention();
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 12 })

      // 已选城市标签
      if (this.intention.workCities.length > 0) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.intention.workCities, (city: string) => {
              Row() {
                Text(city)
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                Image($r('sys.symbol.xmark'))
                  .width(12)
                  .height(12)
                  .fillColor('#FFFFFF')
                  .margin({ left: 4 })
              }
              .backgroundColor(this.THEME_COLOR)
              .borderRadius(16)
              .padding({ left: 12, right: 10, top: 6, bottom: 6 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.intention.workCities = this.intention.workCities.filter(c => c !== city);
                this.rebuildIntention();
              })
            })
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
        }
        .height(50)
        .margin({ bottom: 8 })
      }

      Text('热门城市')
        .fontSize(14)
        .fontColor('#999999')
        .width('100%')
        .padding({ left: 20, bottom: 8 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(PRESET_CITIES, (city: string) => {
            Text(city)
              .fontSize(14)
              .fontColor(this.intention.workCities.includes(city) ? '#FFFFFF' : '#333333')
              .backgroundColor(this.intention.workCities.includes(city) ? this.THEME_COLOR : '#F5F5F5')
              .borderRadius(16)
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                if (this.intention.workCities.includes(city)) {
                  this.intention.workCities = this.intention.workCities.filter(c => c !== city);
                } else if (this.intention.workCities.length < 9) {
                  const newCities = this.intention.workCities.slice();
                  newCities.push(city);
                  this.intention.workCities = newCities;
                }
                this.rebuildIntention();
              })
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Button('确定')
        .width('90%')
        .height(48)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor(this.THEME_COLOR)
        .borderRadius(24)
        .margin({ top: 12, bottom: 34 })
        .onClick(() => {
          this.showCitySheet = false;
          this.rebuildIntention();
        })
    }
    .width('100%')
    .height('70%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 20, topRight: 20 })
    .position({ x: 0, y: '30%' })
  }

  @Builder
  PositionSheetContent() {
    Column() {
      Row() {
        Text('输入期望职位')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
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
      .padding({ left: 20, right: 20, top: 20, bottom: 16 })

      TextInput({ text: this.editingPosition, placeholder: '如：Java开发工程师' })
        .width('90%')
        .height(48)
        .fontSize(16)
        .backgroundColor('#F5F5F5')
        .borderRadius(12)
        .onChange((value: string) => {
          this.editingPosition = value;
        })

      Button('确定')
        .width('90%')
        .height(48)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor(this.THEME_COLOR)
        .borderRadius(24)
        .margin({ top: 20, bottom: 34 })
        .onClick(() => {
          this.intention.position = this.editingPosition;
          this.rebuildIntention();
          this.showPositionSheet = false;
        })
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 20, topRight: 20 })
    .position({ x: 0, y: '60%' })
  }

  @Builder
  SalarySheetContent() {
    Column() {
      Row() {
        Text('选择薪资要求')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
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
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })

      // 自定义薪资输入
      Row() {
        TextInput({ placeholder: '自定义薪资（如：20-30K）', text: this.customSalaryInput })
          .layoutWeight(1)
          .height(40)
          .fontSize(15)
          .backgroundColor('#F5F5F5')
          .borderRadius(8)
          .onChange((value: string) => {
            this.customSalaryInput = value;
          })

        Button('确定')
          .height(40)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(8)
          .margin({ left: 8 })
          .onClick(() => {
            this.intention.customSalary = this.customSalaryInput.trim();
            if (this.intention.customSalary) {
              this.intention.salaryRange = new SalaryRange(0, 0);
            }
            this.rebuildIntention();
            this.showSalarySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 12 })

      Text('常用薪资范围')
        .fontSize(14)
        .fontColor('#999999')
        .width('100%')
        .padding({ left: 20, bottom: 8 })

      Scroll() {
        Column() {
          ForEach(PRESET_SALARY_RANGES, (range: SalaryRange) => {
            Row() {
              Text(range.min === 0 && range.max === 0 ? '面议' : `${range.min}-${range.max}K`)
                .fontSize(16)
                .fontColor('#333333')
              Blank()
              if (!this.intention.customSalary && 
                  this.intention.salaryRange.min === range.min && 
                  this.intention.salaryRange.max === range.max) {
                Image($r('sys.symbol.checkmark'))
                  .width(20)
                  .height(20)
                  .fillColor(this.THEME_COLOR)
              }
            }
            .width('100%')
            .height(54)
            .padding({ left: 20, right: 20 })
            .backgroundColor(!this.intention.customSalary && 
                            this.intention.salaryRange.min === range.min && 
                            this.intention.salaryRange.max === range.max ? '#F0F7FF' : '#FFFFFF')
            .onClick(() => {
              this.intention.salaryRange = new SalaryRange(range.min, range.max);
              this.intention.customSalary = '';
              this.customSalaryInput = '';
              this.rebuildIntention();
              this.showSalarySheet = false;
            })
          })
        }
      }
      .layoutWeight(1)

      Column().height(34)
    }
    .width('100%')
    .height('65%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 20, topRight: 20 })
    .position({ x: 0, y: '35%' })
  }

  @Builder
  IndustrySheetContent() {
    Column() {
      Row() {
        Text('选择期望行业')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
        Blank()
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showIndustrySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })

      // 自定义行业输入
      Row() {
        TextInput({ placeholder: '输入其他行业', text: this.customIndustryInput })
          .layoutWeight(1)
          .height(40)
          .fontSize(15)
          .backgroundColor('#F5F5F5')
          .borderRadius(8)
          .onChange((value: string) => {
            this.customIndustryInput = value;
          })

        Button('确定')
          .height(40)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(this.THEME_COLOR)
          .borderRadius(8)
          .margin({ left: 8 })
          .onClick(() => {
            this.intention.customIndustry = this.customIndustryInput.trim();
            if (this.intention.customIndustry) {
              this.intention.industry = '';
            }
            this.rebuildIntention();
            this.showIndustrySheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 12 })

      Text('热门行业')
        .fontSize(14)
        .fontColor('#999999')
        .width('100%')
        .padding({ left: 20, bottom: 8 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(PRESET_INDUSTRIES, (industry: string) => {
            Text(industry)
              .fontSize(14)
              .fontColor(!this.intention.customIndustry && this.intention.industry === industry ? '#FFFFFF' : '#333333')
              .backgroundColor(!this.intention.customIndustry && this.intention.industry === industry ? this.THEME_COLOR : '#F5F5F5')
              .borderRadius(16)
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.intention.industry = industry;
                this.intention.customIndustry = '';
                this.customIndustryInput = '';
                this.rebuildIntention();
                this.showIndustrySheet = false;
              })
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Column().height(34)
    }
    .width('100%')
    .height('65%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 20, topRight: 20 })
    .position({ x: 0, y: '35%' })
  }
}
