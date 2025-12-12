import { router } from '@kit.ArkUI';
import { Interview, InterviewTypeUtil, InterviewStatusUtil, InterviewResultUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct CalendarPageEntry {
  @State currentDate: Date = new Date();
  @State selectedDate: Date = new Date();
  @State interviews: Interview[] = [];
  @State todayInterviews: Interview[] = [];
  @State upcomingInterviews: Interview[] = [];
  @State calendarDays: CalendarDay[] = [];

  aboutToAppear(): void {
    this.loadInterviews();
    this.buildCalendarDays();
  }

  onPageShow(): void {
    this.loadInterviews();
    this.buildCalendarDays();
  }

  loadInterviews(): void {
    this.interviews = dataManager.getAllInterviews();
    this.todayInterviews = dataManager.getTodayInterviews();
    this.upcomingInterviews = dataManager.getUpcomingInterviews();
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
        // 月份切换
        Row() {
          Button() {
            Text('<')
              .fontSize(18)
              .fontColor('#0088FF')
          }
          .width(40)
          .height(40)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() - 1, 1);
            this.buildCalendarDays();
          })

          Text(`${this.currentDate.getFullYear()}年${this.currentDate.getMonth() + 1}月`)
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Button() {
            Text('>')
              .fontSize(18)
              .fontColor('#0088FF')
          }
          .width(40)
          .height(40)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() + 1, 1);
            this.buildCalendarDays();
          })
        }
        .width('100%')
        .padding({ left: 8, right: 8 })

        // 日历
        Column() {
          // 星期标题
          Grid() {
            ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string, index: number) => {
              GridItem() {
                Text(day)
                  .fontSize(13)
                  .fontColor(index === 0 || index === 6 ? '#FF3B30' : '#999999')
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
        .backgroundColor('#FFFFFF')
        .borderRadius(12)
        .margin({ left: 16, right: 16, top: 12 })

        // 选中日期的面试
        Column() {
          Text(this.formatSelectedDate())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')
            .margin({ bottom: 12 })

          if (this.getInterviewsForDate(this.selectedDate).length === 0) {
            Column() {
              Text('当天没有面试安排')
                .fontSize(14)
                .fontColor('#999999')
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
            .fontColor('#000000')
            .margin({ bottom: 12 })

          if (this.upcomingInterviews.length === 0) {
            Text('暂无即将进行的面试')
              .fontSize(14)
              .fontColor('#999999')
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
      .backgroundColor('#F7F7F7')
    }
    .title('日历')
    .titleMode(NavigationTitleMode.Full)
    .menus([
      {
        value: '',
        icon: '',
        action: () => {
          router.pushUrl({ url: 'pages/dashboard/AddInterviewPage' });
        }
      }
    ])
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
    Row() {
      Column() {
        Text(interview.companyName)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(interview.jobTitle)
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 2 })

        Row({ space: 8 }) {
          Text(interview.getTypeDisplayName())
            .fontSize(12)
            .fontColor('#0088FF')

          Text(interview.startTime)
            .fontSize(12)
            .fontColor('#999999')

          if (interview.location) {
            Text(interview.location)
              .fontSize(12)
              .fontColor('#999999')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(InterviewStatusUtil.getDisplayName(interview.status))
        .fontSize(11)
        .fontColor('#666666')
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor('#F0F0F0')
        .borderRadius(10)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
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
}

interface CalendarDay {
  date: Date;
  day: number;
  isCurrentMonth: boolean;
  isToday: boolean;
  hasInterview: boolean;
}
