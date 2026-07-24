import LifeLoadCore
import SwiftUI

struct CalendarTabView: View {
    @ObservedObject var model: CalendarViewModel
    @ObservedObject var feedbackModel: FeedbackViewModel
    let privacyMode: Bool
    private var weekdaySymbols: [String] {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let offset = max(0, Calendar.current.firstWeekday - 1)
        return Array(symbols[offset...] + symbols[..<offset])
    }

    var body: some View {
        Group {
            if model.permission == .fullAccess {
                calendarWorkspace
            } else {
                permissionPrompt
            }
        }
        .onAppear {
            if model.permission == .fullAccess, model.events.isEmpty {
                model.refreshFromUI()
            }
        }
        .alert("Calendar 错误", isPresented: errorPresented) {
            Button("好") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "未知错误")
        }
    }

    private var permissionPrompt: some View {
        VStack(spacing: 14) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 34))
                .foregroundStyle(.mint)
            Text("连接 Apple Calendar")
                .font(.headline)
            Text("连接后查看完整日历并安排训练、工作与恢复。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("授权 Calendar", action: model.connect)
                .buttonStyle(.borderedProminent)
                .tint(.mint)
                .disabled(model.isLoading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var calendarWorkspace: some View {
        GeometryReader { proxy in
            let sidebarWidth = min(236, max(196, proxy.size.width * 0.29))
            HStack(spacing: 0) {
                upcomingSidebar
                    .frame(width: sidebarWidth)

                Divider().opacity(0.45)

                monthCalendar(
                    availableWidth: proxy.size.width - sidebarWidth - 1,
                    availableHeight: proxy.size.height
                )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private var upcomingSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Events")
                        .font(.headline)
                    Text(model.selectedDate.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: model.refreshFromUI) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .help("刷新")
            }
            .padding(.horizontal, 14)
            .frame(height: 48)

            Divider().opacity(0.35)

            if selectedDateEvents.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .foregroundStyle(.secondary)
                    Text("当天没有事件")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(selectedDateEvents) { event in
                            eventRow(event)
                        }
                    }
                    .padding(10)
                }
            }

        }
        .background(.black.opacity(0.035))
    }

    private var selectedDateEvents: [CalendarEventSnapshot] {
        model.events(on: model.selectedDate)
            .sorted { $0.startDate < $1.startDate }
    }

    private func monthCalendar(availableWidth: CGFloat, availableHeight: CGFloat) -> some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 28), spacing: 4), count: 7)
        let dayCellHeight = max(36, (availableHeight - 104) / 6)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button(action: { model.changeMonth(by: -1) }) {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)

                Text(model.displayedMonth.formatted(.dateTime.year().month(.wide)))
                    .font(.headline)
                    .frame(minWidth: 140)

                Button(action: { model.changeMonth(by: 1) }) {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.plain)

                Spacer()
                Button("今天", action: model.showToday)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .frame(height: 38)

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(weekdaySymbols, id: \.self) { weekday in
                    Text(weekday)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }

                ForEach(model.monthGridDays, id: \.self) { date in
                    dayCell(date, height: dayCellHeight)
                }
            }
            .id(Int(availableWidth.rounded()))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.black.opacity(0.012))
        .clipped()
    }

    private func dayCell(_ date: Date, height: CGFloat) -> some View {
        let dayEvents = model.events(on: date)
        let isSelected = Calendar.current.isDate(date, inSameDayAs: model.selectedDate)
        let isToday = Calendar.current.isDateInToday(date)
        let isCurrentMonth = Calendar.current.isDate(
            date,
            equalTo: model.displayedMonth,
            toGranularity: .month
        )

        return Button {
            model.selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text(date.formatted(.dateTime.day()))
                    .font(.system(size: 11, weight: isToday ? .bold : .regular, design: .rounded))
                HStack(spacing: 2) {
                    ForEach(dayEvents.prefix(3)) { event in
                        Circle()
                            .fill(event.isLifeLoadManaged ? Color.mint : Color.blue.opacity(0.8))
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .foregroundStyle(isCurrentMonth ? .primary : .tertiary)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(
                isSelected ? Color.mint.opacity(0.16) : (isToday ? Color.white.opacity(0.07) : .clear),
                in: RoundedRectangle(cornerRadius: 7)
            )
        }
        .buttonStyle(.plain)
    }

    private func eventRow(_ event: CalendarEventSnapshot) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.isLifeLoadManaged ? .mint : .blue.opacity(0.75))
                .frame(width: 3, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(privacyMode ? "日历事件" : event.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(eventTime(for: event))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if model.hasOverlap(event) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .help("与其他事件重叠")
            } else if model.hasTightTransition(event) {
                Image(systemName: "hourglass")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .help("事件之间少于 15 分钟")
            }
            Menu {
                Section("分类") {
                ForEach(EventCategory.allCases, id: \.self) { category in
                    Button(category.label) {
                        feedbackModel.updateCategory(eventID: event.id, category: category)
                    }
                }
                }
                Divider()
                Button("固定事项") {
                    feedbackModel.updateFlexibility(eventID: event.id, flexibility: .fixed)
                }
                Button("可移动") {
                    feedbackModel.updateFlexibility(eventID: event.id, flexibility: .flexible)
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: feedbackModel.flexibility(for: event) == .fixed ? "lock.fill" : "arrow.left.arrow.right")
                    Text(feedbackModel.category(for: event).label)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(8)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
    }

    private func eventTime(for event: CalendarEventSnapshot) -> String {
        if event.isAllDay { return "全天" }
        return "\(event.startDate.formatted(date: .omitted, time: .shortened))–\(event.endDate.formatted(date: .omitted, time: .shortened))"
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }
}
