import LifeLoadCore
import SwiftUI

struct InsightsTabView: View {
    @ObservedObject var model: CorosConnectionViewModel
    @ObservedObject var feedbackModel: FeedbackViewModel
    @State private var loadPeriodDays = 7
    @AppStorage("privacyMode") private var privacyMode = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            metrics
            if let recoveryTrendText {
                Label(recoveryTrendText, systemImage: "chart.line.uptrend.xyaxis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            loadSection
            connectionCard
            Spacer(minLength: 0)
        }
        .padding(18)
    }

    private var loadSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("LifeLoad · 近 \(loadPeriodDays) 天")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 4) {
                    periodButton(days: 7)
                    periodButton(days: 28)
                }
            }

            HStack(spacing: 10) {
                loadCard(
                    title: "Physical Load",
                    value: physicalLoadValue,
                    detail: physicalLoadDetail,
                    symbol: "figure.run",
                    color: .mint
                )
                loadCard(
                    title: "Mental Load",
                    value: mentalLoadValue,
                    detail: mentalLoadDetail,
                    symbol: "brain.head.profile",
                    color: .blue
                )
                loadCard(
                    title: "Total Load",
                    value: totalLoadValue,
                    detail: "近 \(loadPeriodDays) 天",
                    symbol: "gauge.with.dots.needle.67percent",
                    color: .orange
                )
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("恢复与训练负荷")
                    .font(.headline)
            }
            Spacer()
            statusBadge
        }
    }

    private var metrics: some View {
        HStack(spacing: 10) {
            metricCard(
                title: "Sleep",
                value: sleepValue,
                symbol: "bed.double.fill",
                color: .indigo
            )
            metricCard(
                title: "HRV",
                value: hrvValue,
                symbol: "waveform.path.ecg",
                color: .mint
            )
            metricCard(
                title: "Resting HR",
                value: restingHeartRateValue,
                symbol: "heart.fill",
                color: .pink
            )
            metricCard(
                title: "Recovery",
                value: recoveryValue,
                symbol: "moon.stars.fill",
                color: .purple
            )
        }
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "figure.run.circle.fill")
                    .font(.system(size: 25))
                    .foregroundStyle(.mint)

                VStack(alignment: .leading, spacing: 4) {
                    Text("COROS")
                        .font(.subheadline.weight(.semibold))
                    Text(connectionDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }

            HStack(spacing: 9) {
                Button(primaryButtonTitle) {
                    primaryAction()
                }
                .buttonStyle(.borderedProminent)
                .tint(.mint)
                .disabled(model.state.isBusy)

                if case .connected = model.state {
                    Button("断开连接") {
                        model.disconnect()
                    }
                    .buttonStyle(.bordered)
                }

                if model.state.isBusy {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer()

                if let snapshot = model.snapshot {
                    Text("更新于 \(snapshot.capturedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

        }
        .padding(14)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
    }

    private var statusBadge: some View {
        Text(model.state.label)
            .font(.caption.weight(.medium))
            .foregroundStyle(statusColor)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.12), in: Capsule())
    }

    private func metricCard(title: String, value: String, symbol: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
    }

    private func loadCard(
        title: String,
        value: String,
        detail: String,
        symbol: String,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                Spacer()
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
            }
            Text(title)
                .font(.caption.weight(.medium))
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
    }

    private func periodButton(days: Int) -> some View {
        Button("\(days) 天") {
            loadPeriodDays = days
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            loadPeriodDays == days ? Color.mint.opacity(0.18) : Color.white.opacity(0.055),
            in: Capsule()
        )
    }

    private var primaryButtonTitle: String {
        switch model.state {
        case .connected: return "刷新数据"
        case .connecting: return "等待授权…"
        case .refreshing: return "刷新中…"
        case .disconnected, .failed: return "连接 COROS"
        }
    }

    private func primaryAction() {
        if case .connected = model.state {
            model.refresh()
        } else {
            model.connectAndRefresh()
        }
    }

    private var statusColor: Color {
        switch model.state {
        case .connected: return .mint
        case .failed: return .orange
        case .connecting, .refreshing: return .blue
        case .disconnected: return .secondary
        }
    }

    private var connectionDescription: String {
        switch model.state {
        case .disconnected:
            return "连接 COROS，同步训练与恢复状态。"
        case .connecting:
            return "请在浏览器完成 COROS 授权。"
        case .refreshing:
            return "正在同步最新数据。"
        case .connected:
            return "训练与恢复数据已同步。"
        case .failed:
            return "连接未完成，请重试。"
        }
    }

    private var sleepValue: String {
        if privacyMode { return "•••" }
        guard let minutes = model.snapshot?.recovery?.sleepMinutes else { return "—" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    private var hrvValue: String {
        if privacyMode { return "•••" }
        guard let value = model.snapshot?.recovery?.hrvMilliseconds else { return "—" }
        return "\(Int(value.rounded())) ms"
    }

    private var restingHeartRateValue: String {
        if privacyMode { return "•••" }
        guard let value = model.snapshot?.recovery?.restingHeartRate else { return "—" }
        return "\(Int(value.rounded())) bpm"
    }

    private var recoveryValue: String {
        if privacyMode { return "•••" }
        guard let value = model.snapshot?.recovery?.recoveryScore else { return "—" }
        return "\(value)%"
    }

    private var loadSummary: LifeLoadSummary? {
        guard let snapshot = model.snapshot else { return nil }
        return LifeLoadSummaryCalculator().summary(
            days: loadPeriodDays,
            workouts: snapshot.recentWorkouts,
            feedback: feedbackModel.records
        )
    }

    private var baselineComparison: LoadBaselineComparison? {
        guard let snapshot = model.snapshot else { return nil }
        return LifeLoadSummaryCalculator().baselineComparison(
            workouts: snapshot.recentWorkouts,
            feedback: feedbackModel.records
        )
    }

    private var physicalLoadValue: String {
        if privacyMode { return "•••" }
        return loadSummary.map { String($0.physicalLoad) } ?? "—"
    }

    private var physicalLoadDetail: String {
        guard let summary = loadSummary else { return "等待 COROS 数据" }
        if loadPeriodDays == 7, let deviation = baselineComparison?.physicalPercent {
            return baselineText(deviation)
        }
        return "\(summary.physicalSessionCount) 次运动"
    }

    private var mentalLoadValue: String {
        if privacyMode { return "•••" }
        guard let value = loadSummary?.mentalLoad else { return "—" }
        return String(value)
    }

    private var mentalLoadDetail: String {
        guard let summary = loadSummary, summary.mentalSessionCount > 0 else { return "暂无工作反馈" }
        if loadPeriodDays == 7, let deviation = baselineComparison?.mentalPercent {
            return baselineText(deviation)
        }
        return "\(summary.mentalSessionCount) 次工作"
    }

    private var totalLoadValue: String {
        if privacyMode { return "•••" }
        return loadSummary.map { String($0.totalLoad) } ?? "—"
    }

    private func baselineText(_ deviation: Int) -> String {
        let sign = deviation > 0 ? "+" : ""
        return "较基线 \(sign)\(deviation)%"
    }

    private var recoveryTrendText: String? {
        guard !privacyMode else { return nil }
        let trend = RecoveryTrendCalculator().compareRecentSevenDaysToBaseline(model.history)
        guard trend.hasComparison else { return nil }
        var parts: [String] = []
        if let value = trend.sleepMinutesChange { parts.append("睡眠 \(signed(value)) 分钟") }
        if let value = trend.hrvPercentChange { parts.append("HRV \(signed(value))%") }
        if let value = trend.restingHeartRateChange { parts.append("静息心率 \(signed(value))") }
        return "较个人基线：" + parts.joined(separator: " · ")
    }

    private func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : String(value)
    }
}
