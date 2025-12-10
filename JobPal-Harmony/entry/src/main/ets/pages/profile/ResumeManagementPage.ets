import { router } from '@kit.ArkUI';
import { picker } from '@kit.CoreFileKit';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct ResumeManagementPageEntry {
  @State resumes: Resume[] = [];
  @State showActionSheet: boolean = false;
  @State selectedResume: Resume | null = null;
  @State isLoading: boolean = false;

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

        // 上传按钮
        Button() {
          Row({ space: 8 }) {
            Image($r('sys.symbol.plus'))
              .width(18)
              .height(18)
              .fillColor('#FFFFFF')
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
      .backgroundColor('#F7F7F7')
    }
    .title('简历管理')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  EmptyState() {
    Column() {
      Image($r('sys.symbol.doc_text'))
        .width(80)
        .height(80)
        .fillColor('#CCCCCC')

      Text('暂无简历')
        .fontSize(18)
        .fontColor('#999999')
        .margin({ top: 16 })

      Text('上传简历以便进行职位匹配分析')
        .fontSize(14)
        .fontColor('#CCCCCC')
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
            .fontColor('#000000')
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
            .fontColor('#666666')

          Text(resume.fileSize)
            .fontSize(12)
            .fontColor('#666666')

          Text(resume.getFormattedDate())
            .fontSize(12)
            .fontColor('#999999')
        }
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 更多操作
      Image($r('sys.symbol.ellipsis'))
        .width(20)
        .height(20)
        .fillColor('#999999')
        .onClick(() => {
          this.selectedResume = resume;
          this.showActionSheet = true;
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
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
          Image($r('sys.symbol.star_fill'))
            .width(20)
            .height(20)
            .fillColor('#FFFFFF')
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
        Image($r('sys.symbol.trash'))
          .width(20)
          .height(20)
          .fillColor('#FFFFFF')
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
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      // 预览
      this.ActionButton('预览', $r('sys.symbol.eye'), () => {
        // TODO: 预览简历
        this.showActionSheet = false;
      })

      // 重命名
      this.ActionButton('重命名', $r('sys.symbol.pencil'), () => {
        // TODO: 重命名
        this.showActionSheet = false;
      })

      // 设为默认
      if (this.selectedResume && !this.selectedResume.isDefault) {
        this.ActionButton('设为默认', $r('sys.symbol.star'), () => {
          if (this.selectedResume) {
            dataManager.setDefaultResume(this.selectedResume.id);
            this.loadResumes();
          }
          this.showActionSheet = false;
        })
      }

      // 删除
      this.ActionButton('删除', $r('sys.symbol.trash'), () => {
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
  ActionButton(title: string, icon: Resource, onClick: () => void, isDanger: boolean = false) {
    Row() {
      Image(icon)
        .width(20)
        .height(20)
        .fillColor(isDanger ? '#FF3B30' : '#666666')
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
}
