import SwiftUI

struct ChatTabView: View {
    @ObservedObject var model: OverlayViewModel
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 12) {
            ScrollView {
                LazyVStack(spacing: 10) {
                    capacityCard

                    ForEach(model.chatMessages) { message in
                        messageBubble(message)
                    }

                    if model.isAgentResponding {
                        HStack {
                            ProgressView()
                                .controlSize(.small)
                            Text("LifeLoad 正在思考…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding(16)
            }

            if let error = model.agentErrorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            composer
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
    }

    private var capacityCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(.mint.opacity(0.14))
                Image(systemName: "waveform.path.ecg")
                    .foregroundStyle(.mint)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text("当前容量：\(model.capacityLabel)")
                    .font(.subheadline.weight(.semibold))
            }
            Spacer()
        }
        .padding(12)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.author == .user { Spacer(minLength: 80) }

            VStack(alignment: .leading, spacing: 8) {
                Text(message.text)
                    .font(.system(size: 13))

                ForEach(message.proposals) { proposal in
                    proposalCard(proposal)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                message.author == .user ? Color.blue.opacity(0.72) : Color.white.opacity(0.07),
                in: RoundedRectangle(cornerRadius: 12)
            )

            if message.author == .agent { Spacer(minLength: 80) }
        }
    }

    private func proposalCard(_ proposal: AgentScheduleProposal) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(proposal.title)
                .font(.caption.weight(.semibold))
            Text(
                "\(proposal.startAt.formatted(date: .abbreviated, time: .shortened)) · \(proposal.durationMinutes) 分钟"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
            Text(proposal.reason)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Button(
                model.acceptedProposalIDs.contains(proposal.id) ? "已安排" : "确认添加到日历"
            ) {
                model.accept(proposal)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(model.acceptedProposalIDs.contains(proposal.id))
        }
        .padding(9)
        .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Ask LifeLoad…", text: $draft)
                .textFieldStyle(.plain)
                .onSubmit(send)

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.caption.bold())
                    .frame(width: 28, height: 28)
                    .background(.blue, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(
                draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || model.isAgentResponding
            )
        }
        .padding(.leading, 13)
        .padding(.trailing, 7)
        .frame(height: 44)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.10)))
    }

    private func send() {
        model.send(draft)
        draft = ""
    }
}
