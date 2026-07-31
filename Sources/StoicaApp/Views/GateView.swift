import SwiftUI
import StoicaCore
import UIKit

struct GateView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var screenTime: ScreenTimeService
    @Environment(\.dismiss) private var dismiss
    @State private var justification = ""
    @State private var rebuttal = ""
    @State private var transcription = ""
    @State private var countdown = 5
    @State private var showWarning = false
    @State private var confirmationCode = String(Int.random(in: 1000...9999))
    private let engine = GateEngine()
    private let reasonEngine = ReasonRuleEngine()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                header
                Divider().overlay(.gray)
                phaseContent
                Spacer(minLength: 4)
                Button("タスクへ戻る") { model.abandonGate(); dismiss() }
                    .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
            .padding()
            .foregroundStyle(.white)
        }
        .interactiveDismissDisabled()
        .preferredColorScheme(.dark)
        .alert("未完了", isPresented: $showWarning) {
            Button("監査を続ける") {}
        } message: { Text("やるべきことを残したまま、短期的快楽を選ぼうとしています。") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "shield.fill").foregroundStyle(.red)
                Text(session?.targetName ?? "対象アプリ").font(.headline)
                Spacer()
                Text(progressText).font(.caption).monospacedDigit()
            }
            ProgressView(value: progress).tint(.red)
            Text(phaseLabel).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var phaseContent: some View {
        switch session?.phase {
        case .affirmation: affirmation
        case .todayAudit, .weekAudit: audit
        case .interval: interval
        case .justification: justificationView
        case .transcription: transcriptionView
        case .finalConfirmation: finalConfirmation
        case .cooling: cooling
        default: Text("関門を読み込んでいます…")
        }
    }

    private var affirmation: some View {
        VStack(spacing: 24) {
            Image(systemName: "figure.walk.motion").font(.system(size: 48)).foregroundStyle(.green)
            Text(affirmationMessage).font(.title2.bold()).multilineTextAlignment(.center)
            Button("誇りを持って現実に戻る") { model.abandonGate(); dismiss() }
                .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
            Button("それでも関門を続ける") { moveFromAffirmation() }
                .foregroundStyle(.secondary)
        }
    }

    private var audit: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let item = currentItem {
                Text(session?.phase == .todayAudit ? "今日の必須タスク" : "今週の必須タスク")
                    .font(.caption).foregroundStyle(.secondary)
                Text(item.title).font(.title.bold())
                if let due = item.dueAt { Label(due.formatted(), systemImage: "clock") }
                Label(item.location.isEmpty ? "場所未設定" : item.location, systemImage: "mappin")
                if !item.summary.isEmpty { Text(item.summary).foregroundStyle(.secondary) }
                HStack(spacing: 18) {
                    Button("終わらせた") { answer(true, item: item) }
                        .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
                    Button("まだやっていない") { showWarning = true; answer(false, item: item) }
                        .buttonStyle(.bordered).tint(.red).controlSize(.large)
                }
            } else {
                Text("監査対象はありません。").font(.title2.bold())
                Button("次の関門へ") { moveAfterAudits() }.buttonStyle(.bordered)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var interval: some View {
        VStack(spacing: 22) {
            Text("\(countdown)").font(.system(size: 72, weight: .black, design: .rounded)).monospacedDigit()
            Text("本当にこのまま進みますか？ 今ならまだ、今日の成長に戻れます")
                .font(.title3.bold()).multilineTextAlignment(.center)
            Button("関門を続ける") { resumeAfterInterval() }.buttonStyle(.bordered).disabled(countdown > 0)
        }
        .task {
            while countdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                countdown -= 1
            }
        }
    }

    private var justificationView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("なぜ今、使う必要があるのか").font(.title2.bold())
            Text("緊急性、期限、代替手段、今日の目標との整合性を200文字以上で説明してください。入力本文は保存しません。")
                .foregroundStyle(.secondary)
            TextEditor(text: $justification).frame(minHeight: 180).scrollContentBackground(.hidden)
                .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.gray))
            Text("\(justification.count) / 200文字").font(.caption).monospacedDigit()
            if !rebuttal.isEmpty { Text(rebuttal).foregroundStyle(.red).font(.headline) }
            Button("理由を検証する") { evaluateReason() }
                .buttonStyle(.bordered).disabled(justification.count < 200)
        }
    }

    private var transcriptionView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("一言一句、入力してください").font(.title2.bold())
            Text(expectedTranscription).padding().background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            NoPasteTextEditor(text: $transcription).frame(minHeight: 150)
                .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(transcriptionPrefixValid ? .gray : .red))
            if !transcriptionPrefixValid { Text("文字 \(firstMismatch + 1) 付近が一致しません").foregroundStyle(.red) }
            Button("完全一致を確認") { validateTranscription() }
                .buttonStyle(.bordered).disabled(transcription != expectedTranscription)
        }
    }

    private var finalConfirmation: some View {
        VStack(spacing: 22) {
            Text("最終確認").font(.largeTitle.bold())
            Text("今日 \(model.incompleteToday.count)件・今週 \(model.weekItems.filter { !$0.isCompleted }.count)件が未完了です。")
            Text("\(model.settings.policy.releaseMinutes)分を失う選択です。").foregroundStyle(.red).font(.headline)
            Button("\(model.settings.policy.releaseMinutes)分間の解放を要求する") { release() }
                .buttonStyle(.bordered).tint(.red)
        }
    }

    private var cooling: some View {
        VStack(spacing: 20) {
            ProgressView().scaleEffect(1.5)
            Text("冷却時間中です").font(.title.bold())
            Text("解除を撤回すれば、対象アプリは解放されません。")
        }
    }

    private var session: GateSession? { model.activeGate }
    private var currentItem: PlanItem? {
        guard let s = session, s.auditIndex < s.auditItemIDs.count else { return nil }
        return model.planItems.first { $0.id == s.auditItemIDs[s.auditIndex] }
    }
    private var todayIDs: Set<UUID> { Set(model.todayItems.filter { $0.requirement == .required && !$0.isCompleted }.map(\.id)) }
    private var progress: Double {
        guard let s = session else { return 0 }
        return Double(s.auditIndex + phaseOrdinal) / Double(max(1, s.auditItemIDs.count + 5))
    }
    private var progressText: String {
        guard let s = session else { return "0/0" }
        return "\(min(s.auditIndex + 1, s.auditItemIDs.count))/\(s.auditItemIDs.count)"
    }
    private var phaseOrdinal: Int {
        switch session?.phase { case .affirmation: 0; case .todayAudit: 1; case .weekAudit: 2; case .interval: 2; case .justification: 3; case .transcription: 4; default: 5 }
    }
    private var phaseLabel: String {
        switch session?.phase {
        case .affirmation: "自己肯定感ブースター"
        case .todayAudit: "今日監査"
        case .weekAudit: "週間監査"
        case .interval: "引き返しインターバル"
        case .justification: "論理的自己否定"
        case .transcription: "長文写経"
        case .finalConfirmation: "最終関門"
        default: "関門"
        }
    }
    private var affirmationMessage: String {
        AffirmationCatalog.message(index: session?.id.hashValue ?? 0, achievement: model.settings.achievement)
    }
    private var expectedTranscription: String {
        "私は自ら設定した今日の責務が未完了であることを理解しながら、長期的な成長より一時的な快楽を優先しようとしています。この選択が、私自身の目標と矛盾することを認めます。確認コード \(confirmationCode)"
    }
    private var transcriptionPrefixValid: Bool { expectedTranscription.hasPrefix(transcription) }
    private var firstMismatch: Int {
        let actual = Array(transcription), expected = Array(expectedTranscription)
        for index in 0..<min(actual.count, expected.count) where actual[index] != expected[index] { return index }
        return min(actual.count, expected.count)
    }

    private func moveFromAffirmation() {
        mutate { s in try engine.advance(&s, to: todayIDs.isEmpty ? .weekAudit : .todayAudit) }
    }
    private func answer(_ completed: Bool, item: PlanItem) {
        if completed { model.toggleCompletion(item.id) }
        mutate { s in
            try engine.recordAnswer(completed, itemID: item.id, in: &s)
            if s.auditIndex % 3 == 0 && s.auditIndex < s.auditItemIDs.count {
                try engine.advance(&s, to: .interval)
            } else if s.auditIndex >= s.auditItemIDs.count {
                try engine.advance(&s, to: .justification)
            } else {
                let nextID = s.auditItemIDs[s.auditIndex]
                let nextPhase: GatePhase = todayIDs.contains(nextID) ? .todayAudit : .weekAudit
                if s.phase != nextPhase { try engine.advance(&s, to: nextPhase) }
            }
        }
    }
    private func moveAfterAudits() { mutate { try engine.advance(&$0, to: .justification) } }
    private func resumeAfterInterval() {
        countdown = 5
        mutate { s in
            let nextID = s.auditItemIDs[s.auditIndex]
            try engine.advance(&s, to: todayIDs.contains(nextID) ? .todayAudit : .weekAudit)
        }
    }
    private func evaluateReason() {
        let result = reasonEngine.evaluate(justification)
        rebuttal = result.rebuttal
        mutate { s in
            s.rebuttalCount += 1
            let minimum = s.mode == .strict ? Strictness.level(for: model.settings.policy.strictEscapeCount).rebuttals : 1
            if s.rebuttalCount >= minimum {
                try engine.advance(&s, to: .transcription)
                justification = ""
            }
        }
    }
    private func validateTranscription() {
        do {
            try engine.validateTranscription(input: transcription, expected: expectedTranscription)
            mutate { try engine.advance(&$0, to: .finalConfirmation) }
            transcription = ""
        } catch { model.errorMessage = error.localizedDescription }
    }
    private func release() {
        let minutes = model.settings.policy.releaseMinutes
        model.completeGate(releaseMinutes: minutes)
        let until = Date.now.addingTimeInterval(TimeInterval(minutes * 60))
        screenTime.clearShieldTemporarily(until: until)
        dismiss()
    }
    private func mutate(_ operation: (inout GateSession) throws -> Void) {
        guard var value = model.activeGate else { return }
        do { try operation(&value); model.activeGate = value; model.persistGate() }
        catch { model.errorMessage = error.localizedDescription }
    }
}

private struct NoPasteTextEditor: UIViewRepresentable {
    @Binding var text: String
    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
    func makeUIView(context: Context) -> NoPasteTextView {
        let view = NoPasteTextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textColor = .white
        view.font = .preferredFont(forTextStyle: .body)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.smartQuotesType = .no
        view.smartDashesType = .no
        return view
    }
    func updateUIView(_ uiView: NoPasteTextView, context: Context) {
        if uiView.text != text { uiView.text = text }
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding var text: String
        init(text: Binding<String>) { _text = text }
        func textViewDidChange(_ textView: UITextView) { text = textView.text }
    }
}

private final class NoPasteTextView: UITextView {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)) || action == #selector(UIResponderStandardEditActions.replace(_:)) {
            return false
        }
        return super.canPerformAction(action, withSender: sender)
    }
}
