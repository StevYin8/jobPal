import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile, Experience } from '../../../models/CareerProfile';

@Entry
@Component
struct ExperiencePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State experiences: Experience[] = [];
  @State showAddSheet: boolean = false;
  @State editingExperience: Experience = new Experience();
  @State isEditing: boolean = false;
  @State isSaving: boolean = false;
  @State achievementInput: string = '';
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
      this.experiences = saved.experiences.slice();
    }
  }

  async saveData(): Promise<void> {
    this.isSaving = true;
    this.profile.experiences = this.experiences.slice();
    this.profile.calculateCompleteness();
    await dataManager.setCareerProfile(this.profile);
    this.isSaving = false;
  }


  addExperience(): void {
    if (!this.editingExperience.company.trim()) return;
    const newExperiences = this.experiences.slice();
    if (this.isEditing) {
      const idx = newExperiences.findIndex(e => e.id === this.editingExperience.id);
      if (idx >= 0) {
        newExperiences[idx] = this.editingExperience;
      }
    } else {
      newExperiences.unshift(this.editingExperience);
    }
    this.experiences = newExperiences;
    this.showAddSheet = false;
    this.saveData();
  }

  deleteExperience(id: string): void {
    this.experiences = this.experiences.filter(e => e.id !== id);
    this.saveData();
  }

  openAddSheet(experience?: Experience): void {
    if (experience) {
      this.editingExperience = experience;
      this.isEditing = true;
      if (experience.startDate) {
        const parts = experience.startDate.split('-');
        if (parts.length >= 2) {
          this.tempYear = parseInt(parts[0]);
          this.tempMonth = parseInt(parts[1]);
        }
      }
    } else {
      this.editingExperience = new Experience();
      this.isEditing = false;
      this.tempYear = new Date().getFullYear();
      this.tempMonth = new Date().getMonth() + 1;
    }
    this.achievementInput = '';
    this.showAddSheet = true;
  }

  openStartDatePicker(): void {
    if (this.editingExperience.startDate) {
      const parts = this.editingExperience.startDate.split('-');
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
    if (this.editingExperience.endDate) {
      const parts = this.editingExperience.endDate.split('-');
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
    this.editingExperience.startDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
    this.showStartDatePicker = false;
  }

  confirmEndDate(): void {
    this.editingExperience.endDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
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

  addAchievement(): void {
    if (!this.achievementInput.trim()) return;
    const newAchievements = this.editingExperience.achievements.slice();
    newAchievements.push(this.achievementInput.trim());
    this.editingExperience.achievements = newAchievements;
    this.achievementInput = '';
  }

  removeAchievement(index: number): void {
    const newAchievements = this.editingExperience.achievements.slice();
    newAchievements.splice(index, 1);
    this.editingExperience.achievements = newAchievements;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          if (this.experiences.length === 0) {
            Column() {
              Text('💼')
                .fontSize(60)
              Text('暂无工作经历')
                .fontSize(18)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 16 })
              Text('添加你的工作经验')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 8 })
              Button('添加工作经历')
                .height(44)
                .fontSize(15)
                .fontColor('#FFFFFF')
                .backgroundColor(AppColors.PRIMARY)
                .borderRadius(22)
                .padding({ left: 24, right: 24 })
                .margin({ top: 24 })
                .onClick(() => { this.openAddSheet(); })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            List({ space: 12 }) {
              ForEach(this.experiences, (exp: Experience) => {
                ListItem() { this.ExperienceCard(exp) }
              })
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ left: 16, right: 16, top: 16 })

            Button('添加工作经历')
              .width('90%')
              .height(50)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(AppColors.PRIMARY)
              .borderRadius(25)
              .margin({ bottom: 40 })
              .onClick(() => { this.openAddSheet(); })
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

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
    .title('工作经历')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }


  @Builder
  ExperienceCard(exp: Experience) {
    Column() {
      Row() {
        Column() {
          Text(exp.company)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
          Text(exp.position)
            .fontSize(15)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
          Text(exp.getDateRangeText())
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row({ space: 12 }) {
          Image($r('sys.symbol.square_and_pencil'))
            .width(20)
            .height(20)
            .fillColor(AppColors.PRIMARY)
            .onClick(() => { this.openAddSheet(exp); })
          Image($r('sys.symbol.trash'))
            .width(20)
            .height(20)
            .fillColor('#FF3B30')
            .onClick(() => { this.deleteExperience(exp.id); })
        }
      }
      .width('100%')

      if (exp.description) {
        Text(exp.description)
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 12 })
          .width('100%')
      }

      if (exp.achievements.length > 0) {
        Column() {
          ForEach(exp.achievements, (achievement: string) => {
            Row() {
              Text('•')
                .fontSize(14)
                .fontColor(AppColors.PRIMARY)
                .margin({ right: 8 })
              Text(achievement)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 4 })
          })
        }
        .width('100%')
        .margin({ top: 12 })
      }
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
      .onClick(() => { this.showAddSheet = false; })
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
        Text(this.isEditing ? '编辑工作经历' : '添加工作经历')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => { this.showAddSheet = false; })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 16 })

      Scroll() {
        Column() {
          this.FormInput('公司名称', '请输入公司名称', this.editingExperience.company, (v: string) => {
            this.editingExperience.company = v;
          })
          this.FormInput('职位', '请输入职位', this.editingExperience.position, (v: string) => {
            this.editingExperience.position = v;
          })

          Row() {
            Column() {
              Text('开始时间')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              Row() {
                Text(this.editingExperience.startDate ? this.formatDateDisplay(this.editingExperience.startDate) : '请选择')
                  .fontSize(15)
                  .fontColor(this.editingExperience.startDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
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
                Text(this.editingExperience.isCurrent ? '至今' :
                  (this.editingExperience.endDate ? this.formatDateDisplay(this.editingExperience.endDate) : '请选择'))
                  .fontSize(15)
                  .fontColor(this.editingExperience.isCurrent || this.editingExperience.endDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
                  .layoutWeight(1)

                Image($r('sys.symbol.calendar'))
                  .width(18)
                  .height(18)
                  .fillColor(AppColors.TEXT_TERTIARY)
              }
              .width('100%')
              .height(44)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.editingExperience.isCurrent ? '#F5F5F5' : AppColors.BACKGROUND_TERTIARY)
              .borderRadius(10)
              .enabled(!this.editingExperience.isCurrent)
              .onClick(() => {
                if (!this.editingExperience.isCurrent) {
                  this.openEndDatePicker();
                }
              })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ bottom: 12 })

          Row() {
            Checkbox().select(this.editingExperience.isCurrent).selectedColor(AppColors.PRIMARY)
              .onChange((v: boolean) => { this.editingExperience.isCurrent = v; })
            Text('目前在职').fontSize(14).fontColor(AppColors.TEXT_PRIMARY).margin({ left: 8 })
          }.width('100%').margin({ bottom: 16 })

          Column() {
            Text('工作描述').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
            TextArea({ text: this.editingExperience.description, placeholder: '描述你的工作内容...' })
              .width('100%').height(80).fontSize(15)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10)
              .onChange((v: string) => { this.editingExperience.description = v; })
          }.width('100%').margin({ bottom: 16 })

          Column() {
            Text('主要成就').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
            Row() {
              TextInput({ text: this.achievementInput, placeholder: '添加一项成就' })
                .layoutWeight(1).height(44).fontSize(15)
                .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10)
                .onChange((v: string) => { this.achievementInput = v; })
              Button('添加').height(44).fontSize(15).fontColor('#FFFFFF')
                .backgroundColor(AppColors.PRIMARY).borderRadius(10).margin({ left: 10 })
                .enabled(this.achievementInput.trim().length > 0)
                .onClick(() => { this.addAchievement(); })
            }.width('100%')
            if (this.editingExperience.achievements.length > 0) {
              Column() {
                ForEach(this.editingExperience.achievements, (item: string, index: number) => {
                  Row() {
                    Text(`• ${item}`).fontSize(14).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
                    Image($r('sys.symbol.xmark')).width(14).height(14).fillColor(AppColors.TEXT_TERTIARY)
                      .onClick(() => { this.removeAchievement(index); })
                  }.width('100%').padding({ top: 8, bottom: 8 })
                })
              }.width('100%').margin({ top: 8 })
            }
          }.width('100%')
        }.width('100%').padding({ left: 20, right: 20 })
      }.layoutWeight(1)

      Button('保存').width('90%').height(50).fontSize(16).fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY).borderRadius(25).margin({ bottom: 34 })
        .enabled(this.editingExperience.company.trim().length > 0)
        .onClick(() => { this.addExperience(); })
    }
    .width('100%').height('85%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '15%' })
  }

  @Builder
  FormInput(label: string, placeholder: string, value: string, onChange: (v: string) => void) {
    Column() {
      Text(label).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
      TextInput({ text: value, placeholder: placeholder })
        .width('100%').height(44).fontSize(15)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10)
        .padding({ left: 12, right: 12 }).onChange(onChange)
    }.width('100%').alignItems(HorizontalAlign.Start).margin({ bottom: 16 })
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

      Row() {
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
