import AppKit
import SwiftUI

private let earningsCurrency = Decimal.FormatStyle.Currency(code: "CNY", locale: Locale(identifier: "zh_CN"))
    .precision(.fractionLength(2))

struct TryEarningsView: View {
    var masksAmountsByDefault = false

    @EnvironmentObject private var theme: ThemeManager
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TryPayroll.storageKey) private var savedPayroll = Data()
    @AppStorage(TryPaycheckEstimate.storageKey) private var savedPaycheckEstimate = Data()
    @State private var showsCashSpread = false
    @State private var showsMonthAmount = false
    @State private var showsTodayAmount = false

    private var isTodayAmountMasked: Bool { masksAmountsByDefault && !showsTodayAmount }

    var body: some View {
        let payroll = TryPayroll(stored: savedPayroll)
        Group {
            if payroll.isConfigured {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let snapshot = payroll.snapshot(at: context.date)
                    if snapshot.phase == .calendarUnavailable {
                        EmptyWorkspaceState(icon: "calendar.badge.exclamationmark", title: "调休日历待更新",
                            detail: "更新 D板以获取当年的放假和补班安排。")
                            .workspaceSurface(radius: 18)
                            .padding(28)
                    } else {
                        dashboard(snapshot, at: context.date)
                    }
                }
            } else {
                EmptyWorkspaceState(icon: "yensign.circle", title: "设置你的月薪",
                    detail: "按杭州工作时间自动累计今日和本月收入。",
                    actionTitle: "设置月薪", action: showSettings)
                    .workspaceSurface(radius: 18)
                    .padding(28)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            guard masksAmountsByDefault,
                  (notification.object as? NSWindow)?.identifier == TryEarningsWindowController.windowIdentifier else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                showsTodayAmount = false
                showsMonthAmount = false
                showsCashSpread = false
            }
        }
    }

    private func dashboard(_ snapshot: TryPayroll.Snapshot, at date: Date) -> some View {
        let breakdown = TryCashBreakdown(amount: snapshot.today)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                todayCard(snapshot, pieces: breakdown.visiblePieces)
                monthCard(snapshot, at: date)
                Button("收入设置", action: showSettings)
                    .demandButtonStyle(WorkspaceActionStyle())
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(showsCashSpread)
        .overlay {
            if showsCashSpread {
                cashOverlay(breakdown)
                    .transition(.opacity)
            }
        }
    }

    private func todayCard(_ snapshot: TryPayroll.Snapshot, pieces: [TryCashPiece]) -> some View {
        HStack(spacing: 12) {
            Button(action: activateTodayAmount) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("今日收入").dboardFont(size: 15, weight: .medium)
                    if isTodayAmountMasked {
                        maskedAmount(size: 48).foregroundStyle(theme.current.accentPrimary)
                    } else {
                        TryRollingAmount(amount: snapshot.today, sizes: [58, 44, 32, 24])
                            .foregroundStyle(theme.current.accentPrimary)
                    }
                    averagePay(snapshot)
                    payrollStatus(snapshot.phase)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .demandButtonStyle(.plain)
            .help(todayAmountAction)
            .accessibilityHint(todayAmountAction)
            .accessibilityIdentifier("try-earnings-today-amount")

            Button(action: openCashSpread) {
                TryCashStack(pieces: pieces)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.current.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
            }
            .demandButtonStyle(.plain)
            .help("摊开票币")
            .accessibilityLabel("摊开人民币票币")
            .accessibilityIdentifier("try-cash-breakdown-toggle")
        }
        .padding(24)
        .background(alignment: .topLeading) {
            LinearGradient(colors: [theme.current.accentPrimary.opacity(0.11), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .workspaceSurface(radius: 20)
    }

    private var todayAmountAction: String {
        guard masksAmountsByDefault else { return "摊开人民币票币" }
        return isTodayAmountMasked ? "显示今日金额" : "隐藏今日金额"
    }

    private func activateTodayAmount() {
        if masksAmountsByDefault { showsTodayAmount.toggle() }
        else { openCashSpread() }
    }

    private func openCashSpread() {
        withAnimation(reduceMotion ? nil : DBoardUI.spring) { showsCashSpread = true }
    }

    private func maskedAmount(size: CGFloat) -> some View {
        Text("¥••••")
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel("金额已隐藏")
    }

    private func averagePay(_ snapshot: TryPayroll.Snapshot) -> some View {
        let minuteAmount = isTodayAmountMasked ? "••••" : snapshot.payPerMinute.formatted(earningsCurrency)
        let hourAmount = isTodayAmountMasked ? "••••" : snapshot.payPerHour.formatted(earningsCurrency)
        let minute = Text("每分钟 \(minuteAmount)")
        let hour = Text("每小时 \(hourAmount)")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                minute
                Text("·").accessibilityHidden(true)
                hour
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 3) {
                minute
                hour
            }
        }
        .dboardFont(size: 11)
        .monospacedDigit()
        .foregroundStyle(theme.current.textSecondary)
    }

    private func cashOverlay(_ breakdown: TryCashBreakdown) -> some View {
        ZStack {
            Color.black.opacity(0.23)
                .contentShape(Rectangle())
                .onTapGesture(perform: closeCashSpread)
                .accessibilityHidden(true)
            ScrollView {
                TryCashSpread(breakdown: breakdown)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
            }
            .padding(.top, 26)
            .padding(.bottom, 12)
            .frame(maxWidth: 560, maxHeight: 344)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .workspaceSurface(radius: 20)
            .overlay(alignment: .topTrailing) {
                Button(action: closeCashSpread) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(theme.current.textSecondary)
                }
                .demandButtonStyle(.plain)
                .padding(8)
                .accessibilityLabel("关闭票币图层")
            }
            .padding(22)
        }
        .onExitCommand(perform: closeCashSpread)
    }

    private func closeCashSpread() {
        withAnimation(reduceMotion ? nil : DBoardUI.spring) { showsCashSpread = false }
    }

    private func monthCard(_ snapshot: TryPayroll.Snapshot, at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : DBoardUI.spring) { showsMonthAmount.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Text("本月收入").dboardFont(size: 13, weight: .medium)
                    Spacer(minLength: 8)
                    if !showsMonthAmount {
                        if masksAmountsByDefault {
                            maskedAmount(size: 21).foregroundStyle(theme.current.textSecondary)
                        } else {
                            TryRollingAmount(amount: snapshot.month, sizes: [21, 17, 14], showsCents: false)
                                .foregroundStyle(theme.current.textPrimary)
                        }
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.current.textSecondary)
                        .rotationEffect(.degrees(showsMonthAmount ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .demandButtonStyle(.plain)
            .accessibilityHint(showsMonthAmount ? "收起本月收入" : "放大本月收入")
            .accessibilityIdentifier("try-earnings-month-toggle")

            if showsMonthAmount {
                VStack(alignment: .leading, spacing: 10) {
                    TryRollingAmount(amount: snapshot.month, sizes: [48, 36, 26], showsCents: false)
                        .foregroundStyle(theme.current.textPrimary)
                    ProgressView(value: snapshot.monthProgress)
                        .tint(theme.current.accentPrimary)
                        .accessibilityLabel("本月计薪进度")
                    Divider().padding(.vertical, 3)
                    paycheckDetails(at: date)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .transition(.opacity)
            }
        }
        .workspaceSurface(radius: 16)
    }

    @ViewBuilder
    private func paycheckDetails(at date: Date) -> some View {
        if let estimate = try? JSONDecoder().decode(TryPaycheckEstimate.self, from: savedPaycheckEstimate),
           let result = estimate.forecast(for: date) {
            VStack(alignment: .leading, spacing: 8) {
                Text("月末预计").dboardFont(size: 13, weight: .semibold)
                paycheckLine("应发工资", estimate.grossPay)
                paycheckLine("个人社保", -estimate.socialInsurance)
                paycheckLine("个人公积金", -estimate.housingFund)
                paycheckLine("预扣个税", -result.incomeTax)
                Divider().padding(.vertical, 2)
                paycheckLine("预计到手", result.netPay).fontWeight(.semibold)
            }
            .dboardFont(size: 12)
        } else {
            Button("设置月末工资预估", action: showSettings)
                .demandButtonStyle(WorkspaceActionStyle())
        }
    }

    private func paycheckLine(_ title: String, _ amount: Decimal) -> some View {
        LabeledContent(title) {
            Text(amount, format: earningsCurrency).monospacedDigit()
        }
    }

    private func payrollStatus(_ phase: TryPayroll.Phase) -> some View {
        let isActive = phase == .earning
        let color = isActive ? theme.current.accentPrimary : theme.current.textSecondary
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(phase.rawValue).dboardFont(size: 11, weight: .medium)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.12), in: Capsule())
    }

    private func showSettings() {
        WorkspacePreferences.shared.settingsPage = .earnings
        showDBoardSettings(openSettings)
    }
}

final class TryEarningsWindowController: NSObject, NSWindowDelegate {
    static let windowIdentifier = NSUserInterfaceItemIdentifier("try-earnings-quick")

    private var window: DemandWorkspaceWindow?
    private var centering: DemandWindowCentering?
    private var keyboard: DemandWindowKeyboardNavigation?

    func toggle() {
        if let window, window.isVisible, window.isKeyWindow {
            window.close()
        } else {
            show()
        }
    }

    private func show() {
        if window == nil {
            let size = NSSize(width: 580, height: 430)
            let panel = DemandWorkspaceWindow(contentRect: NSRect(origin: .zero, size: size))
            panel.title = "次 Try · 收入"
            panel.identifier = Self.windowIdentifier
            panel.minSize = NSSize(width: 420, height: 340)
            panel.delegate = self
            let host = NSHostingController(rootView: TryEarningsView(masksAmountsByDefault: true)
                .demandFloatingCanvas()
                .environmentObject(ThemeManager.shared)
                .environmentObject(FontManager.shared))
            host.sizingOptions = []
            panel.setContent(host)
            panel.setContentSize(size)
            window = panel
            centering = DemandWindowCentering(window: panel)
            keyboard = DemandWindowKeyboardNavigation(window: panel, onEscape: { [weak self] in self?.window?.close() })
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        centering?.center(in: screen?.visibleFrame)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        centering = nil
        keyboard = nil
    }
}

private struct TryRollingAmount: View {
    let amount: Decimal
    let sizes: [CGFloat]
    var showsCents = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let yuan = earningsCurrency.rounded(rule: .down)
    private static let wholeYuan = yuan.precision(.fractionLength(0))

    var body: some View {
        let value = amount.formatted(showsCents ? Self.yuan : Self.wholeYuan)
        let characters = Array(value)
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { size in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(characters.indices.reversed(), id: \.self) { place in
                        let character = characters[characters.count - 1 - place]
                        Text(String(character))
                            .contentTransition(character.isNumber ? .numericText(countsDown: false) : .identity)
                            .opacity(character.isNumber ? 1 : 0.7)
                    }
                }
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .fixedSize(horizontal: true, vertical: false)
                .clipped()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.34), value: value)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value)
    }
}

struct TryEarningsSettingsView: View {
    @AppStorage(TryPayroll.storageKey) private var savedPayroll = Data()
    @State private var draft = TryPayroll()
    @State private var salaryText = ""
    @State private var saved = false

    private var enteredSalary: Decimal? {
        let text = salaryText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"\A(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?\z"#
        guard text.range(of: pattern, options: .regularExpression) != nil,
              let value = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")),
              TryPayroll.isValidSalary(value) else { return nil }
        return value
    }

    var body: some View {
        Form {
            Section("月薪") {
                LabeledContent("月薪（人民币）") {
                    TextField("例如 20000", text: $salaryText)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 145)
                        .accessibilityLabel("月薪，人民币元")
                }
                Text("填税前或到手月薪，收入页会按你填写的金额折算。")
                    .dboardFont(size: 11).foregroundStyle(.secondary)
                if !salaryText.isEmpty && enteredSalary == nil {
                    Text("请输入大于 0 的金额，最多保留两位小数。")
                        .dboardFont(size: 11).foregroundStyle(.secondary)
                }
            }
            Section("杭州工作时间") {
                clockPicker("上班时间", field: \TryPayrollSchedule.start)
                clockPicker("下班时间", field: \TryPayrollSchedule.end)
                Text("按国务院公布的放假和补班日期计薪。")
                    .dboardFont(size: 11).foregroundStyle(.secondary)
                if !draft.schedule.isValid {
                    Text("下班时间须晚于上班时间。")
                        .dboardFont(size: 11).foregroundStyle(.secondary)
                }
            }
            HStack {
                if saved { Label("已保存", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                Spacer()
                Button("保存收入设置", action: save)
                    .disabled(enteredSalary == nil || !draft.schedule.isValid || saved)
            }
            TryPaycheckEstimateSection()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .environment(\.calendar, TryPayroll.calendar)
        .environment(\.timeZone, TryPayroll.calendar.timeZone)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .onAppear {
            draft = TryPayroll(stored: savedPayroll)
            salaryText = draft.isConfigured ? NSDecimalNumber(decimal: draft.monthlySalary).stringValue : ""
        }
        .onChange(of: draft.schedule) { saved = false }
        .onChange(of: salaryText) { saved = false }
    }

    private func clockPicker(_ title: String, field: WritableKeyPath<TryPayrollSchedule, Int>) -> some View {
        let calendar = TryPayroll.calendar
        let startOfDay = calendar.startOfDay(for: Date())
        return DatePicker(title, selection: Binding(
            get: { startOfDay.addingTimeInterval(TimeInterval(draft.schedule[keyPath: field] * 60)) },
            set: { time in
                let parts = calendar.dateComponents([.hour, .minute], from: time)
                draft.schedule[keyPath: field] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }), displayedComponents: .hourAndMinute)
    }

    private func save() {
        guard let enteredSalary, draft.schedule.isValid else { return }
        draft.monthlySalary = enteredSalary
        guard let data = try? JSONEncoder().encode(draft) else { return }
        savedPayroll = data
        saved = true
    }
}

private struct TryPaycheckEstimateSection: View {
    @AppStorage(TryPaycheckEstimate.storageKey) private var savedEstimate = Data()
    @State private var draft = TryPaycheckEstimate()

    var body: some View {
        Section("月末工资预估") {
            DatePicker("适用月份（选该月任意一天）", selection: $draft.month, displayedComponents: .date)
            amountField("预计应发工资", \.grossPay)
            amountField("个人社保", \.socialInsurance)
            amountField("个人公积金", \.housingFund)
            amountField("本月专项附加扣除", \.additionalDeduction)
            amountField("本月其他计税扣除", \.otherDeduction)
            amountField("截至上月累计应纳税所得额", \.previousTaxableIncome)
            amountField("截至上月累计已预扣个税", \.previousWithheldTax)
            amountField("截至本月累计减免税额", \.cumulativeTaxRelief)
            Button("保存月末工资预估") {
                if let data = try? JSONEncoder().encode(draft) { savedEstimate = data }
            }
            .disabled(!draft.isValid)
        }
        .onAppear {
            if let estimate = try? JSONDecoder().decode(TryPaycheckEstimate.self, from: savedEstimate) {
                draft = estimate
            }
        }
    }

    private func amountField(_ title: String, _ field: WritableKeyPath<TryPaycheckEstimate, Decimal>) -> some View {
        LabeledContent(title) {
            TextField(title, value: $draft[dynamicMember: field], format: .number.precision(.fractionLength(0...2)))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 145)
                .accessibilityLabel(title)
        }
    }
}
