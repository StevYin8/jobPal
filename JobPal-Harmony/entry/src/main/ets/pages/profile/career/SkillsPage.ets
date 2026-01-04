import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile, Skill, PRESET_SKILLS } from '../../../models/CareerProfile';
import { getSkillsByPosition } from '../../../models/JobCategories';

@Entry
@Component
struct SkillsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State skills: Skill[] = [];
  @State customSkillInput: string = '';
  @State isSaving: boolean = false;
  @State showLevelSheet: boolean = false;
  @State editingSkillIndex: number = -1;
  @State recommendedSkills: string[] = [];
  @State currentPosition: string = '';

  private profile: CareerProfile = new CareerProfile();

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadData();
  }

  async loadData(): Promise<void> {
    const saved = await dataManager.getCareerProfile();
    if (saved) {
      this.profile = saved;
      this.skills = saved.skills.slice();
      this.currentPosition = saved.headline;
      // 根据职位获取推荐技能
      if (saved.headline && saved.headline.length > 0) {
        this.recommendedSkills = getSkillsByPosition(saved.headline);
      } else {
        this.recommendedSkills = PRESET_SKILLS;
      }
    } else {
      this.recommendedSkills = PRESET_SKILLS;
    }
  }

  async saveData(): Promise<void> {
    this.isSaving = true;
    this.profile.skills = this.skills.slice();
    this.profile.calculateCompleteness();
    await dataManager.setCareerProfile(this.profile);
    this.isSaving = false;
    router.back();
  }

  addSkill(name: string): void {
    if (!name.trim()) return;
    const exists = this.skills.some(s => s.name === name.trim());
    if (!exists) {
      const newSkills = this.skills.slice();
      newSkills.push(new Skill(name.trim(), 3, ''));
      this.skills = newSkills;
    }
  }

  removeSkill(index: number): void {
    const newSkills = this.skills.slice();
    newSkills.splice(index, 1);
    this.skills = newSkills;
  }

  updateSkillLevel(index: number, level: number): void {
    const newSkills = this.skills.slice();
    newSkills[index].level = level;
    this.skills = newSkills;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          Scroll() {
            Column() {
              // 已添加的技能
              if (this.skills.length > 0) {
                Column() {
                  Text('已添加技能')
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ bottom: 12 })
                    .width('100%')

                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(this.skills, (skill: Skill, index: number) => {
                      Row() {
                        Text(skill.name)
                          .fontSize(14)
                          .fontColor('#FFFFFF')
                          .onClick(() => {
                            this.editingSkillIndex = index;
                            this.showLevelSheet = true;
                          })

                        Image($r('sys.symbol.xmark'))
                          .width(12)
                          .height(12)
                          .fillColor('#FFFFFF')
                          .margin({ left: 6 })
                          .onClick(() => {
                            this.removeSkill(index);
                          })
                      }
                      .backgroundColor(AppColors.PRIMARY)
                      .borderRadius(18)
                      .padding({ left: 14, right: 10, top: 7, bottom: 7 })
                      .margin({ right: 4, bottom: 8 })
                    })
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(16)
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(12)
                .margin({ bottom: 16 })
              }

              // 自定义添加
              Column() {
                Text('添加技能')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ bottom: 8 })
                  .width('100%')

                Row() {
                  TextInput({ text: this.customSkillInput, placeholder: '输入技能名称' })
                    .layoutWeight(1)
                    .height(44)
                    .fontSize(15)
                    .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                    .borderRadius(10)
                    .padding({ left: 12, right: 12 })
                    .onChange((value: string) => {
                      this.customSkillInput = value;
                    })

                  Button('添加')
                    .height(44)
                    .fontSize(15)
                    .fontColor('#FFFFFF')
                    .backgroundColor(AppColors.PRIMARY)
                    .borderRadius(10)
                    .margin({ left: 10 })
                    .padding({ left: 20, right: 20 })
                    .enabled(this.customSkillInput.trim().length > 0)
                    .onClick(() => {
                      this.addSkill(this.customSkillInput);
                      this.customSkillInput = '';
                    })
                }
                .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // 推荐技能
              Column() {
                Row() {
                  Text('推荐技能')
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)

                  if (this.currentPosition.length > 0) {
                    Text(`（${this.currentPosition}）`)
                      .fontSize(12)
                      .fontColor(AppColors.TEXT_TERTIARY)
                      .margin({ left: 4 })
                  }
                }
                .width('100%')
                .margin({ bottom: 12 })

                if (this.currentPosition.length === 0) {
                  Text('请先在基本信息中选择职业头衔，获取更精准的技能推荐')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ bottom: 12 })
                }

                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.recommendedSkills, (skillName: string) => {
                    Text(skillName)
                      .fontSize(14)
                      .fontColor(this.skills.some(s => s.name === skillName) ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
                      .backgroundColor(this.skills.some(s => s.name === skillName) ? AppColors.PRIMARY : AppColors.BACKGROUND_TERTIARY)
                      .borderRadius(18)
                      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                      .margin({ right: 8, bottom: 8 })
                      .onClick(() => {
                        if (this.skills.some(s => s.name === skillName)) {
                          const idx = this.skills.findIndex(s => s.name === skillName);
                          this.removeSkill(idx);
                        } else {
                          this.addSkill(skillName);
                        }
                      })
                  })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)

              Column().height(100)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 16 })
          }
          .layoutWeight(1)

          // 保存按钮
          Button(this.isSaving ? '保存中...' : '保存')
            .width('90%')
            .height(50)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(25)
            .margin({ bottom: 40 })
            .enabled(!this.isSaving)
            .onClick(() => {
              this.saveData();
            })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

        // 熟练度选择弹窗
        if (this.showLevelSheet) {
          this.LevelSheetOverlay()
          this.LevelSheetContent()
        }
      }
    }
    .title('专业技能')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  getLevelText(level: number): string {
    switch (level) {
      case 1: return '了解';
      case 2: return '熟悉';
      case 3: return '掌握';
      case 4: return '精通';
      case 5: return '专家';
      default: return '掌握';
    }
  }

  @Builder
  LevelSheetOverlay() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        this.showLevelSheet = false;
      })
  }

  @Builder
  LevelSheetContent() {
    Column() {
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      Text('选择熟练度')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 12, bottom: 20 })

      ForEach([1, 2, 3, 4, 5], (level: number) => {
        Row() {
          Text(this.getLevelText(level))
            .fontSize(16)
            .fontColor(this.editingSkillIndex >= 0 && this.skills[this.editingSkillIndex]?.level === level ?
              AppColors.PRIMARY : AppColors.TEXT_PRIMARY)
            .fontWeight(this.editingSkillIndex >= 0 && this.skills[this.editingSkillIndex]?.level === level ?
              FontWeight.Medium : FontWeight.Normal)

          Blank()

          // 星星评级
          Row() {
            ForEach([1, 2, 3, 4, 5], (star: number) => {
              Text(star <= level ? '★' : '☆')
                .fontSize(16)
                .fontColor(star <= level ? '#FFD700' : '#D1D1D6')
            })
          }

          if (this.editingSkillIndex >= 0 && this.skills[this.editingSkillIndex]?.level === level) {
            Image($r('sys.symbol.checkmark'))
              .width(20)
              .height(20)
              .fillColor(AppColors.PRIMARY)
              .margin({ left: 12 })
          }
        }
        .width('100%')
        .height(54)
        .padding({ left: 20, right: 20 })
        .backgroundColor(this.editingSkillIndex >= 0 && this.skills[this.editingSkillIndex]?.level === level ?
          '#F0F7FF' : '#FFFFFF')
        .borderRadius(8)
        .margin({ left: 16, right: 16, bottom: 8 })
        .onClick(() => {
          if (this.editingSkillIndex >= 0) {
            this.updateSkillLevel(this.editingSkillIndex, level);
          }
          this.showLevelSheet = false;
        })
      })

      Column().height(30)
    }
    .width('100%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '50%' })
  }
}
