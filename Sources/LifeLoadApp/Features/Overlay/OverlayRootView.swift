import SwiftUI

struct OverlayRootView: View {
    @ObservedObject var model: OverlayViewModel
    @ObservedObject var calendarModel: CalendarViewModel
    @ObservedObject var corosModel: CorosConnectionViewModel
    @ObservedObject var feedbackModel: FeedbackViewModel
    @State private var showSettings = false
    @AppStorage("privacyMode") private var privacyMode = false

    var body: some View {
        Group {
            if model.isExpanded {
                expandedPanel
            } else {
                collapsedCapsule
            }
        }
        .animation(
            .smooth(
                duration: model.isExpanded
                    ? OverlayWindowPolicy.expansionDuration
                    : OverlayWindowPolicy.collapseDuration
            ),
            value: model.isExpanded
        )
    }

    private var collapsedCapsule: some View {
        Button(action: model.toggleExpansion) {
            HStack(spacing: 10) {
                Image(systemName: "figure.run.circle.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.mint)

                VStack(alignment: .leading, spacing: 0) {
                    Text("LifeLoad")
                        .font(.system(size: 12, weight: .semibold))
                    Text(model.capacityLabel)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if !feedbackModel.pending.isEmpty {
                    Text("\(feedbackModel.pending.count)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.orange, in: Capsule())
                }

                Text("⌘⇧Space")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)

                Image(systemName: "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(width: 286, height: 50)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var expandedPanel: some View {
        VStack(spacing: 0) {
            titleBar
            Divider().opacity(0.45)
            tabBar
            Divider().opacity(0.45)
            selectedContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(
            width: OverlayWindowPolicy.expandedWidth,
            height: OverlayWindowPolicy.expandedHeight
        )
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.13), lineWidth: 1)
        )
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "figure.run.circle.fill")
                .foregroundStyle(.mint)
            Text("LifeLoad")
                .font(.headline)

            Text(model.capacityLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.mint)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.mint.opacity(0.12), in: Capsule())

            Spacer()

            Button(action: model.toggleExpansion) {
                Image(systemName: "chevron.up")
            }
            .help("折叠")

            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
            }
            .help("设置")

            Button(action: model.hide) {
                Image(systemName: "xmark")
            }
            .help("隐藏，使用 ⌘⇧Space 重新显示")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .frame(height: 48)
        .sheet(isPresented: $showSettings) {
            SettingsSheet(
                feedbackModel: feedbackModel,
                corosModel: corosModel,
                agentConfiguration: model.agentConfiguration
            )
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(OverlayTab.allCases) { tab in
                Button {
                    model.selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbolName)
                        Text(tab.rawValue)
                        if tab == .feedback, !feedbackModel.pending.isEmpty {
                            Text("\(feedbackModel.pending.count)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(.orange, in: Capsule())
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        model.selectedTab == tab ? Color.white.opacity(0.10) : .clear,
                        in: RoundedRectangle(cornerRadius: 9)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch model.selectedTab {
        case .chat:
            ChatTabView(model: model)
        case .calendar:
            CalendarTabView(
                model: calendarModel,
                feedbackModel: feedbackModel,
                privacyMode: privacyMode
            )
        case .feedback:
            FeedbackTabView(model: feedbackModel)
        case .insights:
            InsightsTabView(model: corosModel, feedbackModel: feedbackModel)
        }
    }
}
