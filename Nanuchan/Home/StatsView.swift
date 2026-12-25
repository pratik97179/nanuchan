import Charts
import SwiftUI

/// Every number, drawn: how the day went, what has been learned, and what each of you did.
struct StatsView: View {
    private enum Tab: String, CaseIterable, Identifiable { case today = "Today", skills = "Skills", week = "Week"; var id: Self { self } }

    let name: String
    let report: HomeModel.Report
    let close: () -> Void
    @State private var tab = Tab.today
    @State private var focus: Need?
    @Namespace private var tabs

    var body: some View {
        VStack(spacing: 10) {
            header
            Group {
                switch tab {
                case .today: today
                case .skills: skills
                case .week: week
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
        .frame(maxWidth: 730, maxHeight: 350)
        .glassEffect(.regular.tint(Color(hex: "#150D30").opacity(0.78)), in: .rect(cornerRadius: 30))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var header: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.pixel(22))
                Text("Day \(report.day), \(report.age.words)").font(.pixel(13)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            HStack(spacing: 2) {
                ForEach(Tab.allCases) { option in
                    Button { withAnimation(.spring(duration: 0.35)) { tab = option } } label: {
                        Text(option.rawValue).font(.pixel(15)).foregroundStyle(tab == option ? Color.aqua : .white.opacity(0.75)).padding(.horizontal, 16).frame(height: 34)
                            .overlay(alignment: .bottom) { if tab == option { ChosenLine().matchedGeometryEffect(id: "tab", in: tabs) } }
                            .contentShape(.rect)
                    }
                    .accessibilityAddTraits(tab == option ? .isSelected : [])
                }
            }
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Close")
        }
        .buttonStyle(.plain)
    }

    // MARK: Today

    private var today: some View {
        HStack(spacing: 18) {
            VStack(spacing: 11) {
                ForEach(Need.allCases, id: \.self) { need in
                    let value = report.needs[need.rawValue]
                    Button { withAnimation { focus = focus == need ? nil : need } } label: {
                        VStack(spacing: 5) {
                            HStack(spacing: 7) {
                                Image(systemName: need.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(need.colors[0]).frame(width: 16)
                                Text(need.name).font(.pixel(15))
                                Spacer()
                                Text(outlook(need)).font(.pixel(12)).foregroundStyle(.white.opacity(0.55))
                                Text("\(Int((value * 100).rounded()))").font(.pixel(17)).monospacedDigit().frame(width: 28, alignment: .trailing)
                            }
                            GlowBar(value: value, colors: need.colors, height: 7)
                        }
                        .opacity(focus == nil || focus == need ? 1 : 0.4)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(width: 236)
            Chart {
                ForEach(report.course.filter { focus == nil || $0.need == focus }) { point in
                    if focus != nil, !point.isAhead {
                        AreaMark(x: .value("Hours", point.hours), y: .value("Value", point.value * 100)).foregroundStyle(LinearGradient(colors: [point.need.colors[1].opacity(0.5), .clear], startPoint: .top, endPoint: .bottom)).interpolationMethod(.monotone)
                    }
                    LineMark(x: .value("Hours", point.hours), y: .value("Value", point.value * 100), series: .value("Need", "\(point.need.name)\(point.isAhead)"))
                        .foregroundStyle(point.need.colors[1]).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: focus == nil ? 2.2 : 3, lineCap: .round, dash: point.isAhead ? [3, 5] : []))
                }
                RuleMark(x: .value("Now", 0)).foregroundStyle(.white.opacity(0.7)).lineStyle(StrokeStyle(lineWidth: 1)).annotation(position: .top, spacing: 2) { Text("Now").font(.pixel(12)) }
            }
            .chartYScale(domain: 0...100).chartXScale(domain: -18...6)
            .chartXAxis { AxisMarks(values: [-18, -12, -6, 6]) { value in AxisGridLine().foregroundStyle(.white.opacity(0.08)); AxisValueLabel { Text(value.as(Int.self).map { $0 > 0 ? "in \($0) h" : "\(-$0) h ago" } ?? "").font(.pixel(12)).foregroundStyle(.white.opacity(0.55)) } } }
            .chartYAxis { AxisMarks(values: [0, 50, 100]) { value in AxisGridLine().foregroundStyle(.white.opacity(0.1)); AxisValueLabel { Text("\(value.as(Int.self) ?? 0)").font(.pixel(12)).foregroundStyle(.white.opacity(0.55)) } } }
        }
    }

    /// When a need will want attention, if nobody does anything.
    private func outlook(_ need: Need) -> String {
        guard report.needs[need.rawValue] >= 0.3 else { return "now" }
        let next = report.course.first { $0.need == need && $0.isAhead && $0.hours > 0 && $0.value < 0.3 }
        return next.map { "in \(Int($0.hours)) h" } ?? "fine"
    }

    // MARK: Skills

    private var skills: some View {
        HStack(spacing: 10) {
            ForEach(Ability.allCases, id: \.self) { ability in
                let level = report.levels[ability.rawValue]
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: ability.symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(ability.colors[0])
                        Text("\(Int(level))").font(.pixel(30))
                        Text("level").font(.pixel(12)).foregroundStyle(.white.opacity(0.5))
                    }
                    Text(ability.name).font(.pixel(14)).lineLimit(1).minimumScaleFactor(0.8)
                    // Ten steps: full ones are reached, the next one is filling.
                    HStack(spacing: 2.5) { ForEach(0..<10, id: \.self) { i in RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: ability.colors, startPoint: .top, endPoint: .bottom)).opacity(Double(i) < floor(level) ? 1 : Double(i) < level ? 0.25 + 0.6 * (level - floor(level)) : 0.13).frame(height: 13) } }
                    Spacer(minLength: 2)
                    ForEach(ability.skills, id: \.self) { skill in
                        let row = report.skills[skill.rawValue]
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 3) {
                                Text(skill.name).font(.pixel(12)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                if row.gain >= 1 { Text("+\(Int(row.gain))").font(.pixel(11)).foregroundStyle(ability.colors[0]) }
                                Text("\(Int(row.value.rounded()))").font(.pixel(14))
                            }
                            GlowBar(value: row.value / 100, colors: ability.colors, height: 5, gain: row.gain / 100)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(11).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.055), in: .rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(LinearGradient(colors: [ability.colors[0].opacity(0.4), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
            }
        }
    }

    // MARK: Week

    private var week: some View {
        let yours = report.days.filter { $0.who == .you }.reduce(0) { $0 + $1.count }, partners = report.days.filter { $0.who == .partner }.reduce(0) { $0 + $1.count }
        return HStack(spacing: 20) {
            Chart(report.days) { day in
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Times", day.count), width: .fixed(20))
                    .foregroundStyle(day.who == .you ? LinearGradient(colors: [Color(hex: "#FFC1AE"), .coral], startPoint: .top, endPoint: .bottom) : LinearGradient(colors: [Color(hex: "#C9FBFF"), .aqua], startPoint: .top, endPoint: .bottom))
                    .clipShape(.rect(cornerRadius: 5))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true).font(.pixel(12)).foregroundStyle(.white.opacity(0.6)) } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisGridLine().foregroundStyle(.white.opacity(0.1)); AxisValueLabel().font(.pixel(12)).foregroundStyle(.white.opacity(0.55)) } }
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 14) {
                    Label { Text("You \(yours)").font(.pixel(15)) } icon: { Circle().fill(Color.coral).frame(width: 9, height: 9) }
                    Label { Text("Partner \(partners)").font(.pixel(15)) } icon: { Circle().fill(Color.aqua).frame(width: 9, height: 9) }
                }
                Divider().overlay(.white.opacity(0.15))
                Text(report.growth.next.map { "Growing into a \($0.words)" } ?? "Grown as far as this version goes").font(.pixel(17))
                if report.growth.next != nil {
                    bar("Time", report.growth.days, [Color(hex: "#D3B8FF"), Color(hex: "#8A6BFF")])
                    bar("Care from both", report.growth.care, [Color(hex: "#FFB3C7"), Color(hex: "#FF5C86")])
                }
                HStack(spacing: 4) {
                    ForEach(Age.allCases, id: \.self) { age in
                        VStack(spacing: 5) {
                            GlowBar(value: age <= report.age ? 1 : age == report.growth.next ? report.growth.all : 0.001, colors: [Color(hex: "#C9FBFF"), .aqua], height: 7)
                            Text(age.words).font(.pixel(12)).foregroundStyle(.white.opacity(age == report.age ? 1 : 0.5))
                        }
                    }
                }
                .padding(.top, 4)
            }
            .frame(width: 262)
        }
    }

    private func bar(_ words: String, _ value: Double, _ colors: [Color]) -> some View {
        VStack(spacing: 5) {
            HStack { Text(words).font(.pixel(14)); Spacer(); Text("\(Int(value * 100))%").font(.pixel(15)) }
            GlowBar(value: value, colors: colors, height: 7)
        }
        .accessibilityElement(children: .combine)
    }
}
