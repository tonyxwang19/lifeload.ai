import LifeLoadCore
import SwiftUI

struct FeedbackTabView: View {
    @ObservedObject var model: FeedbackViewModel
    @State private var morningSaved = false
    @State private var savedPreviews: [String: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.4)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if !morningSaved {
                        MorningCheckInCard(model: model) {
                            morningSaved = true
                        }
                    }

                    if morningSaved || !model.recentlySaved.isEmpty || !savedPreviews.isEmpty {
                        savedEventTiles
                    }

                    if activePending.isEmpty {
                        ForEach(activePreviewRequests) { request in
                            FeedbackRequestCard(
                                request: request,
                                model: model,
                                isPreview: true,
                                onPreviewSaved: { result in
                                    savedPreviews[request.id] = result
                                }
                            )
                        }
                    } else {
                        ForEach(activePending) { request in
                            FeedbackRequestCard(request: request, model: model)
                        }
                    }
                }
                .padding(14)
            }
        }
        .alert("反馈保存失败", isPresented: errorPresented) {
            Button("好") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "未知错误")
        }
    }

    private var activePending: [FeedbackRequest] {
        model.pending.filter { request in
            !model.recentlySaved.contains(where: { $0.id == request.id })
        }
    }

    private var activePreviewRequests: [FeedbackRequest] {
        previewRequests.filter { savedPreviews[$0.id] == nil }
    }

    private var savedEventTiles: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                if morningSaved {
                    CompactFeedbackTile(
                        title: "晨间状态",
                        subtitle: "已保存",
                        systemImage: "sun.max.fill",
                        action: { morningSaved = false }
                    )
                }
                ForEach(model.recentlySaved) { tile in
                    CompactFeedbackTile(
                        title: tile.title,
                        subtitle: tile.savedAt.formatted(date: .omitted, time: .shortened),
                        systemImage: "checkmark.circle.fill"
                    )
                }
                ForEach(previewRequests.filter { savedPreviews[$0.id] != nil }) { request in
                    CompactFeedbackTile(
                        title: request.eventTitle,
                        subtitle: savedPreviews[request.id] ?? "已保存",
                        systemImage: "checkmark.circle.fill",
                        action: { savedPreviews[request.id] = nil }
                    )
                }
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .topLeading)))
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Feedback")
                    .font(.headline)
                if !model.pending.isEmpty {
                    Text("\(model.pending.count) 个事件待反馈")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if model.isLoading { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private var previewRequests: [FeedbackRequest] {
        let now = Date()
        return [
            FeedbackRequest(
                event: CalendarEventSnapshot(
                    id: "preview-run",
                    title: "Morning Run",
                    startDate: now.addingTimeInterval(-3_000),
                    endDate: now.addingTimeInterval(-300),
                    calendarTitle: "Training",
                    isAllDay: false,
                    isLifeLoadManaged: false
                ),
                category: .training
            ),
            FeedbackRequest(
                event: CalendarEventSnapshot(
                    id: "preview-work",
                    title: "Project Work",
                    startDate: now.addingTimeInterval(-5_700),
                    endDate: now.addingTimeInterval(-300),
                    calendarTitle: "Work",
                    isAllDay: false,
                    isLifeLoadManaged: false
                ),
                category: .work
            )
        ]
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }
}

private struct FeedbackRequestCard: View {
    let request: FeedbackRequest
    @ObservedObject var model: FeedbackViewModel
    let isPreview: Bool
    let onPreviewSaved: ((String) -> Void)?
    @State private var physicalRPE: Int
    @State private var mentalRPE: Int
    @State private var category: EventCategory
    @State private var isDeferred = false
    @AppStorage("privacyMode") private var privacyMode = false

    init(
        request: FeedbackRequest,
        model: FeedbackViewModel,
        isPreview: Bool = false,
        onPreviewSaved: ((String) -> Void)? = nil
    ) {
        self.request = request
        self.model = model
        self.isPreview = isPreview
        self.onPreviewSaved = onPreviewSaved
        _physicalRPE = State(initialValue: request.category == .training ? 5 : 0)
        _mentalRPE = State(initialValue: request.category == .work || request.category == .meeting ? 5 : 0)
        _category = State(initialValue: request.category)
    }

    var body: some View {
        formCard
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading)))
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(privacyMode ? "日历事件" : request.eventTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(request.endDate.formatted(.dateTime.month(.abbreviated).day())) · \(request.durationMinutes) 分钟")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                categoryPicker
            }

            if isDeferred {
                HStack {
                    Text("已保留，稍后再回答")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("继续填写") { isDeferred = false }
                        .buttonStyle(.link)
                }
            } else {
                rpeRow("Physical RPE", value: $physicalRPE, color: .mint)
                rpeRow("Mental RPE", value: $mentalRPE, color: .blue)

                HStack {
                    Button("稍后回答") { isDeferred = true }
                        .buttonStyle(.bordered)
                    Button("跳过") {
                        if isPreview {
                            onPreviewSaved?("已跳过")
                        } else {
                            model.skip(request)
                        }
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Button("保存反馈") {
                        if isPreview {
                            onPreviewSaved?("Physical 与 Mental 已记录")
                        } else {
                            model.submitDualLoad(
                                request: request,
                                physicalRPE: physicalRPE,
                                mentalRPE: mentalRPE
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.mint)
                }
            }
        }
        .padding(13)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private func rpeRow(_ title: String, value: Binding<Int>, color: Color) -> some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.caption.weight(.medium))
                .frame(width: 88, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0) }
                ),
                in: 0...10,
                step: 1
            )
            Text("\(value.wrappedValue)")
                .font(.system(.body, design: .rounded).bold())
                .frame(width: 22)
        }
    }

    private var categoryPicker: some View {
        Picker("分类", selection: $category) {
            ForEach(EventCategory.allCases, id: \.self) { category in
                Text(category.label).tag(category)
            }
        }
        .labelsHidden()
        .frame(width: 118)
        .onChange(of: category) { _, newValue in
            if !isPreview {
                model.updateCategory(eventID: request.eventID, category: newValue)
            }
        }
    }
}

private struct MorningCheckInCard: View {
    @ObservedObject var model: FeedbackViewModel
    let onSaved: () -> Void
    @State private var energy = 5
    @State private var stress = 5
    @State private var soreness = 5
    @State private var sleepQuality = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("晨间状态")
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            checkInRow("精力", value: $energy)
            checkInRow("压力", value: $stress)
            checkInRow("酸痛", value: $soreness)
            checkInRow("睡眠质量", value: $sleepQuality)
            HStack {
                Spacer()
                Button("保存晨间状态") {
                    model.saveMorningCheckIn(
                        energy: energy,
                        stress: stress,
                        soreness: soreness,
                        sleepQuality: sleepQuality
                    )
                    onSaved()
                }
                .buttonStyle(.borderedProminent)
                .tint(.mint)
            }
        }
        .padding(13)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private func checkInRow(_ title: String, value: Binding<Int>) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.medium))
                .frame(width: 72, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0) }
                ),
                in: 0...10,
                step: 1
            )
            Text("\(value.wrappedValue)")
                .font(.system(.body, design: .rounded).bold())
                .frame(width: 24)
        }
    }
}

private struct CompactFeedbackTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var action: (() -> Void)?

    var body: some View {
        Group {
            if let action {
                Button(action: action) { content }
                    .buttonStyle(.plain)
                    .help("点击重新填写")
            } else {
                content
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.mint)
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(width: 118, height: 82, alignment: .topLeading)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(.mint.opacity(0.35), lineWidth: 1)
        )
    }
}
