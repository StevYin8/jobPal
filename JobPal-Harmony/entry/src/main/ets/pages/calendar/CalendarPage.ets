import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Interview, InterviewTypeUtil, InterviewStatusUtil, InterviewResultUtil, InterviewStatus, InterviewResult, Job } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct CalendarPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @Prop @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @State currentDate: Date = new Date();
  @State selectedDate: Date = new Date();
  @State interviews: Interview[] = [];
  @State todayInterviews: Interview[] = [];
  @State upcomingInterviews: Interview[] = [];
  @State calendarDays: CalendarDay[] = [];
  @State showJobPicker: boolean = false;
  @State jobs: Job[] = [];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadInterviews();
    this.buildCalendarDays();
  }

  onPageShow(): void {
    this.loadInterviews();
    this.buildCalendarDays();
  }

  onRefreshTriggerChange(): void {
    this.loadInterviews();
    this.buildCalendarDays();
  }

  loadInterviews(): void {
    this.interviews = dataManager.getAllInterviews();
    this.todayInterviews = dataManager.getTodayInterviews();
    this.upcomingInterviews = dataManager.getUpcomingInterviews();
    this.jobs = dataManager.getJobs().filter(j => !j.isArchived);
  }

  buildCalendarDays(): void {
    const year = this.currentDate.getFullYear();
    const month = this.currentDate.getMonth();

    // 获取本月第一天
    const firstDay = new Date(year, month, 1);
    // 获取本月最后一天
    const lastDay = new Date(year, month + 1, 0);

    // 获取第一天是周几（0-6，0是周日）
    const firstDayOfWeek = firstDay.getDay();

    const days: CalendarDay[] = [];

    // 上个月的占位日期
    for (let i = 0; i < firstDayOfWeek; i++) {
      const date = new Date(year, month, -firstDayOfWeek + i + 1);
      days.push({
        date: date,
        day: date.getDate(),
        isCurrentMonth: false,
        isToday: false,
        hasInterview: this.hasInterviewOnDate(date)
      });
    }

    // 本月日期
    for (let i = 1; i <= lastDay.getDate(); i++) {
      const date = new Date(year, month, i);
      const today = new Date();
      const isToday = date.getDate() === today.getDate() &&
        date.getMonth() === today.getMonth() &&
        date.getFullYear() === today.getFullYear();

      days.push({
        date: date,
        day: i,
        isCurrentMonth: true,
        isToday: isToday,
        hasInterview: this.hasInterviewOnDate(date)
      });
    }

    // 下个月的占位日期（补齐到42天，6行）
    const remaining = 42 - days.length;
    for (let i = 1; i <= remaining; i++) {
      const date = new Date(year, month + 1, i);
      days.push({
        date: date,
        day: i,
        isCurrentMonth: false,
        isToday: false,
        hasInterview: this.hasInterviewOnDate(date)
      });
    }

    this.calendarDays = days;
  }

  hasInterviewOnDate(date: Date): boolean {
    return this.interviews.some(interview => {
      const interviewDate = interview.date;
      return interviewDate.getDate() === date.getDate() &&
        interviewDate.getMonth() === date.getMonth() &&
        interviewDate.getFullYear() === date.getFullYear();
    });
  }

  getInterviewsForDate(date: Date): Interview[] {
    return this.interviews.filter(interview => {
      const interviewDate = interview.date;
      return interviewDate.getDate() === date.getDate() &&
        interviewDate.getMonth() === date.getMonth() &&
        interviewDate.getFullYear() === date.getFullYear();
    });
  }

  build() {
    Navigation() {
      Column() {
        // 月份切换 - iOS风格
        Row() {
          Button() {
            Image($r('sys.symbol.chevron_left'))
              .width(20)
              .height(20)
              .fillColor('#007AFF')
          }
          .width(44)
          .height(44)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() - 1, 1);
            this.buildCalendarDays();
          })

          Text(`${this.currentDate.getFullYear()}年${this.currentDate.getMonth() + 1}月`)
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Button() {
            Image($r('sys.symbol.chevron_right'))
              .width(20)
              .height(20)
              .fillColor('#007AFF')
          }
          .width(44)
          .height(44)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() + 1, 1);
            this.buildCalendarDays();
          })
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 8 })

        // 日历 - iOS风格
        Column() {
          // 星期标题 - iOS风格（统一颜色）
          Grid() {
            ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string) => {
              GridItem() {
                Text(day)
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .fontWeight(FontWeight.Medium)
                  .textAlign(TextAlign.Center)
              }
            })
          }
          .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
          .rowsGap(0)
          .columnsGap(0)
          .height(30)

          // 日期格子
          Grid() {
            ForEach(this.calendarDays, (calendarDay: CalendarDay) => {
              GridItem() {
                this.DayCell(calendarDay)
              }
            })
          }
          .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
          .rowsTemplate('1fr 1fr 1fr 1fr 1fr 1fr')
          .rowsGap(4)
          .columnsGap(4)
          .height(280)
        }
        .width('100%')
        .padding(12)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ left: 16, right: 16, top: 12 })

        // 选中日期的面试
        Column() {
          Text(this.formatSelectedDate())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .margin({ bottom: 12 })

          if (this.getInterviewsForDate(this.selectedDate).length === 0) {
            Column() {
              Text('当天没有面试安排')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .height(60)
            .justifyContent(FlexAlign.Center)
          } else {
            ForEach(this.getInterviewsForDate(this.selectedDate), (interview: Interview) => {
              this.InterviewItem(interview)
            }, (interview: Interview) => interview.id)
          }
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)

        // 即将进行的面试
        Column() {
          Text('即将进行')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .margin({ bottom: 12 })

          if (this.upcomingInterviews.length === 0) {
            Text('暂无即将进行的面试')
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
          } else {
            List({ space: 8 }) {
              ForEach(this.upcomingInterviews.slice(0, 5), (interview: Interview) => {
                ListItem() {
                  this.InterviewItem(interview)
                }
              }, (interview: Interview) => interview.id)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .id(`calendar-content-${this.themeVersion}`) // 添加ID以强制响应主题变化

      // 浮动添加按钮 - iOS风格
      Button() {
        Text('+')
          .fontSize(28)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
      }
      .width(56)
      .height(56)
      .backgroundColor('#007AFF')
      .borderRadius(28)
      .shadow({
        radius: 8,
        color: 'rgba(0, 122, 255, 0.4)',
        offsetX: 0,
        offsetY: 4
      })
      .position({ x: '100%', y: '100%' })
      .translate({ x: -76, y: -140 })
      .onClick(() => {
        this.showJobPicker = true;
      })
    }
    .title('日历')
    .titleMode(NavigationTitleMode.Full)
    .bindSheet($$this.showJobPicker, this.JobPickerSheet(), {
      height: SheetSize.MEDIUM,
      showClose: true,
      title: { title: '选择职位添加面试' }
    })
  }

  @Builder
  JobPickerSheet() {
    Column() {
      if (this.jobs.length === 0) {
        Column() {
          Text('📋')
            .fontSize(48)
            .margin({ bottom: 16 })

          Text('暂无职位')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .margin({ bottom: 8 })

          Text('请先在首页添加职位，再来添加面试')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .textAlign(TextAlign.Center)

          Button('去添加职位')
            .width(160)
            .height(44)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .backgroundColor('#0088FF')
            .borderRadius(22)
            .margin({ top: 24 })
            .onClick(() => {
              this.showJobPicker = false;
              router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(40)
      } else {
        List({ space: 8 }) {
          ForEach(this.jobs, (job: Job) => {
            ListItem() {
              this.JobPickerItem(job)
            }
          }, (job: Job) => job.id)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 20 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  JobPickerItem(job: Job) {
    Row() {
      // 公司首字母头像
      Column() {
        Text(job.companyName.charAt(0).toUpperCase())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(44)
      .height(44)
      .backgroundColor('#0088FF')
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      // 职位信息
      Column() {
        Text(job.companyName)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(job.position)
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .onClick(() => {
      this.showJobPicker = false;
      router.pushUrl({
        url: 'pages/dashboard/AddInterviewPage',
        params: {
          jobId: job.id,
          companyName: job.companyName,
          position: job.position
        }
      });
    })
  }


  @Builder
  DayCell(calendarDay: CalendarDay) {
    Column() {
      Text(calendarDay.day.toString())
        .fontSize(14)
        .fontColor(this.getDayTextColor(calendarDay))
        .fontWeight(calendarDay.isToday ? FontWeight.Bold : FontWeight.Normal)

      if (calendarDay.hasInterview) {
        Circle()
          .width(6)
          .height(6)
          .fill('#0088FF')
          .margin({ top: 2 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.getDayBackgroundColor(calendarDay))
    .borderRadius(8)
    .onClick(() => {
      this.selectedDate = calendarDay.date;
    })
  }

  getDayTextColor(calendarDay: CalendarDay): string {
    if (!calendarDay.isCurrentMonth) {
      return '#CCCCCC';
    }
    if (calendarDay.isToday) {
      return '#FFFFFF';
    }
    if (this.isSelectedDate(calendarDay.date)) {
      return '#0088FF';
    }
    return '#000000';
  }

  getDayBackgroundColor(calendarDay: CalendarDay): string {
    if (calendarDay.isToday) {
      return '#0088FF';
    }
    if (this.isSelectedDate(calendarDay.date)) {
      return '#E6F3FF';
    }
    return Color.Transparent.toString();
  }

  isSelectedDate(date: Date): boolean {
    return date.getDate() === this.selectedDate.getDate() &&
      date.getMonth() === this.selectedDate.getMonth() &&
      date.getFullYear() === this.selectedDate.getFullYear();
  }

  formatSelectedDate(): string {
    return `${this.selectedDate.getMonth() + 1}月${this.selectedDate.getDate()}日`;
  }

  @Builder
  InterviewItem(interview: Interview) {
    Row({ space: 16 }) {
      // 左侧日期显示 - 参考iOS设计
      Column({ space: 4 }) {
        Text(interview.date.getDate().toString())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(`${interview.date.getMonth() + 1}月`)
          .fontSize(12)
          .fontColor(AppColors.TEXT_SECONDARY)
      }
      .width(40)
      .justifyContent(FlexAlign.Center)

      // 中间面试内容
      Column({ space: 6 }) {
        // 公司名 - 面试类型
        Text(`${interview.companyName} - ${interview.getTypeDisplayName()}`)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        // 时间
        Row({ space: 4 }) {
          Text('⏰')
            .fontSize(12)
          Text(this.getTimeRange(interview))
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
        }

        // 地点（如果有）
        if (interview.location && interview.location.length > 0) {
          Row({ space: 4 }) {
            Text('📍')
              .fontSize(12)
            Text(interview.location)
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 右侧提醒图标 - 参考iOS设计
      Column() {
        Text('🔔')
          .fontSize(14)
      }
      .width(32)
      .height(32)
      .backgroundColor('rgba(76, 175, 80, 0.1)')
      .borderRadius(16)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .onClick(() => {
      router.pushUrl({
        url: 'pages/calendar/InterviewDetailPage',
        params: {
          interviewId: interview.id,
          jobId: interview.jobId
        }
      });
    })
  }

  // 获取时间范围
  getTimeRange(interview: Interview): string {
    const startTime = interview.startTime || '00:00';
    const endTime = interview.endTime || '';
    if (endTime && endTime.length > 0) {
      return `${startTime} - ${endTime}`;
    }
    return startTime;
  }

  getInterviewStatusColor(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED: return '#007AFF';
      case InterviewStatus.COMPLETED: return '#34C759';
      case InterviewStatus.CANCELED: return '#FF3B30';
      case InterviewStatus.RESCHEDULED: return '#FF9500';
      default: return '#8E8E93';
    }
  }

  getInterviewStatusBgColor(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED: return 'rgba(0, 122, 255, 0.1)';
      case InterviewStatus.COMPLETED: return 'rgba(52, 199, 89, 0.1)';
      case InterviewStatus.CANCELED: return 'rgba(255, 59, 48, 0.1)';
      case InterviewStatus.RESCHEDULED: return 'rgba(255, 149, 0, 0.1)';
      default: return 'rgba(142, 142, 147, 0.1)';
    }
  }
}

interface CalendarDay {
  date: Date;
  day: number;
  isCurrentMonth: boolean;
  isToday: boolean;
  hasInterview: boolean;
}
