import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { picker } from '@kit.CoreFileKit';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct ResumeManagementPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State resumes: Resume[] = [];
  @State showActionSheet: boolean = false;
  @State selectedResume: Resume | null = null;
  @State isLoading: boolean = false;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadResumes();
  }

  onPageShow(): void {
    this.loadResumes();
  }

  loadResumes(): void {
    this.resumes = dataManager.getResumes();
  }

  build() {
    Navigation() {
      Column() {
        if (this.resumes.length === 0) {
          this.EmptyState()
        } else {
          List({ space: 12 }) {
            ForEach(this.resumes, (resume: Resume) => {
              ListItem() {
                this.ResumeCard(resume)
              }
              .swipeAction({
                end: this.SwipeActions(resume)
              })
            }, (resume: Resume) => resume.id)
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 12, bottom: 16 })
        }

        // 使用贴士
        Column() {
          Text('使用贴士')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#5D4E37')
            .margin({ bottom: 12 })

          Row({ space: 10 }) {
            Text('💡')
              .fontSize(16)
            Text('上传PDF格式的简历，方便AI进行职位匹配分析')
              .fontSize(13)
              .fontColor('#6B5B4F')
              .layoutWeight(1)
          }
          .width('100%')

          Row({ space: 10 }) {
            Text('💡')
              .fontSize(16)
            Text('设置默认简历，快速用于投递和匹配')
              .fontSize(13)
              .fontColor('#6B5B4F')
              .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 10 })

          Row({ space: 10 }) {
            Text('💡')
              .fontSize(16)
            Text('左滑简历卡片可快速设为默认或删除')
              .fontSize(13)
              .fontColor('#6B5B4F')
              .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 10 })
        }
        .width('100%')
        .padding(16)
        .margin({ left: 16, right: 16, bottom: 16 })
        .backgroundColor('#FFF8E7')
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        // 上传按钮
        Button() {
          Row({ space: 8 }) {
            Text('+')
              .fontSize(18)
              .fontColor('#FFFFFF')
            Text('上传简历')
              .fontSize(16)
              .fontColor('#FFFFFF')
          }
        }
        .width('calc(100% - 32vp)')
        .height(50)
        .backgroundColor('#0088FF')
        .borderRadius(25)
        .margin({ left: 16, right: 16, bottom: 40 })
        .onClick(() => {
          this.uploadResume();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('简历管理')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  EmptyState() {
    Column() {
      // 简历图标容器
      Column() {
        Text('📄')
          .fontSize(48)
      }
      .width(100)
      .height(100)
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      .borderRadius(50)
      .justifyContent(FlexAlign.Center)

      Text('暂无简历')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20 })

      Text('上传简历以便进行职位匹配分析')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 8 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ResumeCard(resume: Resume) {
    Row() {
      // 文件图标
      Column() {
        Text(this.getFileIcon(resume.fileType))
          .fontSize(24)
      }
      .width(50)
      .height(50)
      .backgroundColor('#F0F8FF')
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      // 简历信息
      Column() {
        Row({ space: 8 }) {
          Text(resume.name)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (resume.isDefault) {
            Text('默认')
              .fontSize(11)
              .fontColor('#0088FF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#E6F3FF')
              .borderRadius(4)
          }
        }

        Row({ space: 12 }) {
          Text(resume.fileType.toUpperCase())
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)

          Text(resume.fileSize)
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)

          Text(resume.getFormattedDate())
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        // 点击简历信息区域预览文件
        this.previewResume(resume);
      })

      // 更多操作
      Text('⋯')
        .fontSize(20)
        .fontColor(AppColors.TEXT_TERTIARY)
        .onClick(() => {
          this.selectedResume = resume;
          this.showActionSheet = true;
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .shadow({
      radius: 4,
      color: 'rgba(0, 0, 0, 0.05)',
      offsetX: 0,
      offsetY: 2
    })
    .bindSheet($$this.showActionSheet, this.ActionSheet(), {
      height: 280,
      showClose: true
    })
  }

  @Builder
  SwipeActions(resume: Resume) {
    Row({ space: 1 }) {
      // 设为默认
      if (!resume.isDefault) {
        Column() {
          Text('⭐')
            .fontSize(16)
          Text('默认')
            .fontSize(10)
            .fontColor('#FFFFFF')
            .margin({ top: 4 })
        }
        .width(70)
        .height('100%')
        .backgroundColor('#FF9500')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          dataManager.setDefaultResume(resume.id);
          this.loadResumes();
        })
      }

      // 删除
      Column() {
        Text('🗑️')
          .fontSize(16)
        Text('删除')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(70)
      .height('100%')
      .backgroundColor('#FF3B30')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        dataManager.deleteResume(resume.id);
        this.loadResumes();
      })
    }
    .height('100%')
  }

  @Builder
  ActionSheet() {
    Column() {
      Text(this.selectedResume?.name ?? '')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      // 预览
      this.ActionButtonText('预览', '👁️', () => {
        this.showActionSheet = false;
        if (this.selectedResume) {
          this.previewResume(this.selectedResume);
        }
      })

      // 重命名
      this.ActionButtonText('重命名', '✏️', () => {
        // TODO: 重命名
        this.showActionSheet = false;
      })

      // 设为默认
      if (this.selectedResume && !this.selectedResume.isDefault) {
        this.ActionButtonText('设为默认', '⭐', () => {
          if (this.selectedResume) {
            dataManager.setDefaultResume(this.selectedResume.id);
            this.loadResumes();
          }
          this.showActionSheet = false;
        })
      }

      // 删除
      this.ActionButtonText('删除', '🗑️', () => {
        if (this.selectedResume) {
          dataManager.deleteResume(this.selectedResume.id);
          this.loadResumes();
        }
        this.showActionSheet = false;
      }, true)
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  ActionButtonText(title: string, iconText: string, onClick: () => void, isDanger: boolean = false) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(isDanger ? '#FF3B30' : '#000000')
    }
    .width('100%')
    .height(50)
    .onClick(onClick)
  }

  getFileIcon(fileType: string): string {
    switch (fileType.toLowerCase()) {
      case 'pdf':
        return '📄';
      case 'doc':
      case 'docx':
        return '📝';
      case 'txt':
        return '📃';
      default:
        return '📎';
    }
  }

  async uploadResume(): Promise<void> {
    try {
      const documentPicker = new picker.DocumentViewPicker();
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.pdf', '.doc', '.docx'];

      const result = await documentPicker.select(options);
      if (result && result.length > 0) {
        const uri = result[0];
        // 从URI中提取文件名
        const fileName = uri.split('/').pop() ?? 'resume';

        // 创建简历记录
        const resume = new Resume(
          fileName,
          new Date(),
          fileName.split('.').pop() ?? 'pdf',
          '未知大小',
          undefined,
          undefined,
          uri,
          this.resumes.length === 0
        );

        await dataManager.addResume(resume);
        this.loadResumes();
      }
    } catch (error) {
      console.error('Upload resume error:', JSON.stringify(error));
    }
  }

  previewResume(resume: Resume): void {
    if (!resume.fileURL) {
      console.error('Resume file URL is empty');
      AlertDialog.show({
        title: '无法预览',
        message: '简历文件路径为空',
        confirm: {
          value: '确定',
          action: () => {}
        }
      });
      return;
    }

    // 跳转到应用内预览页面
    router.pushUrl({
      url: 'pages/profile/ResumePreviewPage',
      params: {
        fileURL: resume.fileURL,
        fileName: resume.name,
        fileType: resume.fileType
      }
    });
  }

}
