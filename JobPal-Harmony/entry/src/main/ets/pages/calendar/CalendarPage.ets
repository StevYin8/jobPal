import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Interview, InterviewTypeUtil, InterviewStatusUtil, InterviewResultUtil, InterviewStatus, InterviewResult, Job } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct CalendarPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @StorageLink('calendarRefreshTrigger') @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @State currentDate: Date = new Date();
  @State selectedDate: Date = new Date();
  @State interviews: Interview[] = [];
  @State todayInterviews: Interview[] = [];
  @State upcomingInterviews: Interview[] = [];
  @State calendarDays: CalendarDay[] = [];
  @State calendarRowCount: number = 6;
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

    const firstDay = new Date(year, month, 1);
    const lastDay = new Date(year, month + 1, 0);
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

    // 补齐最后一周
    const totalSoFar = days.length;
    const remainder = totalSoFar % 7;
    if (remainder > 0) {
      const needed = 7 - remainder;
      for (let i = 1; i <= needed; i++) {
        const date = new Date(year, month + 1, i);
        days.push({
          date: date,
          day: i,
          isCurrentMonth: false,
          isToday: false,
          hasInterview: this.hasInterviewOnDate(date)
        });
      }
    }

    this.calendarRowCount = days.length / 7;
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

  getWeekdayName(date: Date): string {
    const weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return weekdays[date.getDay()];
  }

  getCalendarRowsTemplate(): string {
    const rows: string[] = [];
    for (let i = 0; i < this.calendarRowCount; i++) {
      rows.push('1fr');
    }
    return rows.join(' ');
  }

  build() {
    Navigation() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Scroll() {
          Column() {
            // 月份导航
            Row() {
            Button() {
                Text('<')
                  .fontSize(16)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .fontWeight(FontWeight.Bold)
              }
              .width(36)
              .height(36)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(18)
              .onClick(() => {
                this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() - 1, 1);
                this.buildCalendarDays();
              })

              Text(`${this.currentDate.getFullYear()}年${this.currentDate.getMonth() + 1}月`)
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)

            Button() {
                Text('>')
                  .fontSize(16)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .fontWeight(FontWeight.Bold)
              }
              .width(36)
              .height(36)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(18)
              .onClick(() => {
                this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() + 1, 1);
                this.buildCalendarDays();
              })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 8 })

            // 日历卡片
            Column() {
              // 星期标题
              Row() {
                ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string) => {
                  Text(day)
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .fontWeight(FontWeight.Medium)
                    .textAlign(TextAlign.Center)
                    .layoutWeight(1)
                })
              }
              .width('100%')
              .height(32)

              // 日期网格
              Grid() {
                ForEach(this.calendarDays, (calendarDay: CalendarDay) => {
                  GridItem() {
                    this.DayCell(calendarDay)
                  }
                })
              }
              .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
              .rowsTemplate(this.getCalendarRowsTemplate())
              .rowsGap(2)
              .columnsGap(0)
              .height(this.calendarRowCount * 46)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 8, bottom: 12 })
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(16)
            .margin({ left: 16, right: 16 })
            .shadow({
              radius: 4,
              color: 'rgba(0, 0, 0, 0.04)',
              offsetX: 0,
              offsetY: 2
            })

            // 选中日期面试区域
            Column() {
              // 日期标题
              Row() {
                Text(`${this.selectedDate.getMonth() + 1}月${this.selectedDate.getDate()}日`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Text(this.getWeekdayName(this.selectedDate))
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ left: 8 })

                Blank()

                if (this.isToday(this.selectedDate)) {
                  Text('今天')
                    .fontSize(12)
                    .fontColor('#FFFFFF')
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .backgroundColor(AppColors.PRIMARY)
                    .borderRadius(10)
                }
              }
              .width('100%')

              if (this.getInterviewsForDate(this.selectedDate).length === 0) {
                // 无面试空状态
                Column({ space: 8 }) {
                  Image($r('sys.symbol.calendar_badge_checkmark'))
                    .width(36)
                    .height(36)
                    .fillColor(AppColors.PRIMARY)

                  Text('当天没有面试安排')
                    .fontSize(15)
                    .fontColor(AppColors.TEXT_SECONDARY)

                  Text('点击右下角 + 添加面试')
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')
                .padding({ top: 24, bottom: 24 })
                .margin({ top: 12 })
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
              } else {
                Column({ space: 8 }) {
                  ForEach(this.getInterviewsForDate(this.selectedDate), (interview: Interview) => {
                    this.InterviewCard(interview)
                  }, (interview: Interview) => interview.id)
                }
                .width('100%')
                .margin({ top: 12 })
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 20 })
            .alignItems(HorizontalAlign.Start)

            // 即将进行的面试
            Column() {
              Row() {
                Text('即将进行')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Blank()

                if (this.upcomingInterviews.length > 0) {
                  Text(`${this.upcomingInterviews.length}场`)
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                }
              }
              .width('100%')

              if (this.upcomingInterviews.length === 0) {
                Column({ space: 6 }) {
                  Text('📅')
                    .fontSize(28)
                  Text('暂无即将进行的面试')
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')
                .padding({ top: 20, bottom: 20 })
                .margin({ top: 12 })
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
              } else {
                Column({ space: 8 }) {
                  ForEach(this.upcomingInterviews.slice(0, 5), (interview: Interview) => {
                    this.InterviewCard(interview)
                  }, (interview: Interview) => interview.id)
                }
                .width('100%')
                .margin({ top: 12 })
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 24, bottom: 100 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)

        // 浮动添加按钮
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
        .margin({ right: 20, bottom: 20 })
        .onClick(() => {
          this.showJobPicker = true;
        })
      }
      .width('100%')
      .height('100%')
      .id(`calendar-content-${this.themeVersion}`)
    }
    .title('日历')
    .titleMode(NavigationTitleMode.Mini)
    .bindSheet($$this.showJobPicker, this.JobPickerSheet(), {
      height: SheetSize.MEDIUM,
      showClose: true,
      title: { title: '选择职位添加面试' }
    })
  }

  isToday(date: Date): boolean {
    const today = new Date();
    return date.getDate() === today.getDate() &&
      date.getMonth() === today.getMonth() &&
      date.getFullYear() === today.getFullYear();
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
      // 日期圆形背景 + 文字
      Stack() {
        if (calendarDay.isToday || (this.isSelectedDate(calendarDay.date) && calendarDay.isCurrentMonth)) {
          Circle()
            .width(34)
            .height(34)
            .fill(calendarDay.isToday ? '#0088FF' :
              (this.isSelectedDate(calendarDay.date) ? '#E0F0FF' : Color.Transparent.toString()))
        }

        Text(calendarDay.day.toString())
          .fontSize(15)
          .fontColor(this.getDayTextColor(calendarDay))
          .fontWeight(calendarDay.isToday || this.isSelectedDate(calendarDay.date) ? FontWeight.Bold : FontWeight.Normal)
      }
      .width(34)
      .height(34)

      // 面试指示点
      Circle()
        .width(5)
        .height(5)
        .fill(calendarDay.hasInterview && calendarDay.isCurrentMonth ? '#0088FF' : Color.Transparent.toString())
        .margin({ top: 2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      if (calendarDay.isCurrentMonth) {
        this.selectedDate = calendarDay.date;
      }
    })
  }

  getDayTextColor(calendarDay: CalendarDay): string {
    if (!calendarDay.isCurrentMonth) {
      return AppColors.TEXT_DISABLED;
    }
    if (calendarDay.isToday) {
      return '#FFFFFF';
    }
    if (this.isSelectedDate(calendarDay.date)) {
      return '#0088FF';
    }
    return AppColors.TEXT_PRIMARY;
  }

  isSelectedDate(date: Date): boolean {
    return date.getDate() === this.selectedDate.getDate() &&
      date.getMonth() === this.selectedDate.getMonth() &&
      date.getFullYear() === this.selectedDate.getFullYear();
  }

  @Builder
  InterviewCard(interview: Interview) {
    Row({ space: 12 }) {
      // 左侧色条
      Column()
        .width(4)
        .height(48)
        .backgroundColor(this.getInterviewAccentColor(interview))
        .borderRadius(2)

      // 日期列
      Column({ space: 2 }) {
        Text(interview.date.getDate().toString())
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(`${interview.date.getMonth() + 1}月`)
          .fontSize(11)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width(36)
      .justifyContent(FlexAlign.Center)

      // 面试详情
      Column({ space: 4 }) {
        Text(`${interview.companyName} · ${interview.getTypeDisplayName()}`)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 4 }) {
          Image($r('sys.symbol.clock'))
            .width(12)
            .height(12)
            .fillColor(AppColors.TEXT_TERTIARY)
          Text(this.getTimeRange(interview))
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
        }

        if (interview.location && interview.location.length > 0) {
          Row({ space: 4 }) {
            Text('📍')
              .fontSize(12)
            Text(interview.location)
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 箭头
      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .padding({ left: 12, right: 16, top: 14, bottom: 14 })
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .shadow({
      radius: 2,
      color: 'rgba(0, 0, 0, 0.03)',
      offsetX: 0,
      offsetY: 1
    })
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

  getInterviewAccentColor(interview: Interview): string {
    if (interview.status === InterviewStatus.COMPLETED) {
      return '#34C759';
    } else if (interview.status === InterviewStatus.CANCELED) {
      return '#FF3B30';
    } else if (interview.status === InterviewStatus.RESCHEDULED) {
      return '#FF9500';
    }
    return '#007AFF';
  }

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
