import { Colors } from '../constants/Colors';

@CustomDialog
export struct AIConsentDialog {
  controller: CustomDialogController;
  onConsent?: (agreed: boolean) => void;

  build() {
    Column({ space: 20 }) {
      // 标题
      Text('AI 功能使用说明')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(Colors.text)

      // 说明内容
      Column({ space: 12 }) {
        Text('本应用使用 AI 功能需要将您的数据发送至第三方服务进行处理。')
          .fontSize(15)
          .fontColor(Colors.textSecondary)
          .lineHeight(22)

        // AI 服务提供商信息
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Text('•')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('AI 服务提供商：')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('阿里云通义千问')
              .fontSize(15)
              .fontColor(Colors.primary)
              .fontWeight(FontWeight.Medium)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Row({ space: 6 }) {
            Text('•')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('发送的数据包括：')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
          }
          .width('100%')

          Column({ space: 4 }) {
            Text('  - 简历文本内容')
              .fontSize(14)
              .fontColor(Colors.textSecondary)
              .width('100%')
            Text('  - 职位描述文本')
              .fontSize(14)
              .fontColor(Colors.textSecondary)
              .width('100%')
            Text('  - 面试通知文本')
              .fontSize(14)
              .fontColor(Colors.textSecondary)
              .width('100%')
            Text('  - AI 对话内容和历史记录')
              .fontSize(14)
              .fontColor(Colors.textSecondary)
              .width('100%')
            Text('  - 职位匹配分析请求')
              .fontSize(14)
              .fontColor(Colors.textSecondary)
              .width('100%')
          }
          .width('100%')
          .padding({ left: 20 })

          Row({ space: 6 }) {
            Text('•')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('数据传输采用 HTTPS 加密')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
          }
          .width('100%')

          Column({ space: 8 }) {
            Text('•')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('根据阿里云服务协议，您的数据不会被用于模型训练')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Row({ space: 6 }) {
            Text('•')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
            Text('仅在您使用 AI 功能时才发送相关数据')
              .fontSize(15)
              .fontColor(Colors.textSecondary)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Colors.cardBackground)
      .borderRadius(12)

      // 重要提示
      Text('您可以随时在设置中撤销此同意并禁用 AI 功能。')
        .fontSize(13)
        .fontColor(Colors.textTertiary)
        .lineHeight(20)

      // 按钮
      Row({ space: 12 }) {
        Button('不同意')
          .fontSize(16)
          .fontColor(Colors.textSecondary)
          .backgroundColor(Colors.cardBackground)
          .layoutWeight(1)
          .onClick(() => {
            if (this.onConsent) {
              this.onConsent(false);
            }
            this.controller.close();
          })

        Button('同意并继续')
          .fontSize(16)
          .fontColor(Colors.white)
          .backgroundColor(Colors.primary)
          .layoutWeight(1)
          .onClick(() => {
            if (this.onConsent) {
              this.onConsent(true);
            }
            this.controller.close();
          })
      }
      .width('100%')
    }
    .width('90%')
    .padding(24)
    .backgroundColor(Colors.background)
    .borderRadius(16)
  }
}
