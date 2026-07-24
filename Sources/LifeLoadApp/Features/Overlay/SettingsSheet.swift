import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var feedbackModel: FeedbackViewModel
    @ObservedObject var corosModel: CorosConnectionViewModel
    @ObservedObject var agentConfiguration: AgentConfigurationStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pauseProactivePrompts") private var pauseProactivePrompts = false
    @AppStorage("privacyMode") private var privacyMode = false
    @AppStorage("runningGoal") private var runningGoal = ""
    @AppStorage("workGoal") private var workGoal = ""
    @AppStorage("planningStyle") private var planningStyle = "balanced"
    @AppStorage("trainingExperience") private var trainingExperience = "intermediate"
    @AppStorage("trainingLeadHours") private var trainingLeadHours = 24
    @AppStorage("wakeHour") private var wakeHour = 7
    @AppStorage("sleepHour") private var sleepHour = 23
    @AppStorage("preferredTrainingHour") private var preferredTrainingHour = 7
    @AppStorage("minimumSleepHours") private var minimumSleepHours = 7
    @AppStorage("runningGoalDate") private var runningGoalDate = Date().addingTimeInterval(90 * 86_400).timeIntervalSince1970
    @State private var confirmDeletion = false
    @State private var agentProvider: AgentProvider = .openai
    @State private var agentModel = ""
    @State private var agentBaseURL = ""
    @State private var agentAPIKey = ""
    @State private var agentGoal = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LifeLoad 设置")
                    .font(.title2.bold())
                Spacer()
                Button("完成") {
                    dismiss()
                }
            }
            .padding(18)

            Divider()

            Form {
                Section("Agent 模型") {
                    Picker("Provider", selection: $agentProvider) {
                        ForEach(AgentProvider.allCases) { provider in
                            Text(provider.displayName).tag(provider)
                        }
                    }
                    TextField("Model（必填，由服务商提供）", text: $agentModel)
                    TextField(
                        "Base URL（必填，例如 https://api.example.com/v1）",
                        text: $agentBaseURL
                    )
                    Text("LifeLoad 不内置官方模型或地址。API Key 和请求内容会发送到这里。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SecureField(
                        agentConfiguration.hasAPIKey ? "API Key（已保存，留空则不修改）" : "API Key",
                        text: $agentAPIKey
                    )
                    TextField("Agent goal", text: $agentGoal, axis: .vertical)
                        .lineLimit(2...4)
                    HStack {
                        Button("保存 Agent 配置") {
                            agentConfiguration.save(
                                provider: agentProvider,
                                model: agentModel,
                                baseURL: agentBaseURL,
                                apiKey: agentAPIKey,
                                goal: agentGoal
                            )
                            agentAPIKey = ""
                        }
                        if agentConfiguration.hasAPIKey {
                            Label("API Key 已存入 Keychain", systemImage: "lock.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let error = agentConfiguration.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("使用偏好") {
                    Toggle("暂停主动提示", isOn: $pauseProactivePrompts)
                    Toggle("隐私模式", isOn: $privacyMode)
                    Picker("计划风格", selection: $planningStyle) {
                        Text("保守").tag("conservative")
                        Text("平衡").tag("balanced")
                        Text("激进").tag("aggressive")
                    }
                    Picker("训练经验", selection: $trainingExperience) {
                        Text("初学").tag("beginner")
                        Text("中等").tag("intermediate")
                        Text("进阶").tag("advanced")
                    }
                }

                Section("目标") {
                    TextField("跑步目标", text: $runningGoal)
                    DatePicker(
                        "目标日期",
                        selection: Binding(
                            get: { Date(timeIntervalSince1970: runningGoalDate) },
                            set: { runningGoalDate = $0.timeIntervalSince1970 }
                        ),
                        displayedComponents: .date
                    )
                    TextField("主要工作目标", text: $workGoal)
                    Stepper("提前 \(trainingLeadHours) 小时准备训练", value: $trainingLeadHours, in: 1...48)
                }

                Section("常规作息") {
                    Stepper("起床 \(wakeHour):00", value: $wakeHour, in: 0...23)
                    Stepper("睡觉 \(sleepHour):00", value: $sleepHour, in: 0...23)
                    Stepper("偏好训练 \(preferredTrainingHour):00", value: $preferredTrainingHour, in: 0...23)
                    Stepper("最低睡眠 \(minimumSleepHours) 小时", value: $minimumSleepHours, in: 5...10)
                    LabeledContent("时区", value: TimeZone.current.identifier)
                }

                Section("本地数据") {
                    Button("导出数据", action: feedbackModel.exportData)
                    Button("删除所有本地数据", role: .destructive) {
                        confirmDeletion = true
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 560, height: 700)
        .onAppear {
            agentProvider = agentConfiguration.provider
            agentModel = agentConfiguration.model
            agentBaseURL = agentConfiguration.baseURL
            agentGoal = agentConfiguration.goal
        }
        .confirmationDialog("删除所有本地负荷、反馈与健康历史？", isPresented: $confirmDeletion) {
            Button("删除", role: .destructive) {
                feedbackModel.clearAllData()
                corosModel.clearDisplayedData()
                agentConfiguration.clear()
                clearPreferences()
            }
        }
    }

    private func clearPreferences() {
        for key in [
            "pauseProactivePrompts", "privacyMode", "runningGoal", "workGoal",
            "planningStyle", "trainingExperience", "trainingLeadHours", "wakeHour",
            "sleepHour", "preferredTrainingHour", "minimumSleepHours", "runningGoalDate",
            "agentProvider", "agentModel", "agentBaseURL", "agentGoal"
        ] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
