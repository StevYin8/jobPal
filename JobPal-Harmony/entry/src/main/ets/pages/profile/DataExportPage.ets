import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { promptAction } from '@kit.ArkUI';

@Entry
@Component
struct DataExportPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State isExporting: boolean = false;
  @State isImporting: boolean = false;
  @State showExportSuccess: boolean = false;
  @State showImportSuccess: boolean = false;
  @State errorMessage: string = '';
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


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
                .fontColor(AppColors.TEXT_PRIMARY)

              Text('将所有职位和面试数据导出为JSON文件')
                .fontSize(13)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 16 })
            .layoutWeight(1)

            if (this.isExporting) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color('#007AFF')
            }
          }
          .width('100%')
          .padding(16)
          .onClick(() => {
            if (!this.isExporting) {
              this.exportData();
            }
          })
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_CARD)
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
                .fontColor(AppColors.TEXT_PRIMARY)

              Text('从JSON文件导入职位和面试数据')
                .fontSize(13)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 16 })
            .layoutWeight(1)

            if (this.isImporting) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color('#34C759')
            }
          }
          .width('100%')
          .padding(16)
          .onClick(() => {
            if (!this.isImporting) {
              this.importData();
            }
          })
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ top: 12 })

        // 错误提示
        if (this.errorMessage) {
          Text(this.errorMessage)
            .fontSize(14)
            .fontColor('#FF3B30')
            .padding(16)
            .margin({ top: 12 })
        }

        // 跨平台互联提示
        Column() {
          Row({ space: 8 }) {
            Text('🔄')
              .fontSize(20)
            
            Column() {
              Text('跨平台数据互联')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#007AFF')
              
              Text('iOS 和鸿蒙版本数据完全互通')
                .fontSize(13)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#E8F4FF')
          .borderRadius(8)
        }
        .width('100%')
        .margin({ top: 16 })

        // 说明
        Column() {
          Text('功能说明')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .margin({ bottom: 8 })

          Text('• 导出的数据包含所有职位、面试记录、简历、AI聊天会话和MBTI测评结果')
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ bottom: 4 })

          Text('• 支持在 iOS 和鸿蒙版本之间无缝切换，数据完全兼容')
            .fontSize(13)
            .fontColor('#007AFF')
            .fontWeight(FontWeight.Medium)
            .margin({ bottom: 4 })

          Text('• 导入数据会智能合并到现有数据中，不会覆盖已有记录')
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ bottom: 4 })

          Text('• 建议定期导出数据进行备份，保障数据安全')
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 16 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('数据导入/导出')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  async exportData(): Promise<void> {
    this.isExporting = true;
    this.errorMessage = '';
    
    try {
      // 获取导出数据
      const exportedData = await dataManager.exportAllData();
      
      // 创建文件选择器保存文件
      const documentSaveOptions = new picker.DocumentSaveOptions();
      documentSaveOptions.newFileNames = [`jobpal_backup_${Date.now()}.json`];
      documentSaveOptions.fileSuffixChoices = ['.json'];
      
      const documentPicker = new picker.DocumentViewPicker();
      const uris = await documentPicker.save(documentSaveOptions);
      
      if (uris && uris.length > 0) {
        // 写入文件
        const file = fileIo.openSync(uris[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE);
        fileIo.writeSync(file.fd, exportedData);
        fileIo.closeSync(file);
        
        promptAction.showToast({
          message: '数据导出成功',
          duration: 2000
        });
      }
    } catch (error) {
      console.error('Export error:', JSON.stringify(error));
      this.errorMessage = '导出失败：' + (error as Error).message;
      promptAction.showToast({
        message: '导出失败',
        duration: 2000
      });
    } finally {
      this.isExporting = false;
    }
  }

  async importData(): Promise<void> {
    this.isImporting = true;
    this.errorMessage = '';
    
    try {
      // 创建文件选择器选择文件
      const documentSelectOptions = new picker.DocumentSelectOptions();
      documentSelectOptions.maxSelectNumber = 1;
      documentSelectOptions.fileSuffixFilters = ['.json'];
      
      const documentPicker = new picker.DocumentViewPicker();
      const uris = await documentPicker.select(documentSelectOptions);
      
      if (uris && uris.length > 0) {
        const uri = uris[0];
        console.info('Selected file URI:', uri);
        
        try {
          // 打开文件
          const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
          console.info('File opened, fd:', file.fd);
          
          // 获取文件信息
          const stat = fileIo.statSync(file.fd);
          console.info('File size:', stat.size);
          
          if (stat.size === 0) {
            throw new Error('文件为空');
          }
          
          // 读取文件内容
          const buffer = new ArrayBuffer(stat.size);
          const readLen = fileIo.readSync(file.fd, buffer);
          console.info('Read bytes:', readLen);
          
          // 关闭文件
          fileIo.closeSync(file);
          
          // 转换为字符串
          const uint8Array = new Uint8Array(buffer);
          let jsonString = '';
          for (let i = 0; i < uint8Array.length; i++) {
            jsonString += String.fromCharCode(uint8Array[i]);
          }
          
          console.info('JSON string length:', jsonString.length);
          console.info('JSON preview:', jsonString.substring(0, 100));
          
          // 导入数据
          const success = await dataManager.importData(jsonString);
          
          if (success) {
            promptAction.showToast({
              message: '数据导入成功',
              duration: 2000
            });
            // 延迟返回，让用户看到提示
            setTimeout(() => {
              router.back();
            }, 1000);
          } else {
            this.errorMessage = '导入失败：数据格式不正确';
            promptAction.showToast({
              message: '导入失败：数据格式不正确',
              duration: 2000
            });
          }
        } catch (fileError) {
          console.error('File operation error:', JSON.stringify(fileError));
          throw new Error('文件读取失败：' + (fileError as Error).message);
        }
      }
    } catch (error) {
      console.error('Import error:', JSON.stringify(error));
      this.errorMessage = '导入失败：' + (error as Error).message;
      promptAction.showToast({
        message: '导入失败：' + (error as Error).message,
        duration: 2000
      });
    } finally {
      this.isImporting = false;
    }
  }
}
