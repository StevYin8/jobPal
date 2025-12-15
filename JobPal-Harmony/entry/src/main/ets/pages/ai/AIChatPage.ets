import { router } from '@kit.ArkUI';
import { ChatMessage, ChatMessageRole, ChatMessageStatus, AIPersonaType, AIPersonaTypeUtil, ChatHistoryItem, ChatSession } from '../../models/ChatMessage';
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
  @State showClearConfirm: boolean = false;
  @State showHistorySheet: boolean = false;
  @State remainingCalls: number = 10;
  @State isPro: boolean = false;
  @State showUpgradePrompt: boolean = false;
  @State chatSessions: ChatSession[] = [];
  @State currentSessionId: string = '';

  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.currentPersona = dataManager.selectedPersona;
    this.isPro = dataManager.isPro;
    this.remainingCalls = dataManager.getRemainingAICalls();
    // 加载聊天历史
    this.loadChatSessions();
    // 添加欢迎消息
    this.messages.push(ChatMessage.welcomeMessage(this.currentPersona, dataManager.userName));
    // 生成新会话ID
    this.currentSessionId = this.generateSessionId();
  }

  // 加载聊天会话列表
  loadChatSessions(): void {
    this.chatSessions = dataManager.getChatSessions();
  }

  // 生成会话ID
  generateSessionId(): string {
    return `session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
  }

  // 保存当前会话
  async saveCurrentSession(): Promise<void> {
    if (this.messages.length <= 1) return; // 只有欢迎消息不保存

    const session: ChatSession = {
      id: this.currentSessionId,
      title: this.getSessionTitle(),
      messages: this.messages,
      persona: this.currentPersona,
      createdAt: new Date(),
      updatedAt: new Date()
    };
    await dataManager.saveChatSession(session);
    this.loadChatSessions();
  }

  // 获取会话标题（取第一条用户消息的前20个字符）
  getSessionTitle(): string {
    const userMessage = this.messages.find(m => m.role === ChatMessageRole.USER);
    if (userMessage) {
      return userMessage.content.substring(0, 20) + (userMessage.content.length > 20 ? '...' : '');
    }
    return '新对话';
  }

  // 加载历史会话
  loadSession(session: ChatSession): void {
    this.currentSessionId = session.id;
    this.messages = session.messages;
    this.currentPersona = session.persona;
    this.showHistorySheet = false;
  }

  // 删除会话
  async deleteSession(sessionId: string): Promise<void> {
    await dataManager.deleteChatSession(sessionId);
    this.loadChatSessions();
  }

  build() {
    Navigation() {
      Column() {
        // 顶部导航栏 - iOS风格
        this.HeaderView()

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
      .backgroundColor('#F2F2F7')
    }
    .hideTitleBar(true)
    .bindSheet($$this.showPersonaSelector, this.PersonaSelectorSheet(), {
      height: 500,
      showClose: true
    })
    .bindSheet($$this.showUpgradePrompt, this.UpgradePromptSheet(), {
      height: 300,
      showClose: true
    })
    .bindSheet($$this.showHistorySheet, this.ChatHistorySheet(), {
      height: '70%',
      showClose: true
    })
  }

  // 顶部导航栏 - iOS风格
  @Builder
  HeaderView() {
    Row() {
      // AI头像
      Column() {
        Text(AIPersonaTypeUtil.getIcon(this.currentPersona))
          .fontSize(18)
      }
      .width(36)
      .height(36)
      .backgroundColor(AIPersonaTypeUtil.getColor(this.currentPersona))
      .borderRadius(18)
      .justifyContent(FlexAlign.Center)
      .shadow({
        radius: 4,
        color: 'rgba(0, 122, 255, 0.3)',
        offsetX: 0,
        offsetY: 2
      })

      Column() {
        Row({ space: 6 }) {
          Text('AI 求职助手')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')

          // 当前人格标签
          Text(AIPersonaTypeUtil.getDisplayName(this.currentPersona))
            .fontSize(11)
            .fontColor('#666666')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor('#F0F0F0')
            .borderRadius(8)
        }

        Text('点击切换人格')
          .fontSize(11)
          .fontColor('#8E8E93')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })
      .onClick(() => {
        this.showPersonaSelector = true;
      })

      Blank()

      // 使用次数标签（免费用户显示）
      if (!this.isPro) {
        this.UsageBadge()
      }

      // 更多菜单 - iOS风格
      Button() {
        Image($r('sys.symbol.ellipsis_circle'))
          .width(22)
          .height(22)
          .fillColor('#8E8E93')
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .bindMenu([
        {
          value: '切换人格',
          action: () => {
            this.showPersonaSelector = true;
          }
        },
        {
          value: '新建对话',
          action: () => {
            this.saveCurrentSession();
            this.startNewSession();
          }
        },
        {
          value: '聊天记录',
          action: () => {
            this.showHistorySheet = true;
          }
        },
        {
          value: '清空当前对话',
          action: () => {
            this.clearChat();
          }
        }
      ])
    }
    .width('100%')
    .height(56)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: { bottom: 0.5 }, color: '#E5E5EA' })
  }

  // 使用次数标签 - iOS风格
  @Builder
  UsageBadge() {
    Row({ space: 4 }) {
      if (dataManager.hasReachedAILimit()) {
        Image($r('sys.symbol.exclamationmark_circle_fill'))
          .width(12)
          .height(12)
          .fillColor('#FF9500')
        Text('升级Pro')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FF9500')
      } else {
        Text('✨')
          .fontSize(12)
        Text(this.remainingCalls.toString())
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#007AFF')
      }
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .backgroundColor(dataManager.hasReachedAILimit() ? 'rgba(255, 149, 0, 0.15)' : 'rgba(0, 122, 255, 0.12)')
    .borderRadius(12)
    .margin({ right: 8 })
    .onClick(() => {
      if (dataManager.hasReachedAILimit()) {
        this.showUpgradePrompt = true;
      }
    })
  }

  // 升级提示弹窗
  @Builder
  UpgradePromptSheet() {
    Column() {
      Text('👑')
        .fontSize(50)
        .margin({ top: 30, bottom: 16 })

      Text('升级到 Pro')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')
        .margin({ bottom: 8 })

      Text('您今日的免费AI对话次数已用完\n升级Pro解锁无限AI对话')
        .fontSize(15)
        .fontColor('#666666')
        .textAlign(TextAlign.Center)
        .lineHeight(22)
        .margin({ bottom: 24 })

      Button('立即升级')
        .width('80%')
        .height(44)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor('#FFD700')
        .borderRadius(22)
        .onClick(() => {
          this.showUpgradePrompt = false;
          router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
        })

      Button('稍后再说')
        .width('80%')
        .height(44)
        .fontSize(16)
        .fontColor('#666666')
        .backgroundColor(Color.Transparent)
        .margin({ top: 8 })
        .onClick(() => {
          this.showUpgradePrompt = false;
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  // 新建对话
  startNewSession(): void {
    this.messages = [];
    this.messages.push(ChatMessage.welcomeMessage(this.currentPersona, dataManager.userName));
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
          .constraintSize({ maxWidth: '80%' })
          .padding(12)
          .backgroundColor('#007AFF')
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
                  .fontColor('#8E8E93')
              }
            } else {
              Text(message.content)
                .fontSize(15)
                .fontColor('#000000')
                .lineHeight(22)
            }
          }
          .constraintSize({ maxWidth: '75%' })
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
        .fontColor('#8E8E93')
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
            .fontColor('#007AFF')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#E1F0FF')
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
    Row({ space: 8 }) {
      // 更多功能按钮 - iOS风格
      Button() {
        Text('+')
          .fontSize(20)
          .fontColor('#007AFF')
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        // TODO: 显示更多功能
      })

      // 输入框 - iOS风格
      Row() {
        TextInput({ placeholder: '输入你的问题...', text: this.inputText })
          .layoutWeight(1)
          .height(36)
          .backgroundColor(Color.Transparent)
          .fontSize(17)
          .placeholderColor('#8E8E93')
          .caretColor('#007AFF')
          .onChange((value: string) => {
            this.inputText = value;
          })
          .onSubmit(() => {
            this.sendMessage();
          })
      }
      .layoutWeight(1)
      .height(36)
      .backgroundColor('#FFFFFF')
      .borderRadius(18)
      .padding({ left: 12, right: 12 })
      .border({ width: 1, color: '#E5E5EA' })

      // 发送按钮 - iOS风格
      Button() {
        if (this.isLoading) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color('#FFFFFF')
        } else {
          Text('↑')
            .fontSize(16)
            .fontColor('#FFFFFF')
        }
      }
      .width(36)
      .height(36)
      .backgroundColor(this.inputText.trim().length > 0 ? '#007AFF' : '#C7C7CC')
      .borderRadius(18)
      .enabled(this.inputText.trim().length > 0 && !this.isLoading)
      .onClick(() => {
        this.sendMessage();
      })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor('#F2F2F7')
    .border({ width: { top: 0.5 }, color: '#C6C6C8' })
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
                Text('✓')
                  .fontSize(20)
                  .fontColor('#007AFF')
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.currentPersona === persona ? '#E1F0FF' : '#FFFFFF')
            .borderRadius(12)
            .border({
              width: this.currentPersona === persona ? 2 : 0,
              color: '#007AFF'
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

    // 检查AI使用限制
    if (!this.isPro && dataManager.hasReachedAILimit()) {
      this.showUpgradePrompt = true;
      return;
    }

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
        .map((m: ChatMessage): ChatHistoryItem => {
          return {
            role: m.role,
            content: m.content
          };
        });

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

      // 增加AI使用次数
      await dataManager.incrementAIUsage();
      this.remainingCalls = dataManager.getRemainingAICalls();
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
    this.currentSessionId = this.generateSessionId();
  }

  scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollToIndex(this.messages.length - 1);
    }, 100);
  }

  // 聊天历史弹窗 - iOS风格
  @Builder
  ChatHistorySheet() {
    Column() {
      // 标题
      Row() {
        Text('聊天记录')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')

        Blank()

        Button('清空全部')
          .height(32)
          .fontSize(14)
          .fontColor('#FF3B30')
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.chatSessions.forEach(session => {
              this.deleteSession(session.id);
            });
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 16 })

      if (this.chatSessions.length === 0) {
        // 空状态
        Column() {
          Text('💬')
            .fontSize(50)
            .margin({ bottom: 16 })

          Text('暂无聊天记录')
            .fontSize(17)
            .fontColor('#8E8E93')

          Text('开始新对话后，记录会自动保存')
            .fontSize(14)
            .fontColor('#C7C7CC')
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        // 历史记录列表
        List({ space: 8 }) {
          ForEach(this.chatSessions, (session: ChatSession) => {
            ListItem() {
              Row() {
                // 人格图标
                Column() {
                  Text(AIPersonaTypeUtil.getIcon(session.persona))
                    .fontSize(18)
                }
                .width(40)
                .height(40)
                .backgroundColor(AIPersonaTypeUtil.getColor(session.persona))
                .borderRadius(20)
                .justifyContent(FlexAlign.Center)
                .margin({ right: 12 })

                // 会话信息
                Column() {
                  Text(session.title)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#000000')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(this.formatSessionDate(session.updatedAt))
                    .fontSize(13)
                    .fontColor('#8E8E93')
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                // 消息数量
                Text(`${session.messages.length}条`)
                  .fontSize(13)
                  .fontColor('#C7C7CC')
                  .margin({ right: 8 })

                Image($r('sys.symbol.chevron_right'))
                  .width(14)
                  .height(14)
                  .fillColor('#C7C7CC')
              }
              .width('100%')
              .padding(12)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .onClick(() => {
                this.loadSession(session);
              })
            }
            .swipeAction({
              end: {
                builder: () => {
                  this.SessionSwipeAction(session.id)
                }
              }
            })
          })
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F7')
  }

  @Builder
  SessionSwipeAction(sessionId: string) {
    Row() {
      Column() {
        Image($r('sys.symbol.trash_fill'))
          .width(20)
          .height(20)
          .fillColor('#FFFFFF')
        Text('删除')
          .fontSize(12)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(70)
      .height('100%')
      .backgroundColor('#FF3B30')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.deleteSession(sessionId);
      })
    }
  }

  // 格式化会话日期
  formatSessionDate(date: Date): string {
    const now = new Date();
    const diff = now.getTime() - date.getTime();
    const days = Math.floor(diff / (1000 * 60 * 60 * 24));

    if (days === 0) {
      return `今天 ${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`;
    } else if (days === 1) {
      return '昨天';
    } else if (days < 7) {
      return `${days}天前`;
    } else {
      return `${date.getMonth() + 1}月${date.getDate()}日`;
    }
  }
}
