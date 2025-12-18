import { router } from '@kit.ArkUI';
import { ChatMessage, ChatMessageRole, ChatMessageStatus, AIPersonaType, AIPersonaTypeUtil, ChatHistoryItem, ChatSession } from '../../models/ChatMessage';
import { dataManager } from '../../services/DataManager';
import { aiService } from '../../services/AIService';
import { AIThemeConfig, getThemeConfig } from '../../models/AIThemeConfig';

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
  @State remainingCalls: number = 5;
  @State isPro: boolean = false;
  @State showUpgradePrompt: boolean = false;
  @State chatSessions: ChatSession[] = [];
  @State currentSessionId: string = '';
  @State currentTheme: AIThemeConfig = getThemeConfig(AIPersonaType.EUNUCH_MODE);
  // 临时欢迎消息追踪
  private temporaryGreetingId: string = '';
  private userHasRepliedToGreeting: boolean = false;
  private welcomeTimerId: number = -1;
  // 免费用户每月限制
  private readonly freeMonthlyLimit: number = 5;

  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.currentPersona = dataManager.selectedPersona;
    this.currentTheme = getThemeConfig(this.currentPersona);
    this.isPro = dataManager.isPro;
    this.remainingCalls = dataManager.getRemainingAICalls();
    // 加载聊天历史
    this.loadChatSessions();
    // 生成新会话ID
    this.currentSessionId = this.generateSessionId();
    // 流式显示欢迎消息
    this.streamWelcomeMessage();
  }

  aboutToDisappear(): void {
    // 离开页面时，如果用户没有回复临时欢迎消息，则删除它
    if (this.temporaryGreetingId && !this.userHasRepliedToGreeting) {
      const index = this.messages.findIndex(m => m.id === this.temporaryGreetingId);
      if (index !== -1) {
        this.messages.splice(index, 1);
      }
    }
    // 清除定时器
    if (this.welcomeTimerId !== -1) {
      clearInterval(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }
    this.temporaryGreetingId = '';
    this.userHasRepliedToGreeting = false;
  }

  // 流式显示欢迎消息（逐字输出效果）- 支持随机变体
  streamWelcomeMessage(): void {
    // 随机选择欢迎消息变体（1-3）
    const variation = Math.floor(Math.random() * 3) + 1;
    const fullContent = AIPersonaTypeUtil.getWelcomeMessage(this.currentPersona, dataManager.userName, variation);
    const welcomeMessage = new ChatMessage(
      ChatMessageRole.ASSISTANT,
      '',
      undefined,
      undefined,
      ChatMessageStatus.STREAMING
    );
    this.messages.push(welcomeMessage);
    this.temporaryGreetingId = welcomeMessage.id;
    this.userHasRepliedToGreeting = false;

    const characters = fullContent.split('');
    let currentIndex = 0;
    const charCount = characters.length;
    
    // 根据内容长度调整打字速度
    let baseDelay = 35; // 基础延迟35ms
    if (charCount > 100) {
      baseDelay = 25; // 长内容加快速度
    }

    // 使用定时器逐字输出
    this.welcomeTimerId = setInterval(() => {
      if (currentIndex < characters.length) {
        const msgIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
        if (msgIndex !== -1) {
          const updatedMsg = this.messages[msgIndex];
          updatedMsg.content += characters[currentIndex];
          
          // 触发UI更新
          this.messages = [...this.messages.slice(0, msgIndex), updatedMsg, ...this.messages.slice(msgIndex + 1)];
        }
        
        // 标点符号后增加停顿
        const char = characters[currentIndex];
        let delay = baseDelay;
        if ('，。！？,.!?;；'.includes(char)) {
          delay = 100; // 标点后停顿100ms
        } else if (char === '\n') {
          delay = 150; // 换行后停顿150ms
        }
        
        currentIndex++;
        
        // 如果不是最后一个字符，设置下一次延迟
        if (currentIndex < characters.length) {
          clearInterval(this.welcomeTimerId);
          this.welcomeTimerId = setTimeout(() => {
            this.welcomeTimerId = setInterval(() => {
              if (currentIndex < characters.length) {
                const msgIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
                if (msgIndex !== -1) {
                  const updatedMsg = this.messages[msgIndex];
                  updatedMsg.content += characters[currentIndex];
                  this.messages = [...this.messages.slice(0, msgIndex), updatedMsg, ...this.messages.slice(msgIndex + 1)];
                }
                currentIndex++;
              } else {
                // 完成
                const msgIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
                if (msgIndex !== -1) {
                  const updatedMsg = this.messages[msgIndex];
                  updatedMsg.status = ChatMessageStatus.SENT;
                  this.messages = [...this.messages.slice(0, msgIndex), updatedMsg, ...this.messages.slice(msgIndex + 1)];
                }
                clearInterval(this.welcomeTimerId);
                this.welcomeTimerId = -1;
              }
            }, baseDelay) as number;
          }, delay - baseDelay) as number;
        }
      } else {
        // 完成后标记为已发送
        const msgIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
        if (msgIndex !== -1) {
          const updatedMsg = this.messages[msgIndex];
          updatedMsg.status = ChatMessageStatus.SENT;
          this.messages = [...this.messages.slice(0, msgIndex), updatedMsg, ...this.messages.slice(msgIndex + 1)];
        }
        clearInterval(this.welcomeTimerId);
        this.welcomeTimerId = -1;
      }
    }, baseDelay) as number;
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
          // 顶部用户信息和AI介绍
          ListItem() {
            this.ChatHeaderView()
          }

          ForEach(this.messages, (message: ChatMessage) => {
            ListItem() {
              this.MessageBubble(message)
            }
          }, (message: ChatMessage) => message.id + '_' + message.status + '_' + message.content.length.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onScrollIndex(() => {
          // 滚动到底部
        })

        // 免费用户使用次数提示（底部显示）
        if (!this.isPro) {
          this.UsageLimitBanner()
        }

        // 输入区域
        this.InputArea()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#FFFFFF')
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

  // 顶部导航栏 - 根据人格主题显示不同样式
  @Builder
  HeaderView() {
    Column() {
      // 第一行：人格图标 + 标题 + 使用次数 + 三点菜单
      Row() {
        // 左侧人格图标
        Column() {
          Text(this.currentTheme.badgeIcon)
            .fontSize(16)
        }
        .width(32)
        .height(32)
        .backgroundColor(this.currentTheme.headerBackgroundColor)
        .borderRadius(16)
        .justifyContent(FlexAlign.Center)

        // 标题和人格emoji
        Row({ space: 4 }) {
          Text('AI 求职助手')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')

          Text(this.currentTheme.badgeIcon)
            .fontSize(14)
        }
        .margin({ left: 8 })

        Blank()

        // 使用次数标签（免费用户显示）
        if (!this.isPro) {
          this.UsageBadge()
        }

        // 更多菜单按钮
        Button() {
          Text('•••')
            .fontSize(16)
            .fontColor('#8E8E93')
        }
        .width(32)
        .height(32)
        .backgroundColor('#F5F5F5')
        .borderRadius(16)
        .bindMenu([
          {
            value: '切换人格',
            action: () => {
              console.info('AIChatPage: menu - switch persona clicked, current value: ' + this.showPersonaSelector);
              this.showPersonaSelector = !this.showPersonaSelector;
              console.info('AIChatPage: menu - switch persona clicked, new value: ' + this.showPersonaSelector);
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
      .height(44)
      .padding({ left: 16, right: 16 })

      // 第二行：人格标签（可点击切换）- 左对齐
      Row({ space: 6 }) {
        Text(this.currentTheme.badgeIcon)
          .fontSize(12)

        Text(AIPersonaTypeUtil.getDisplayName(this.currentPersona))
          .fontSize(13)
          .fontColor(this.currentTheme.primaryColor)

        Text('点击切换')
          .fontSize(11)
          .fontColor('#C0C0C0')
      }
      .padding({ left: 16, right: 16, top: 4, bottom: 8 })
      .width('100%')
      .justifyContent(FlexAlign.Start)
      .onClick(() => {
        console.info('AIChatPage: persona switch button clicked, current value: ' + this.showPersonaSelector);
        this.showPersonaSelector = !this.showPersonaSelector;
        console.info('AIChatPage: persona switch button clicked, new value: ' + this.showPersonaSelector);
      })
    }
    .width('100%')
    .backgroundColor(this.currentTheme.headerBackgroundColor)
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
      console.info('AIChatPage: UsageBadge clicked, hasReachedLimit: ' + dataManager.hasReachedAILimit());
      if (dataManager.hasReachedAILimit()) {
        console.info('AIChatPage: showing upgrade prompt, current value: ' + this.showUpgradePrompt);
        this.showUpgradePrompt = !this.showUpgradePrompt;
        console.info('AIChatPage: showing upgrade prompt, new value: ' + this.showUpgradePrompt);
      }
    })
  }

  // 免费用户使用次数提示横幅
  @Builder
  UsageLimitBanner() {
    Row({ space: 8 }) {
      if (dataManager.hasReachedAILimit()) {
        // 次数用完 - 显示升级提示
        Text('⚠️')
          .fontSize(14)
        Text('本月免费次数已用完')
          .fontSize(13)
          .fontColor('#FF9500')
        Blank()
        Text('升级 Pro →')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FF9500')
      } else {
        // 显示剩余次数
        Text('💡')
          .fontSize(14)
        Text(`本月剩余 ${this.remainingCalls}/${this.freeMonthlyLimit} 次免费对话`)
          .fontSize(13)
          .fontColor('#8E8E93')
        Blank()
        Text('升级无限 →')
          .fontSize(12)
          .fontColor('#007AFF')
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .backgroundColor(dataManager.hasReachedAILimit() ? '#FFF8E1' : '#F5F5F7')
    .onClick(() => {
      console.info('AIChatPage: UsageLimitBanner clicked, current value: ' + this.showUpgradePrompt);
      this.showUpgradePrompt = !this.showUpgradePrompt;
      console.info('AIChatPage: UsageLimitBanner clicked, new value: ' + this.showUpgradePrompt);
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

      Text('您本月的免费AI对话次数已用完\n升级Pro解锁无限AI对话')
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
    // 清除之前的定时器
    if (this.welcomeTimerId !== -1) {
      clearInterval(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }
    this.messages = [];
    this.currentSessionId = this.generateSessionId();
    // 流式显示新的欢迎消息
    this.streamWelcomeMessage();
  }

  // 聊天页面顶部 - 显示用户头像（删除AI人格介绍气泡）
  @Builder
  ChatHeaderView() {
    Column() {
      // 用户头像
      Column() {
        // 使用用户名首字母作为头像
        Text(dataManager.userName ? dataManager.userName.substring(0, 1).toUpperCase() : '我')
          .fontSize(32)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
      }
      .width(80)
      .height(80)
      .backgroundColor(this.currentTheme.primaryColor)
      .borderRadius(40)
      .justifyContent(FlexAlign.Center)
      .margin({ top: 20, bottom: 24 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  MessageBubble(message: ChatMessage) {
    Column() {
      if (message.role === ChatMessageRole.USER) {
        // 用户消息 - 右侧显示
        Row() {
          Blank()

          Column() {
            Text(message.content)
              .fontSize(15)
              .fontColor('#000000')
              .lineHeight(22)
          }
          .constraintSize({ maxWidth: '80%' })
          .padding(12)
          .backgroundColor('#F5F5F5')
          .borderRadius(16)
        }
        .width('100%')
      } else {
        // AI消息 - 根据人格主题显示不同样式
        Row() {
          // 左侧小圆点装饰（使用主题颜色）
          Column() {
            Circle()
              .width(8)
              .height(8)
              .fill(this.currentTheme.primaryColor)
          }
          .width(20)
          .height('100%')
          .justifyContent(FlexAlign.Start)
          .padding({ top: 12 })

          Column() {
            if (message.status === ChatMessageStatus.STREAMING && message.content.length === 0) {
              // 正在输入，还没有内容
              Row({ space: 4 }) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.currentTheme.primaryColor)
                Text('正在思考...')
                  .fontSize(14)
                  .fontColor('#8E8E93')
              }
            } else {
              Text(message.content)
                .fontSize(15)
                .fontColor(this.currentTheme.bubbleTextColor)
                .lineHeight(22)
            }
          }
          .constraintSize({ maxWidth: '85%' })
          .padding(12)
          .backgroundColor(this.currentTheme.bubbleBackgroundColor)
          .borderRadius(this.currentTheme.bubbleCornerRadius)
          .border({
            width: this.currentTheme.bubbleBorderWidth,
            color: this.currentTheme.bubbleBorderColor
          })

          Blank()
        }
        .width('100%')
      }
    }
    .width('100%')
    .margin({ bottom: 12 })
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
    Row({ space: 12 }) {
      // 输入框 - iOS风格，圆角矩形
      Row() {
        TextInput({ placeholder: '输入你的问题...', text: this.inputText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor(Color.Transparent)
          .fontSize(16)
          .placeholderColor('#C0C0C0')
          .caretColor('#007AFF')
          .onChange((value: string) => {
            this.inputText = value;
          })
          .onSubmit(() => {
            this.sendMessage();
          })
      }
      .layoutWeight(1)
      .height(44)
      .backgroundColor('#FFFFFF')
      .borderRadius(22)
      .padding({ left: 16, right: 16 })
      .border({ width: 1, color: '#E8E8E8' })

      // 发送按钮 - iOS风格圆形上箭头
      Button() {
        if (this.isLoading) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color('#666666')
        } else {
          Text('↑')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#666666')
        }
      }
      .width(36)
      .height(36)
      .backgroundColor('#F0F0F0')
      .borderRadius(18)
      .enabled(!this.isLoading)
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
      console.info('AIChatPage: sendMessage - AI limit reached, showing upgrade prompt');
      this.showUpgradePrompt = !this.showUpgradePrompt;
      return;
    }

    // 标记用户已回复临时欢迎消息
    if (this.temporaryGreetingId) {
      this.userHasRepliedToGreeting = true;
      this.temporaryGreetingId = '';
    }

    // 添加用户消息
    const userMessage = new ChatMessage(ChatMessageRole.USER, text);
    this.messages.push(userMessage);
    this.inputText = '';

    // 添加加载消息
    const loadingMessage = ChatMessage.loadingMessage();
    const loadingMessageId = loadingMessage.id;
    this.messages.push(loadingMessage);
    this.isLoading = true;
    console.info('AIChatPage: loadingMessage added with id=' + loadingMessageId);

    // 滚动到底部
    this.scrollToBottom();

    // 设置超时计时器（60秒）
    const timeoutId = setTimeout(() => {
      if (this.isLoading) {
        console.warn('AIChatPage: AI response timeout after 60 seconds');
        const index = this.messages.findIndex(m => m.id === loadingMessage.id);
        if (index !== -1) {
          const updatedMessage = this.messages[index];
          updatedMessage.content = '请求超时，请稍后重试。';
          updatedMessage.status = ChatMessageStatus.FAILED;
          this.messages = [...this.messages.slice(0, index), updatedMessage, ...this.messages.slice(index + 1)];
        }
        this.isLoading = false;
      }
    }, 60000);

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
      console.info('AIChatPage: calling aiService.sendMessage');
      const responseContent = await aiService.sendMessage(
        text,
        'general',
        history,
        undefined
      );

      console.info('AIChatPage: aiService.sendMessage completed, responseContent length=' + responseContent.length);
      console.info('AIChatPage: looking for message with id=' + loadingMessageId);
      console.info('AIChatPage: current messages count=' + this.messages.length);
      console.info('AIChatPage: message ids=' + this.messages.map(m => m.id).join(','));

      // 更新消息状态 - 直接修改数组并重新赋值触发UI更新
      const index = this.messages.findIndex(m => m.id === loadingMessageId);
      console.info('AIChatPage: found message at index=' + index);
      if (index !== -1) {
        // 直接创建新数组，替换目标消息
        const updatedMessages: ChatMessage[] = [];
        for (let i = 0; i < this.messages.length; i++) {
          if (i === index) {
            const newMessage = new ChatMessage(
              ChatMessageRole.ASSISTANT,
              responseContent || '抱歉，我暂时无法回答这个问题。',
              loadingMessageId,
              new Date(),
              ChatMessageStatus.SENT
            );
            updatedMessages.push(newMessage);
            console.info('AIChatPage: created new message with content length=' + newMessage.content.length);
          } else {
            updatedMessages.push(this.messages[i]);
          }
        }
        this.messages = updatedMessages;
        console.info('AIChatPage: message updated to SENT status, new messages count=' + this.messages.length);
        console.info('AIChatPage: updated content preview=' + (responseContent ? responseContent.substring(0, 50) : 'empty'));
      } else {
        console.error('AIChatPage: could not find loading message to update, adding as new message');
        // 如果找不到，直接添加新消息
        const newMessage = new ChatMessage(
          ChatMessageRole.ASSISTANT,
          responseContent || '抱歉，我暂时无法回答这个问题。',
          undefined,
          new Date(),
          ChatMessageStatus.SENT
        );
        this.messages = [...this.messages, newMessage];
        console.info('AIChatPage: added new message instead');
      }

      // 增加AI使用次数
      await dataManager.incrementAIUsage();
      this.remainingCalls = dataManager.getRemainingAICalls();
    } catch (error) {
      console.error('Send message error:', JSON.stringify(error));
      // 更新为错误状态 - 使用数组替换触发UI更新
      const index = this.messages.findIndex(m => m.id === loadingMessage.id);
      if (index !== -1) {
        const updatedMessage = this.messages[index];
        updatedMessage.content = '抱歉，网络连接出现问题，请稍后重试。';
        updatedMessage.status = ChatMessageStatus.FAILED;
        this.messages = [...this.messages.slice(0, index), updatedMessage, ...this.messages.slice(index + 1)];
      }
    } finally {
      // 清除超时计时器
      clearTimeout(timeoutId);
      this.isLoading = false;
      this.scrollToBottom();
    }
  }

  selectPersona(persona: AIPersonaType): void {
    // 清除之前的定时器
    if (this.welcomeTimerId !== -1) {
      clearInterval(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }

    this.currentPersona = persona;
    this.currentTheme = getThemeConfig(persona);
    dataManager.setSelectedPersona(persona);
    this.showPersonaSelector = false;

    // 清空聊天并流式显示新的欢迎消息
    this.messages = [];
    this.currentSessionId = this.generateSessionId();
    this.streamWelcomeMessage();
  }

  clearChat(): void {
    // 清除之前的定时器
    if (this.welcomeTimerId !== -1) {
      clearInterval(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }
    this.messages = [];
    this.currentSessionId = this.generateSessionId();
    this.streamWelcomeMessage();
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
