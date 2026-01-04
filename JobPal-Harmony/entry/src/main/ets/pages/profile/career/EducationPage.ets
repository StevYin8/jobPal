import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile, Education, DEGREE_OPTIONS, DegreeOption } from '../../../models/CareerProfile';

@Entry
@Component
struct EducationPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State educations: Education[] = [];
  @State showAddSheet: boolean = false;
  @State editingEducation: Education = new Education();
  @State isEditing: boolean = false;
  @State isSaving: boolean = false;
  @State showStartDatePicker: boolean = false;
  @State showEndDatePicker: boolean = false;
  @State tempYear: number = new Date().getFullYear();
  @State tempMonth: number = new Date().getMonth() + 1;

  private profile: CareerProfile = new CareerProfile();

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadData();
  }

  async loadData(): Promise<void> {
    const saved = await dataManager.getCareerProfile();
    if (saved) {
      this.profile = saved;
      this.educations = saved.educations.slice();
    }
  }

  async saveData(): Promise<void> {
    this.isSaving = true;
    this.profile.educations = this.educations.slice();
    this.profile.calculateCompleteness();
    await dataManager.setCareerProfile(this.profile);
    this.isSaving = false;
  }

  addEducation(): void {
    if (!this.editingEducation.school.trim()) return;
    const newEducations = this.educations.slice();
    if (this.isEditing) {
      const idx = newEducations.findIndex(e => e.id === this.editingEducation.id);
      if (idx >= 0) {
        newEducations[idx] = this.editingEducation;
      }
    } else {
      newEducations.unshift(this.editingEducation);
    }
    this.educations = newEducations;
    this.showAddSheet = false;
    this.saveData();
  }

  deleteEducation(id: string): void {
    this.educations = this.educations.filter(e => e.id !== id);
    this.saveData();
  }

  openAddSheet(education?: Education): void {
    if (education) {
      this.editingEducation = education;
      this.isEditing = true;
      // 解析已有日期
      if (education.startDate) {
        const parts = education.startDate.split('-');
        if (parts.length >= 2) {
          this.tempYear = parseInt(parts[0]);
          this.tempMonth = parseInt(parts[1]);
        }
      }
    } else {
      this.editingEducation = new Education();
      this.isEditing = false;
      this.tempYear = new Date().getFullYear();
      this.tempMonth = new Date().getMonth() + 1;
    }
    this.showAddSheet = true;
  }

  openStartDatePicker(): void {
    if (this.editingEducation.startDate) {
      const parts = this.editingEducation.startDate.split('-');
      if (parts.length >= 2) {
        this.tempYear = parseInt(parts[0]);
        this.tempMonth = parseInt(parts[1]);
      }
    } else {
      this.tempYear = new Date().getFullYear();
      this.tempMonth = new Date().getMonth() + 1;
    }
    this.showStartDatePicker = true;
  }

  openEndDatePicker(): void {
    if (this.editingEducation.endDate) {
      const parts = this.editingEducation.endDate.split('-');
      if (parts.length >= 2) {
        this.tempYear = parseInt(parts[0]);
        this.tempMonth = parseInt(parts[1]);
      }
    } else {
      this.tempYear = new Date().getFullYear();
      this.tempMonth = new Date().getMonth() + 1;
    }
    this.showEndDatePicker = true;
  }

  confirmStartDate(): void {
    this.editingEducation.startDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
    this.showStartDatePicker = false;
  }

  confirmEndDate(): void {
    this.editingEducation.endDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
    this.showEndDatePicker = false;
  }

  formatDateDisplay(dateStr: string): string {
    if (!dateStr) return '';
    const parts = dateStr.split('-');
    if (parts.length >= 2) {
      return `${parts[0]}年${parseInt(parts[1])}月`;
    }
    return dateStr;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          if (this.educations.length === 0) {
            // 空状态
            Column() {
              Text('🎓')
                .fontSize(60)

              Text('暂无教育经历')
                .fontSize(18)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 16 })

              Text('添加你的教育背景')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 8 })

              Button('添加教育经历')
                .height(44)
                .fontSize(15)
                .fontColor('#FFFFFF')
                .backgroundColor(AppColors.PRIMARY)
                .borderRadius(22)
                .padding({ left: 24, right: 24 })
                .margin({ top: 24 })
                .onClick(() => {
                  this.openAddSheet();
                })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            // 教育经历列表
            List({ space: 12 }) {
              ForEach(this.educations, (edu: Education) => {
                ListItem() {
                  this.EducationCard(edu)
                }
              })
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ left: 16, right: 16, top: 16 })

            // 添加按钮
            Button('添加教育经历')
              .width('90%')
              .height(50)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(AppColors.PRIMARY)
              .borderRadius(25)
              .margin({ bottom: 40 })
              .onClick(() => {
                this.openAddSheet();
              })
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

        // 添加/编辑弹窗
        if (this.showAddSheet) {
          this.AddSheetOverlay()
          this.AddSheetContent()
        }

        // 开始时间选择器
        if (this.showStartDatePicker) {
          this.DatePickerOverlay(() => { this.showStartDatePicker = false; })
          this.DatePickerContent('选择开始时间', () => { this.confirmStartDate(); })
        }

        // 结束时间选择器
        if (this.showEndDatePicker) {
          this.DatePickerOverlay(() => { this.showEndDatePicker = false; })
          this.DatePickerContent('选择结束时间', () => { this.confirmEndDate(); })
        }
      }
    }
    .title('教育经历')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  EducationCard(edu: Education) {
    Column() {
      Row() {
        Column() {
          Text(edu.school)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)

          Row() {
            if (edu.major) {
              Text(edu.major)
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
            }
            if (edu.degree) {
              Text(` · ${edu.getDegreeText()}`)
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
            }
          }
          .margin({ top: 4 })

          Text(edu.getDateRangeText())
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 操作按钮
        Row({ space: 12 }) {
          Image($r('sys.symbol.square_and_pencil'))
            .width(20)
            .height(20)
            .fillColor(AppColors.PRIMARY)
            .onClick(() => {
              this.openAddSheet(edu);
            })

          Image($r('sys.symbol.trash'))
            .width(20)
            .height(20)
            .fillColor('#FF3B30')
            .onClick(() => {
              this.deleteEducation(edu.id);
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
  }

  @Builder
  AddSheetOverlay() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        this.showAddSheet = false;
      })
  }

  @Builder
  AddSheetContent() {
    Column() {
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Row() {
        Text(this.isEditing ? '编辑教育经历' : '添加教育经历')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)

        Blank()

        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showAddSheet = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 16 })

      Scroll() {
        Column() {
          // 学校名称
          this.FormInput('学校名称', '请输入学校名称', this.editingEducation.school, (value: string) => {
            this.editingEducation.school = value;
          })

          // 专业
          this.FormInput('专业', '请输入专业', this.editingEducation.major, (value: string) => {
            this.editingEducation.major = value;
          })

          // 学历
          Column() {
            Text('学历')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ bottom: 8 })
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(DEGREE_OPTIONS, (option: DegreeOption) => {
                Text(option.label)
                  .fontSize(14)
                  .fontColor(this.editingEducation.degree === option.value ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
                  .backgroundColor(this.editingEducation.degree === option.value ? AppColors.PRIMARY : AppColors.BACKGROUND_TERTIARY)
                  .borderRadius(18)
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.editingEducation.degree = option.value;
                  })
              })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ bottom: 16 })

          // 时间
          Row() {
            Column() {
              Text('开始时间')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              Row() {
                Text(this.editingEducation.startDate ? this.formatDateDisplay(this.editingEducation.startDate) : '请选择')
                  .fontSize(15)
                  .fontColor(this.editingEducation.startDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
                  .layoutWeight(1)

                Image($r('sys.symbol.calendar'))
                  .width(18)
                  .height(18)
                  .fillColor(AppColors.TEXT_TERTIARY)
              }
              .width('100%')
              .height(44)
              .padding({ left: 12, right: 12 })
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(10)
              .onClick(() => {
                this.openStartDatePicker();
              })
            }
            .layoutWeight(1)

            Column().width(16)

            Column() {
              Text('结束时间')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              Row() {
                Text(this.editingEducation.isCurrent ? '至今' :
                  (this.editingEducation.endDate ? this.formatDateDisplay(this.editingEducation.endDate) : '请选择'))
                  .fontSize(15)
                  .fontColor(this.editingEducation.isCurrent || this.editingEducation.endDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
                  .layoutWeight(1)

                Image($r('sys.symbol.calendar'))
                  .width(18)
                  .height(18)
                  .fillColor(AppColors.TEXT_TERTIARY)
              }
              .width('100%')
              .height(44)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.editingEducation.isCurrent ? '#F5F5F5' : AppColors.BACKGROUND_TERTIARY)
              .borderRadius(10)
              .enabled(!this.editingEducation.isCurrent)
              .onClick(() => {
                if (!this.editingEducation.isCurrent) {
                  this.openEndDatePicker();
                }
              })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ bottom: 12 })

          // 在读
          Row() {
            Checkbox()
              .select(this.editingEducation.isCurrent)
              .selectedColor(AppColors.PRIMARY)
              .onChange((value: boolean) => {
                this.editingEducation.isCurrent = value;
              })

            Text('目前在读')
              .fontSize(14)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ left: 8 })
          }
          .width('100%')
          .margin({ bottom: 16 })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)

      Button('保存')
        .width('90%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(25)
        .margin({ bottom: 34 })
        .enabled(this.editingEducation.school.trim().length > 0)
        .onClick(() => {
          this.addEducation();
        })
    }
    .width('100%')
    .height('80%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '20%' })
  }

  @Builder
  FormInput(label: string, placeholder: string, value: string, onChange: (value: string) => void) {
    Column() {
      Text(label)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ bottom: 8 })
        .width('100%')

      TextInput({ text: value, placeholder: placeholder })
        .width('100%')
        .height(44)
        .fontSize(15)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(10)
        .padding({ left: 12, right: 12 })
        .onChange(onChange)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 16 })
  }

  @Builder
  DatePickerOverlay(onClose: () => void) {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        onClose();
      })
  }

  @Builder
  DatePickerContent(title: string, onConfirm: () => void) {
    Column() {
      // 标题栏
      Row() {
        Text('取消')
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .onClick(() => {
            this.showStartDatePicker = false;
            this.showEndDatePicker = false;
          })

        Text(title)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Text('确定')
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .fontWeight(FontWeight.Medium)
          .onClick(() => {
            onConfirm();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 16 })
      .borderWidth({ bottom: 0.5 })
      .borderColor('#E0E0E0')

      // 年月选择器
      Row() {
        // 年份选择
        Column() {
          Text('年')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 8 })

          List() {
            ForEach(this.getYearList(), (year: number) => {
              ListItem() {
                Text(`${year}`)
                  .fontSize(this.tempYear === year ? 18 : 16)
                  .fontColor(this.tempYear === year ? AppColors.PRIMARY : AppColors.TEXT_PRIMARY)
                  .fontWeight(this.tempYear === year ? FontWeight.Medium : FontWeight.Normal)
                  .width('100%')
                  .height(44)
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.tempYear === year ? '#F0F7FF' : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => {
                    this.tempYear = year;
                  })
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
        .layoutWeight(1)
        .height('100%')

        // 月份选择
        Column() {
          Text('月')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 8 })

          List() {
            ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], (month: number) => {
              ListItem() {
                Text(`${month}月`)
                  .fontSize(this.tempMonth === month ? 18 : 16)
                  .fontColor(this.tempMonth === month ? AppColors.PRIMARY : AppColors.TEXT_PRIMARY)
                  .fontWeight(this.tempMonth === month ? FontWeight.Medium : FontWeight.Normal)
                  .width('100%')
                  .height(44)
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.tempMonth === month ? '#F0F7FF' : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => {
                    this.tempMonth = month;
                  })
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 20, right: 20, top: 16 })
    }
    .width('100%')
    .height('45%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '55%' })
  }

  getYearList(): number[] {
    const currentYear = new Date().getFullYear();
    const years: number[] = [];
    for (let i = currentYear + 5; i >= 1970; i--) {
      years.push(i);
    }
    return years;
  }
}
