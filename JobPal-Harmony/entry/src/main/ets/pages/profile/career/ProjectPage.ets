import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile, Project } from '../../../models/CareerProfile';

@Entry
@Component
struct ProjectPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State projects: Project[] = [];
  @State showAddSheet: boolean = false;
  @State editingProject: Project = new Project();
  @State isEditing: boolean = false;
  @State isSaving: boolean = false;
  @State highlightInput: string = '';
  @State techInput: string = '';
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
      this.projects = saved.projects.slice();
    }
  }

  async saveData(): Promise<void> {
    this.isSaving = true;
    this.profile.projects = this.projects.slice();
    this.profile.calculateCompleteness();
    await dataManager.setCareerProfile(this.profile);
    this.isSaving = false;
  }


  addProject(): void {
    if (!this.editingProject.name.trim()) return;
    const newProjects = this.projects.slice();
    if (this.isEditing) {
      const idx = newProjects.findIndex(p => p.id === this.editingProject.id);
      if (idx >= 0) newProjects[idx] = this.editingProject;
    } else {
      newProjects.unshift(this.editingProject);
    }
    this.projects = newProjects;
    this.showAddSheet = false;
    this.saveData();
  }

  deleteProject(id: string): void {
    this.projects = this.projects.filter(p => p.id !== id);
    this.saveData();
  }

  openAddSheet(project?: Project): void {
    if (project) {
      this.editingProject = project;
      this.isEditing = true;
      if (project.startDate) {
        const parts = project.startDate.split('-');
        if (parts.length >= 2) {
          this.tempYear = parseInt(parts[0]);
          this.tempMonth = parseInt(parts[1]);
        }
      }
    } else {
      this.editingProject = new Project();
      this.isEditing = false;
      this.tempYear = new Date().getFullYear();
      this.tempMonth = new Date().getMonth() + 1;
    }
    this.highlightInput = '';
    this.techInput = '';
    this.showAddSheet = true;
  }

  openStartDatePicker(): void {
    if (this.editingProject.startDate) {
      const parts = this.editingProject.startDate.split('-');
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
    if (this.editingProject.endDate) {
      const parts = this.editingProject.endDate.split('-');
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
    this.editingProject.startDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
    this.showStartDatePicker = false;
  }

  confirmEndDate(): void {
    this.editingProject.endDate = `${this.tempYear}-${this.tempMonth.toString().padStart(2, '0')}`;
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

  addHighlight(): void {
    if (!this.highlightInput.trim()) return;
    const arr = this.editingProject.highlights.slice();
    arr.push(this.highlightInput.trim());
    this.editingProject.highlights = arr;
    this.highlightInput = '';
  }

  removeHighlight(index: number): void {
    const arr = this.editingProject.highlights.slice();
    arr.splice(index, 1);
    this.editingProject.highlights = arr;
  }

  addTech(): void {
    if (!this.techInput.trim()) return;
    const arr = this.editingProject.techStack.slice();
    arr.push(this.techInput.trim());
    this.editingProject.techStack = arr;
    this.techInput = '';
  }

  removeTech(index: number): void {
    const arr = this.editingProject.techStack.slice();
    arr.splice(index, 1);
    this.editingProject.techStack = arr;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          if (this.projects.length === 0) {
            Column() {
              Text('🚀').fontSize(60)
              Text('暂无项目经历').fontSize(18).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 16 })
              Text('添加你参与的项目').fontSize(14).fontColor(AppColors.TEXT_TERTIARY).margin({ top: 8 })
              Button('添加项目经历').height(44).fontSize(15).fontColor('#FFFFFF')
                .backgroundColor(AppColors.PRIMARY).borderRadius(22).padding({ left: 24, right: 24 })
                .margin({ top: 24 }).onClick(() => { this.openAddSheet(); })
            }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
          } else {
            List({ space: 12 }) {
              ForEach(this.projects, (proj: Project) => {
                ListItem() { this.ProjectCard(proj) }
              })
            }.width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 16 })

            Button('添加项目经历').width('90%').height(50).fontSize(16).fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY).borderRadius(25).margin({ bottom: 40 })
              .onClick(() => { this.openAddSheet(); })
          }
        }.width('100%').height('100%').backgroundColor(AppColors.BACKGROUND_SECONDARY)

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
    .title('项目经历')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }


  @Builder
  ProjectCard(proj: Project) {
    Column() {
      Row() {
        Column() {
          Text(proj.name).fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY)
          if (proj.role) {
            Text(proj.role).fontSize(15).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 4 })
          }
          Text(proj.getDateRangeText()).fontSize(13).fontColor(AppColors.TEXT_TERTIARY).margin({ top: 4 })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Row({ space: 12 }) {
          Image($r('sys.symbol.square_and_pencil')).width(20).height(20).fillColor(AppColors.PRIMARY)
            .onClick(() => { this.openAddSheet(proj); })
          Image($r('sys.symbol.trash')).width(20).height(20).fillColor('#FF3B30')
            .onClick(() => { this.deleteProject(proj.id); })
        }
      }.width('100%')

      if (proj.description) {
        Text(proj.description).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 12 }).width('100%')
      }

      if (proj.techStack.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(proj.techStack, (tech: string) => {
            Text(tech).fontSize(12).fontColor(AppColors.PRIMARY)
              .backgroundColor('#E8F4FD').borderRadius(12)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 }).margin({ right: 6, top: 8 })
          })
        }.width('100%')
      }

      if (proj.highlights.length > 0) {
        Column() {
          ForEach(proj.highlights, (item: string) => {
            Row() {
              Text('•').fontSize(14).fontColor(AppColors.PRIMARY).margin({ right: 8 })
              Text(item).fontSize(14).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
            }.width('100%').margin({ top: 4 })
          })
        }.width('100%').margin({ top: 12 })
      }
    }.width('100%').padding(16).backgroundColor(AppColors.BACKGROUND_CARD).borderRadius(12)
  }

  @Builder
  AddSheetOverlay() {
    Column().width('100%').height('100%').backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => { this.showAddSheet = false; })
  }


  @Builder
  AddSheetContent() {
    Column() {
      Column().width(40).height(4).backgroundColor('#E0E0E0').borderRadius(2).margin({ top: 12, bottom: 8 })

      Row() {
        Text(this.isEditing ? '编辑项目经历' : '添加项目经历').fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        Blank()
        Image($r('sys.symbol.xmark_circle_fill')).width(24).height(24).fillColor('#C7C7CC')
          .onClick(() => { this.showAddSheet = false; })
      }.width('100%').padding({ left: 20, right: 20, top: 12, bottom: 16 })

      Scroll() {
        Column() {
          this.FormInput('项目名称', '请输入项目名称', this.editingProject.name, (v: string) => { this.editingProject.name = v; })
          this.FormInput('担任角色', '如：前端负责人', this.editingProject.role, (v: string) => { this.editingProject.role = v; })

          Row() {
            Column() {
              Text('开始时间')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              Row() {
                Text(this.editingProject.startDate ? this.formatDateDisplay(this.editingProject.startDate) : '请选择')
                  .fontSize(15)
                  .fontColor(this.editingProject.startDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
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
                Text(this.editingProject.endDate ? this.formatDateDisplay(this.editingProject.endDate) : '请选择')
                  .fontSize(15)
                  .fontColor(this.editingProject.endDate ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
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
                this.openEndDatePicker();
              })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ bottom: 16 })

          Column() {
            Text('项目描述').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
            TextArea({ text: this.editingProject.description, placeholder: '描述项目内容...' })
              .width('100%').height(80).fontSize(15).backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10)
              .onChange((v: string) => { this.editingProject.description = v; })
          }.width('100%').margin({ bottom: 16 })

          Column() {
            Text('技术栈').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
            Row() {
              TextInput({ text: this.techInput, placeholder: '添加技术' }).layoutWeight(1).height(44).fontSize(15)
                .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10).onChange((v: string) => { this.techInput = v; })
              Button('添加').height(44).fontSize(15).fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY)
                .borderRadius(10).margin({ left: 10 }).enabled(this.techInput.trim().length > 0)
                .onClick(() => { this.addTech(); })
            }.width('100%')
            if (this.editingProject.techStack.length > 0) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.editingProject.techStack, (tech: string, index: number) => {
                  Row() {
                    Text(tech).fontSize(13).fontColor(AppColors.PRIMARY)
                    Image($r('sys.symbol.xmark')).width(12).height(12).fillColor(AppColors.PRIMARY).margin({ left: 4 })
                      .onClick(() => { this.removeTech(index); })
                  }.backgroundColor('#E8F4FD').borderRadius(14).padding({ left: 10, right: 8, top: 5, bottom: 5 }).margin({ right: 6, top: 8 })
                })
              }.width('100%')
            }
          }.width('100%').margin({ bottom: 16 })

          Column() {
            Text('项目亮点').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
            Row() {
              TextInput({ text: this.highlightInput, placeholder: '添加亮点' }).layoutWeight(1).height(44).fontSize(15)
                .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10).onChange((v: string) => { this.highlightInput = v; })
              Button('添加').height(44).fontSize(15).fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY)
                .borderRadius(10).margin({ left: 10 }).enabled(this.highlightInput.trim().length > 0)
                .onClick(() => { this.addHighlight(); })
            }.width('100%')
            if (this.editingProject.highlights.length > 0) {
              Column() {
                ForEach(this.editingProject.highlights, (item: string, index: number) => {
                  Row() {
                    Text(`• ${item}`).fontSize(14).fontColor(AppColors.TEXT_PRIMARY).layoutWeight(1)
                    Image($r('sys.symbol.xmark')).width(14).height(14).fillColor(AppColors.TEXT_TERTIARY)
                      .onClick(() => { this.removeHighlight(index); })
                  }.width('100%').padding({ top: 8, bottom: 8 })
                })
              }.width('100%').margin({ top: 8 })
            }
          }.width('100%')

          this.FormInput('项目链接', 'https://...', this.editingProject.link, (v: string) => { this.editingProject.link = v; })
        }.width('100%').padding({ left: 20, right: 20 })
      }.layoutWeight(1)

      Button('保存').width('90%').height(50).fontSize(16).fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY).borderRadius(25).margin({ bottom: 34 })
        .enabled(this.editingProject.name.trim().length > 0)
        .onClick(() => { this.addProject(); })
    }.width('100%').height('90%').backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius({ topLeft: 20, topRight: 20 })
      .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
      .position({ x: 0, y: '10%' })
  }

  @Builder
  FormInput(label: string, placeholder: string, value: string, onChange: (v: string) => void) {
    Column() {
      Text(label).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ bottom: 8 }).width('100%')
      TextInput({ text: value, placeholder: placeholder }).width('100%').height(44).fontSize(15)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY).borderRadius(10).padding({ left: 12, right: 12 }).onChange(onChange)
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
