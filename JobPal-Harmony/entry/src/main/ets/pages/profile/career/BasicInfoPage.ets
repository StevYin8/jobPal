import { router } from '@kit.ArkUI';
import { AppColors } from '../../../constants/Colors';
import { dataManager } from '../../../services/DataManager';
import { CareerProfile } from '../../../models/CareerProfile';
import { JOB_CATEGORIES, Industry, JobCategory, Position, searchPositions } from '../../../models/JobCategories';

@Entry
@Component
struct BasicInfoPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State headline: string = '';
  @State bio: string = '';
  @State location: string = '';
  @State yearsOfExperience: number = 0;
  @State isSaving: boolean = false;
  @State showPositionPicker: boolean = false;
  @State selectedIndustryIndex: number = 0;
  @State selectedCategoryIndex: number = 0;
  @State searchKeyword: string = '';
  @State searchResults: Position[] = [];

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

  selectPosition(position: string): void {
    this.headline = position;
    this.showPositionPicker = false;
    this.searchKeyword = '';
    this.searchResults = [];
    this.selectedCategoryIndex = 0;
  }


  onSearchChange(keyword: string): void {
    this.searchKeyword = keyword;
    if (keyword.trim().length > 0) {
      this.searchResults = searchPositions(keyword);
    } else {
      this.searchResults = [];
    }
  }

  getYearsText(years: number): string {
    if (years === 0) return '应届';
    if (years >= 20) return '20年+';
    return `${years}年`;
  }

  build() {
    Navigation() {
      Stack() {
        Column() {
          Scroll() {
            Column() {
              // 职业头衔
              Column() {
                Text('职业头衔')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ bottom: 8 })

                Row() {
                  Text(this.headline || '选择你的职业')
                    .fontSize(16)
                    .fontColor(this.headline ? AppColors.TEXT_PRIMARY : AppColors.TEXT_TERTIARY)
                    .layoutWeight(1)

                  Image($r('sys.symbol.chevron_right'))
                    .width(16)
                    .height(16)
                    .fillColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')
                .height(44)
                .padding({ left: 12, right: 12 })
                .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                .borderRadius(10)
                .onClick(() => {
                  this.showPositionPicker = true;
                })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // 所在城市
              this.InputSection('所在城市', '如：北京', this.location, (value: string) => {
                this.location = value;
              })

              // 工作年限 - 更灵活的选择
              Column() {
                Text('工作年限')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ bottom: 12 })

                // 当前选择显示
                Text(this.getYearsText(this.yearsOfExperience))
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.PRIMARY)
                  .margin({ bottom: 16 })

                // 滑动选择器
                Row() {
                  Text('应届')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)

                  Slider({
                    value: this.yearsOfExperience,
                    min: 0,
                    max: 20,
                    step: 1,
                    style: SliderStyle.OutSet
                  })
                    .layoutWeight(1)
                    .blockColor(AppColors.PRIMARY)
                    .trackColor('#E8E8E8')
                    .selectedColor(AppColors.PRIMARY)
                    .onChange((value: number) => {
                      this.yearsOfExperience = Math.round(value);
                    })

                  Text('20年+')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')

                // 快捷选择按钮
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                  ForEach([0, 1, 2, 3, 5, 7, 10, 15, 20], (year: number) => {
                    Text(this.getYearsText(year))
                      .fontSize(13)
                      .fontColor(this.yearsOfExperience === year ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
                      .backgroundColor(this.yearsOfExperience === year ? AppColors.PRIMARY : AppColors.BACKGROUND_TERTIARY)
                      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                      .borderRadius(16)
                      .margin({ right: 8, top: 8 })
                      .onClick(() => {
                        this.yearsOfExperience = year;
                      })
                  })
                }
                .width('100%')
                .margin({ top: 8 })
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

              Column().height(100)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 16 })
          }
          .layoutWeight(1)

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

        // 职位选择器弹窗
        if (this.showPositionPicker) {
          this.PositionPickerOverlay()
          this.PositionPickerContent()
        }
      }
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

  @Builder
  PositionPickerOverlay() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .onClick(() => {
        this.showPositionPicker = false;
        this.searchKeyword = '';
        this.searchResults = [];
      })
  }


  @Builder
  PositionPickerContent() {
    Column() {
      // 顶部拖拽指示器
      Column()
        .width(40)
        .height(4)
        .backgroundColor('#E0E0E0')
        .borderRadius(2)
        .margin({ top: 12, bottom: 8 })

      // 标题栏
      Row() {
        Text('想找哪些工作?')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)

        Blank()

        Image($r('sys.symbol.xmark_circle_fill'))
          .width(24)
          .height(24)
          .fillColor('#C7C7CC')
          .onClick(() => {
            this.showPositionPicker = false;
            this.searchKeyword = '';
            this.searchResults = [];
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 12 })

      // 搜索框
      Row() {
        Image($r('sys.symbol.magnifyingglass'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
          .margin({ left: 12 })

        TextInput({ text: this.searchKeyword, placeholder: '搜索职位名称' })
          .layoutWeight(1)
          .height(40)
          .backgroundColor(Color.Transparent)
          .fontSize(15)
          .onChange((value: string) => {
            this.onSearchChange(value);
          })

        if (this.searchKeyword.length > 0) {
          Image($r('sys.symbol.xmark_circle_fill'))
            .width(16)
            .height(16)
            .fillColor(AppColors.TEXT_TERTIARY)
            .margin({ right: 12 })
            .onClick(() => {
              this.searchKeyword = '';
              this.searchResults = [];
            })
        }
      }
      .width('100%')
      .height(40)
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      .borderRadius(20)
      .margin({ left: 20, right: 20, bottom: 16 })

      // 搜索结果或分类选择
      if (this.searchKeyword.length > 0) {
        // 搜索结果
        this.SearchResultsView()
      } else {
        // 分类选择（BOSS直聘风格）
        this.CategoryView()
      }

      // 自定义输入提示
      Row() {
        Text('没找到？')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)

        Text('直接输入职位名称')
          .fontSize(13)
          .fontColor(AppColors.PRIMARY)
          .onClick(() => {
            if (this.searchKeyword.trim().length > 0) {
              this.selectPosition(this.searchKeyword.trim());
            }
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 12, bottom: 20 })
    }
    .width('100%')
    .height('85%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.1)', offsetY: -2 })
    .position({ x: 0, y: '15%' })
  }

  @Builder
  SearchResultsView() {
    Scroll() {
      Column() {
        if (this.searchResults.length === 0) {
          // 无匹配结果时，显示使用当前输入的选项
          Row() {
            Column() {
              Text(`使用 "${this.searchKeyword}"`)
                .fontSize(15)
                .fontColor(AppColors.PRIMARY)
                .fontWeight(FontWeight.Medium)

              Text('未找到匹配职位，点击使用自定义职位名称')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Image($r('sys.symbol.plus_circle_fill'))
              .width(20)
              .height(20)
              .fillColor(AppColors.PRIMARY)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 16, bottom: 16 })
          .backgroundColor('#F0F7FF')
          .borderRadius(8)
          .margin({ left: 20, right: 20, top: 8 })
          .onClick(() => {
            this.selectPosition(this.searchKeyword.trim());
          })
        } else {
          ForEach(this.searchResults, (position: Position) => {
            Row() {
              Column() {
                Text(position.name)
                  .fontSize(15)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .fontWeight(FontWeight.Medium)

                Text(position.skills.slice(0, 3).join(' · '))
                  .fontSize(12)
                  .fontColor(AppColors.TEXT_TERTIARY)
                  .margin({ top: 4 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Image($r('sys.symbol.chevron_right'))
                .width(14)
                .height(14)
                .fillColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 14, bottom: 14 })
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .onClick(() => {
              this.selectPosition(position.name);
            })

            Divider()
              .color('#F0F0F0')
              .margin({ left: 20 })
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .align(Alignment.Top)
  }

  @Builder
  CategoryView() {
    Row() {
      // 左侧行业列表
      Scroll() {
        Column() {
          ForEach(JOB_CATEGORIES, (industry: Industry, index: number) => {
            Text(industry.name)
              .fontSize(13)
              .fontColor(this.selectedIndustryIndex === index ? AppColors.PRIMARY : AppColors.TEXT_PRIMARY)
              .fontWeight(this.selectedIndustryIndex === index ? FontWeight.Medium : FontWeight.Normal)
              .width('100%')
              .height(44)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.selectedIndustryIndex === index ? '#F0F7FF' : AppColors.BACKGROUND_SECONDARY)
              .onClick(() => {
                this.selectedIndustryIndex = index;
                this.selectedCategoryIndex = 0;
              })
          })
        }
        .width('100%')
      }
      .width(90)
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .scrollBar(BarState.Off)

      // 右侧职能方向和职位列表
      Scroll() {
        Column() {
          if (JOB_CATEGORIES.length > this.selectedIndustryIndex) {
            ForEach(JOB_CATEGORIES[this.selectedIndustryIndex].categories, (category: JobCategory, catIndex: number) => {
              // 职能方向标题
              Row() {
                Text(category.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .width('100%')
              .height(40)
              .padding({ left: 16 })
              .backgroundColor('#F5F5F5')

              // 该职能方向下的具体职位
              ForEach(category.positions, (position: Position) => {
                Row() {
                  Text(position.name)
                    .fontSize(14)
                    .fontColor(this.headline === position.name ? AppColors.PRIMARY : AppColors.TEXT_PRIMARY)
                    .fontWeight(this.headline === position.name ? FontWeight.Medium : FontWeight.Normal)
                    .layoutWeight(1)

                  if (this.headline === position.name) {
                    Image($r('sys.symbol.checkmark'))
                      .width(16)
                      .height(16)
                      .fillColor(AppColors.PRIMARY)
                  }
                }
                .width('100%')
                .height(44)
                .padding({ left: 16, right: 16 })
                .backgroundColor(this.headline === position.name ? '#F0F7FF' : AppColors.BACKGROUND_CARD)
                .onClick(() => {
                  this.selectPosition(position.name);
                })

                Divider()
                  .color('#F0F0F0')
              })
            })
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }
}