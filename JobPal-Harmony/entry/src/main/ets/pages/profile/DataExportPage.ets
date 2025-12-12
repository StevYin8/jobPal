import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct DataExportPageEntry {
  @State isExporting: boolean = false;
  @State isImporting: boolean = false;
  @State showExportSuccess: boolean = false;
  @State showExportError: boolean = false;
  @State showImportDialog: boolean = false;
  @State showImportSuccess: boolean = false;
  @State showImportError: boolean = false;
  @State importJsonText: string = '';

  build() {
    Navigation() {
      Column() {
        // 导出数据
        Column() {
          Row() {
            Column() {
              Text('📤')
                .fontSize(24)
            }
            .width(50)
            .height(50)
            .backgroundColor('#007AFF20')
            .borderRadius(25)
            .justifyContent(FlexAlign.Center)

            Column() {
              Text('导出数据')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')

              Text('将所有职位和面试数据导出为JSON文件')
                .fontSize(13)
                .fontColor('#666666')
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 16 })
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .onClick(() => {
            this.exportData();
          })
        }
        .width('100%')
        .backgroundColor('#FFFFFF')
        .borderRadius(12)
        .margin({ top: 16 })

        // 导入数据
        Column() {
          Row() {
            Column() {
              Text('📥')
                .fontSize(24)
            }
            .width(50)
            .height(50)
            .backgroundColor('#34C75920')
            .borderRadius(25)
            .justifyContent(FlexAlign.Center)

            Column() {
              Text('导入数据')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')

              Text('从JSON文件导入职位和面试数据')
                .fontSize(13)
                .fontColor('#666666')
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 16 })
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .onClick(() => {
            this.importData();
          })
        }
        .width('100%')
        .backgroundColor('#FFFFFF')
        .borderRadius(12)
        .margin({ top: 12 })

        // 说明
        Column() {
          Text('数据说明')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')
            .margin({ bottom: 8 })

          Text('• 导出的数据包含所有职位、面试记录和设置')
            .fontSize(13)
            .fontColor('#666666')
            .margin({ bottom: 4 })

          Text('• 导入数据会覆盖现有数据，请谨慎操作')
            .fontSize(13)
            .fontColor('#666666')
            .margin({ bottom: 4 })

          Text('• 建议定期导出数据进行备份')
            .fontSize(13)
            .fontColor('#666666')
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 24 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor('#F7F7F7')
    }
    .title('数据导入/导出')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  async exportData(): Promise<void> {
    this.isExporting = true;
    try {
      const exportedData = await dataManager.exportAllData();
      // 复制到剪贴板或保存到文件
      // 由于鸿蒙文件系统限制，这里先打印到控制台
      console.info('Export data success, length:', exportedData.length);
      // 在实际应用中应该使用文件选择器保存
      this.showExportSuccess = true;
    } catch (error) {
      console.error('Export error:', JSON.stringify(error));
      this.showExportError = true;
    } finally {
      this.isExporting = false;
    }
  }

  async importData(): Promise<void> {
    this.isImporting = true;
    try {
      // 在实际应用中应该使用文件选择器读取文件
      // 这里暂时显示提示
      this.showImportDialog = true;
    } catch (error) {
      console.error('Import error:', JSON.stringify(error));
    } finally {
      this.isImporting = false;
    }
  }

  async performImport(jsonString: string): Promise<void> {
    try {
      const success = await dataManager.importData(jsonString);
      if (success) {
        this.showImportSuccess = true;
      } else {
        this.showImportError = true;
      }
    } catch (error) {
      console.error('Import error:', JSON.stringify(error));
      this.showImportError = true;
    }
  }
}
