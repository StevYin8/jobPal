import { router } from '@kit.ArkUI';
import { ChatMessage, ChatMessageRole, ChatMessageStatus, AIPersonaType, AIPersonaTypeUtil, ChatHistoryItem } from '../../models/ChatMessage';
import { dataManager } from '../../services/DataManager';
import { aiService } from '../../services/AIService';

@Entry
@Component
struct AIChatPageEntry {
  @State messages: ChatMessage[] = [];
  @State inputText: string = '';
  @State isLoading: boolean = false;
  @State currentPersona: AIPersonaType = AIPersonaType.EUNUCH_MODE;
  @State showPersonaSelector: boolean = false;

  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.currentPersona = dataManager.selectedPersona;
    // 添加欢迎消息
    this.messages.push(ChatMessage.welcomeMessage(this.currentPersona, dataManager.userName));
  }

  build() {
    Navigation() {
      Column() {
        // 消息列表
        List({ scroller: this.scroller }) {
          ForEach(this.messages, (message: ChatMessage) => {
            ListItem() {
              this.MessageBubble(message)
            }
          }, (message: ChatMessage) => message.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onScrollIndex(() => {
          // 滚动到底部
        })

        // 快捷问题（仅当消息少时显示）
        if (this.messages.length <= 1) {
          this.QuickActions()
        }

        // 输入区域
        this.InputArea()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('AI 职业顾问')
    .titleMode(NavigationTitleMode.Mini)
    .menus([
      {
        value: '',
        icon: $r('sys.symbol.person_crop_circle'),
        action: () => {
          this.showPersonaSelector = true;
        }
      },
      {
        value: '',
        icon: $r('sys.symbol.trash'),
        action: () => {
          this.clearChat();
        }
      }
    ])
    .bindSheet($$this.showPersonaSelector, this.PersonaSelectorSheet(), {
      height: 500,
      showClose: true
    })
  }

  @Builder
  MessageBubble(message: ChatMessage) {
    Column() {
      if (message.role === ChatMessageRole.USER) {
        // 用户消息
        Row() {
          Blank()

          Column() {
            Text(message.content)
              .fontSize(15)
              .fontColor('#FFFFFF')
              .lineHeight(22)
          }
          .maxWidth('80%')
          .padding(12)
          .backgroundColor('#0088FF')
          .borderRadius({
            topLeft: 16,
            topRight: 16,
            bottomLeft: 16,
            bottomRight: 4
          })
        }
        .width('100%')
      } else {
        // AI消息
        Row() {
          // AI头像
          Column() {
            Text(AIPersonaTypeUtil.getIcon(this.currentPersona))
              .fontSize(20)
          }
          .width(36)
          .height(36)
          .backgroundColor(AIPersonaTypeUtil.getColor(this.currentPersona))
          .borderRadius(18)
          .justifyContent(FlexAlign.Center)
          .margin({ right: 8 })

          Column() {
            if (message.status === ChatMessageStatus.STREAMING) {
              // 正在输入
              Row({ space: 4 }) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color('#999999')
                Text('正在思考...')
                  .fontSize(14)
                  .fontColor('#999999')
              }
            } else {
              Text(message.content)
                .fontSize(15)
                .fontColor('#000000')
                .lineHeight(22)
            }
          }
          .maxWidth('75%')
          .padding(12)
          .backgroundColor('#FFFFFF')
          .borderRadius({
            topLeft: 16,
            topRight: 16,
            bottomLeft: 4,
            bottomRight: 16
          })

          Blank()
        }
        .width('100%')
      }

      // 时间戳
      Text(message.getFormattedTime())
        .fontSize(11)
        .fontColor('#CCCCCC')
        .margin({ top: 4 })
        .alignSelf(message.role === ChatMessageRole.USER ? ItemAlign.End : ItemAlign.Start)
    }
    .width('100%')
    .margin({ bottom: 16 })
    .alignItems(message.role === ChatMessageRole.USER ? HorizontalAlign.End : HorizontalAlign.Start)
  }

  @Builder
  QuickActions() {
    Column() {
      Text('你可以问我：')
        .fontSize(13)
        .fontColor('#999999')
        .margin({ bottom: 12 })

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach([
          '帮我分析这个职位描述',
          '优化我的简历',
          '模拟面试练习',
          '薪资谈判技巧',
          '如何准备自我介绍',
          '面试常见问题'
        ], (text: string) => {
          Text(text)
            .fontSize(13)
            .fontColor('#0088FF')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#F0F8FF')
            .borderRadius(16)
            .margin({ right: 8, bottom: 8 })
            .onClick(() => {
              this.inputText = text;
              this.sendMessage();
            })
        })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  InputArea() {
    Row({ space: 12 }) {
      // 更多功能按钮
      Button() {
        Image($r('sys.symbol.plus'))
          .width(18)
          .height(18)
          .fillColor('#666666')
      }
      .width(40)
      .height(40)
      .backgroundColor('#F0F0F0')
      .borderRadius(20)
      .onClick(() => {
        // TODO: 显示更多功能
      })

      // 输入框
      TextInput({ placeholder: '输入你的问题...', text: this.inputText })
        .layoutWeight(1)
        .height(40)
        .backgroundColor('#F5F5F5')
        .borderRadius(20)
        .padding({ left: 16, right: 16 })
        .fontSize(14)
        .onChange((value: string) => {
          this.inputText = value;
        })
        .onSubmit(() => {
          this.sendMessage();
        })

      // 发送按钮
      Button() {
        if (this.isLoading) {
          LoadingProgress()
            .width(20)
            .height(20)
            .color('#FFFFFF')
        } else {
          Image($r('sys.symbol.arrow_up'))
            .width(18)
            .height(18)
            .fillColor('#FFFFFF')
        }
      }
      .width(40)
      .height(40)
      .backgroundColor(this.inputText.trim().length > 0 ? '#0088FF' : '#CCCCCC')
      .borderRadius(20)
      .enabled(this.inputText.trim().length > 0 && !this.isLoading)
      .onClick(() => {
        this.sendMessage();
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor('#FFFFFF')
  }

  @Builder
  PersonaSelectorSheet() {
    Column() {
      Text('选择AI人格')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      List({ space: 12 }) {
        ForEach(AIPersonaTypeUtil.getAllTypes(), (persona: AIPersonaType) => {
          ListItem() {
            Row() {
              // 头像
              Column() {
                Text(AIPersonaTypeUtil.getIcon(persona))
                  .fontSize(24)
              }
              .width(50)
              .height(50)
              .backgroundColor(AIPersonaTypeUtil.getColor(persona))
              .borderRadius(25)
              .justifyContent(FlexAlign.Center)
              .margin({ right: 12 })

              // 名称和描述
              Column() {
                Text(AIPersonaTypeUtil.getDisplayName(persona))
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Text(AIPersonaTypeUtil.getDescription(persona))
                  .fontSize(13)
                  .fontColor('#666666')
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              // 选中标识
              if (this.currentPersona === persona) {
                Image($r('sys.symbol.checkmark_circle_fill'))
                  .width(24)
                  .height(24)
                  .fillColor('#0088FF')
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.currentPersona === persona ? '#F0F8FF' : '#FFFFFF')
            .borderRadius(12)
            .border({
              width: this.currentPersona === persona ? 2 : 0,
              color: '#0088FF'
            })
            .onClick(() => {
              this.selectPersona(persona);
            })
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  async sendMessage(): Promise<void> {
    const text = this.inputText.trim();
    if (text.length === 0 || this.isLoading) return;

    // 添加用户消息
    const userMessage = new ChatMessage(ChatMessageRole.USER, text);
    this.messages.push(userMessage);
    this.inputText = '';

    // 添加加载消息
    const loadingMessage = ChatMessage.loadingMessage();
    this.messages.push(loadingMessage);
    this.isLoading = true;

    // 滚动到底部
    this.scrollToBottom();

    try {
      // 构建历史消息
      const history: ChatHistoryItem[] = this.messages
        .filter(m => m.status !== ChatMessageStatus.STREAMING)
        .slice(-10)
        .map(m => ({
          role: m.role,
          content: m.content
        }));

      // 调用AI服务
      let responseContent = '';
      await aiService.sendMessage(
        text,
        'general',
        history,
        (chunk: string) => {
          responseContent += chunk;
          // 更新加载消息的内容
          const index = this.messages.findIndex(m => m.id === loadingMessage.id);
          if (index !== -1) {
            this.messages[index].content = responseContent;
          }
        }
      );

      // 更新消息状态
      const index = this.messages.findIndex(m => m.id === loadingMessage.id);
      if (index !== -1) {
        this.messages[index].content = responseContent || '抱歉，我暂时无法回答这个问题。';
        this.messages[index].status = ChatMessageStatus.SENT;
      }
    } catch (error) {
      console.error('Send message error:', JSON.stringify(error));
      // 更新为错误状态
      const index = this.messages.findIndex(m => m.id === loadingMessage.id);
      if (index !== -1) {
        this.messages[index].content = '抱歉，网络连接出现问题，请稍后重试。';
        this.messages[index].status = ChatMessageStatus.FAILED;
      }
    } finally {
      this.isLoading = false;
      this.scrollToBottom();
    }
  }

  selectPersona(persona: AIPersonaType): void {
    this.currentPersona = persona;
    dataManager.setSelectedPersona(persona);
    this.showPersonaSelector = false;

    // 清空聊天并添加新的欢迎消息
    this.messages = [];
    this.messages.push(ChatMessage.welcomeMessage(persona, dataManager.userName));
  }

  clearChat(): void {
    this.messages = [];
    this.messages.push(ChatMessage.welcomeMessage(this.currentPersona, dataManager.userName));
  }

  scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollToIndex(this.messages.length - 1);
    }, 100);
  }
}
