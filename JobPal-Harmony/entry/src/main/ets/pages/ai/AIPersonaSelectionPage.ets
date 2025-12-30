import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { AIPersonaType, AIPersonaTypeUtil } from '../../models/ChatMessage';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct AIPersonaSelectionPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State selectedPersona: AIPersonaType = AIPersonaType.EUNUCH_MODE;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.selectedPersona = dataManager.selectedPersona;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          Text('选择一个AI人格，它将以不同的风格为你提供求职建议。')
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ bottom: 20 })
            .textAlign(TextAlign.Center)

          // 人格列表
          ForEach(AIPersonaTypeUtil.getAllTypes(), (persona: AIPersonaType) => {
            this.PersonaCard(persona)
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('AI 人格')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  PersonaCard(persona: AIPersonaType) {
    Row() {
      // 头像
      Column() {
        Text(AIPersonaTypeUtil.getIcon(persona))
          .fontSize(28)
      }
      .width(60)
      .height(60)
      .backgroundColor(AIPersonaTypeUtil.getColor(persona))
      .borderRadius(30)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 16 })

      // 信息
      Column() {
        Text(AIPersonaTypeUtil.getDisplayName(persona))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(AIPersonaTypeUtil.getDescription(persona))
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 4 })
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 选中标识
      if (this.selectedPersona === persona) {
        Text('✓')
          .fontSize(20)
          .fontColor('#0088FF')
      } else {
        Circle()
          .width(28)
          .height(28)
          .fill(Color.Transparent)
          .stroke('#CCCCCC')
          .strokeWidth(2)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.selectedPersona === persona ? '#F0F8FF' : '#FFFFFF')
    .borderRadius(16)
    .border({
      width: this.selectedPersona === persona ? 2 : 0,
      color: '#0088FF'
    })
    .margin({ bottom: 12 })
    .onClick(() => {
      this.selectPersona(persona);
    })
  }

  selectPersona(persona: AIPersonaType): void {
    this.selectedPersona = persona;
    dataManager.setSelectedPersona(persona);
  }
}
