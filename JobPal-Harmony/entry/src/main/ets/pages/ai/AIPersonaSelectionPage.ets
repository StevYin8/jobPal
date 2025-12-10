import { router } from '@kit.ArkUI';
import { AIPersonaType, AIPersonaTypeUtil } from '../../models/ChatMessage';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct AIPersonaSelectionPageEntry {
  @State selectedPersona: AIPersonaType = AIPersonaType.EUNUCH_MODE;

  aboutToAppear(): void {
    this.selectedPersona = dataManager.selectedPersona;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          Text('选择一个AI人格，它将以不同的风格为你提供求职建议。')
            .fontSize(14)
            .fontColor('#666666')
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
      .backgroundColor('#F7F7F7')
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
          .fontColor('#000000')

        Text(AIPersonaTypeUtil.getDescription(persona))
          .fontSize(14)
          .fontColor('#666666')
          .margin({ top: 4 })
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 选中标识
      if (this.selectedPersona === persona) {
        Image($r('sys.symbol.checkmark_circle_fill'))
          .width(28)
          .height(28)
          .fillColor('#0088FF')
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
