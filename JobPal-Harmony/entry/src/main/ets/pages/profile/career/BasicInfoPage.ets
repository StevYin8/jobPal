import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile } from '../../../models/CareerProfile';

@Entry
@Component
struct BasicInfoPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State headline: string = '';
  @State bio: string = '';
  @State location: string = '';
  @State yearsOfExperience: number = 0;
  @State isSaving: boolean = false;

  private profile: CareerProfile = new CareerProfile();

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadData();
  }

  async loadData(): Promise<void> {
    const saved = await dataManager.getCareerProfile();
    if (saved) {
      this.profile = saved;
      this.headline = saved.headline;
      this.bio = saved.bio;
      this.location = saved.location;
      this.yearsOfExperience = saved.yearsOfExperience;
    }
  }

  async saveData(): Promise<void> {
    this.isSaving = true;
    this.profile.headline = this.headline;
    this.profile.bio = this.bio;
    this.profile.location = this.location;
    this.profile.yearsOfExperience = this.yearsOfExperience;
    this.profile.calculateCompleteness();

    await dataManager.setCareerProfile(this.profile);
    this.isSaving = false;
    router.back();
  }

  build() {
    Navigation() {
      Column() {
        Scroll() {
          Column() {
            // 职业头衔
            this.InputSection('职业头衔', '如：高级前端工程师', this.headline, (value: string) => {
              this.headline = value;
            })

            // 所在城市
            this.InputSection('所在城市', '如：北京', this.location, (value: string) => {
              this.location = value;
            })

            // 工作年限
            Column() {
              Text('工作年限')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              Row() {
                ForEach([0, 1, 3, 5, 10], (year: number) => {
                  Text(year === 0 ? '应届' : year === 10 ? '10年+' : `${year}年`)
                    .fontSize(14)
                    .fontColor(this.yearsOfExperience === year ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
                    .backgroundColor(this.yearsOfExperience === year ? AppColors.PRIMARY : AppColors.BACKGROUND_TERTIARY)
                    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                    .borderRadius(20)
                    .margin({ right: 8 })
                    .onClick(() => {
                      this.yearsOfExperience = year;
                    })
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

            // 个人简介
            Column() {
              Text('个人简介')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ bottom: 8 })

              TextArea({ text: this.bio, placeholder: '简单介绍一下自己，让招聘者更了解你...' })
                .width('100%')
                .height(120)
                .fontSize(15)
                .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                .borderRadius(10)
                .padding(12)
                .onChange((value: string) => {
                  this.bio = value;
                })

              Text(`${this.bio.length}/500`)
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 4 })
                .alignSelf(ItemAlign.End)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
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
    }
    .title('基本信息')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  InputSection(label: string, placeholder: string, value: string, onChange: (value: string) => void) {
    Column() {
      Text(label)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ bottom: 8 })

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
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 16 })
  }
}
