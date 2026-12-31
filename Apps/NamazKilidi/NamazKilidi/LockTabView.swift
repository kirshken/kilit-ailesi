import SwiftUI
import FamilyControls
import KilitCore
import KilitDesign

/// Kilit sekmesi: sıradaki kilit, vakte göre aralığı, kilitlenen vakitler, seri ve aile.
struct LockTabView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var family: FamilyStore
    @State private var showLockSetup = false
    @State private var showPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if !model.isManagedByParent { prayers }
                rows
                streak
            }
        }
        .overlay(alignment: .top) { Sky.sunset.ignoresSafeArea(edges: .top).frame(height: 0) }
        .background(Sky.paper.ignoresSafeArea())
        .statusBarText(.light)
        .buttonStyle(.plain)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showLockSetup) { LockSetupView() }
        .familyActivityPicker(isPresented: $showPicker, selection: $model.selection)
    }

    // MARK: Durum

    private var isPaused: Bool { model.settings.isPaused(at: Date()) }

    private var title: String {
        if !model.isLockReady { return L("Vakit girince telefon beklesin") }
        if let lock = model.activeLock {
            return lock.kind == .iftarTable ? L("İftar sofrası: uygulamalar kilitli") : L("\(lock.prayer.displayName) vakti: uygulamalar kilitli")
        }
        if isPaused { return L("Kilitler duraklatıldı") }
        guard let next = model.upcomingLocks().first else { return L("Açık kilit vakti yok") }
        return next.kind == .iftarTable ? L("Sıradaki kilit: İftar sofrası") : L("Sıradaki kilit: \(next.prayer.displayName)")
    }

    private var detail: String? {
        if !model.isLockReady { return L("Vakit girince seçtiğiniz uygulamaları kilitleyebiliriz. Kurulum bir dakika sürer.") }
        if let lock = model.activeLock {
            return lock.kind == .iftarTable ? L("Sofra vakti bitince kilit kendiliğinden açılır.")
                : L("Kıldıktan sonra Bugün ekranında işaretleyin, kilit hemen açılır.")
        }
        if isPaused, let until = model.settings.pausedUntil {
            return L("\(until.formatted(date: .abbreviated, time: .shortened)) tarihine kadar")
        }
        return model.upcomingLocks().first.map {
            AppLanguage.timeRange(TurkishDate.time($0.start, calendar: model.calendar), TurkishDate.time($0.end, calendar: model.calendar))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.sky(40, .heavy, relativeTo: .largeTitle))
                .tracking(-1.5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.sky(18, .semibold)).fixedSize(horizontal: false, vertical: true) }
            if !model.isLockReady {
                action(L("Kilidi kur")) { showLockSetup = true }
            } else if isPaused, !model.isManagedByParent {
                action(L("Şimdi devam et")) { model.resume() }
            }
            LockSpan(before: model.settings.minutesBefore, after: model.settings.minutesAfter).padding(.top, 14)
            Text(model.settings.rangeText).font(.sky(17, .semibold)).fixedSize(horizontal: false, vertical: true)
            if model.isManagedByParent {
                Text(L("Kilit zamanlarını ebeveyniniz belirliyor")).font(.sky(16))
            } else {
                HStack(spacing: Spacing.s) {
                    range(L("Vakitten önce"), value: model.settings.minutesBefore, choices: LockSettings.beforeChoices) {
                        model.settings.setRange(before: $0, after: model.settings.minutesAfter)
                    }
                    range(L("Vakitten sonra"), value: model.settings.minutesAfter, choices: LockSettings.afterChoices) {
                        model.settings.setRange(before: model.settings.minutesBefore, after: $0)
                    }
                }
                .padding(.top, 4)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sky.sunset)
    }

    private func action(_ title: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.sky(19, .bold, relativeTo: .headline))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(.white)
                .foregroundStyle(Color(red: 0.6, green: 0.16, blue: 0.09))
        }
        .padding(.top, 6)
    }

    private func range(_ title: String, value: Int, choices: [Int], set: @escaping (Int) -> Void) -> some View {
        Menu {
            Picker(title, selection: Binding(get: { value }, set: set)) {
                ForEach(choices.contains(value) ? choices : (choices + [value]).sorted(), id: \.self) { Text(L("\($0) dk")).tag($0) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.sky(14)).lineLimit(1).minimumScaleFactor(0.7)
                HStack {
                    Text(L("\(value) dk")).font(.sky(22, .heavy, relativeTo: .title2))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.bold))
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .overlay(Rectangle().stroke(.white, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .foregroundStyle(.white)
    }

    // MARK: Kilitlenen vakitler

    private var prayers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Kilitlenecek vakitler")).font(.sky(22, .heavy, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(Prayer.allCases, id: \.self) { prayer in
                    let on = model.settings.enabledPrayers.contains(prayer)
                    Button {
                        if on { model.settings.enabledPrayers.remove(prayer) } else { model.settings.enabledPrayers.insert(prayer) }
                    } label: {
                        Text(prayer.displayName)
                            .font(.sky(16, .bold)).lineLimit(1).minimumScaleFactor(0.55)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(on ? Sky.paper : Color.primary)
                            .background(on ? Color.primary : Sky.line.opacity(0.6))
                    }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(22)
        .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
    }

    // MARK: Uygulamalar ve aile

    @ViewBuilder private var rows: some View {
        if model.isLockReady, family.canChangeSelection {
            Button { showPicker = true } label: {
                SkyRow(title: L("Kilitlenecek uygulamalar")) { Text(L("Kilitlenecek uygulamaları değiştir")) }
            }
        }
        if !model.isManagedByParent {
            NavigationLink { SettingsPage(title: L("Kilit")) { LockSettingsSections() } } label: {
                SkyRow(title: L("Kilit ayarları")) { Text(L("Katı mod ve duraklatma")) }
            }
        }
        if AppConfig.familyFeatureEnabled {
            NavigationLink { FamilyView() } label: {
                SkyRow(title: family.membership == nil ? L("Aile modu") : family.familyName) {
                    if family.membership != nil, !family.snapshot.members.isEmpty {
                        Text(family.snapshot.members.map(\.name).joined(separator: ", "))
                    } else {
                        Text(L("Ailenizle hatim okuyun, Ramazan'da iftar sofrasında telefonlar kilitlensin."))
                    }
                }
            }
        }
    }

    // MARK: Seri

    private var streak: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Seri")).font(.sky(22, .heavy, relativeTo: .title2))
                Spacer()
                Text(L("\(model.streak) gün")).font(.sky(22, .heavy, relativeTo: .title2))
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(model.lastSevenDays(), id: \.self) { item in
                    VStack(spacing: 6) {
                        // Her günün sütunu, kılınan vakit kadar dolar.
                        ZStack(alignment: .bottom) {
                            Rectangle().fill(Sky.line.opacity(0.6))
                            Rectangle().fill(Sky.sunset)
                                .frame(height: item.total == 0 ? 0 : 56 * CGFloat(item.done) / CGFloat(item.total))
                        }
                        .frame(height: 56)
                        Text(weekdayShort(item.day)).font(.sky(14, relativeTo: .caption)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(weekdayShort(item.day) + ", " + L("\(item.total) vakitten \(item.done) kılındı"))
                }
            }
            Text(L("Haftada bir kaçırılan vakit seriyi bozmaz.")).font(.sky(15)).foregroundStyle(.secondary)
        }
        .padding(22)
    }

    private func weekdayShort(_ day: DayKey) -> String {
        guard let date = day.startDate(calendar: model.calendar) else { return "" }
        let f = DateFormatter()
        f.locale = AppLanguage.locale
        f.timeZone = model.calendar.timeZone
        f.dateFormat = "EEEEEE"
        return f.string(from: date)
    }
}

/// Kilidin vakte göre yeri: koyu şerit yarım saat öncesinden bir saat sonrasına, beyaz kısım kilit, sarı çizgi vakit.
private struct LockSpan: View {
    let before: Int
    let after: Int

    var body: some View {
        GeometryReader { geo in
            let unit = geo.size.width / 100
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color(red: 0.56, green: 0.153, blue: 0.082)).frame(height: 36).offset(y: 12)
                Rectangle().fill(.white)
                    .frame(width: CGFloat(before + after) * unit, height: 36)
                    .offset(x: CGFloat(35 - before) * unit, y: 12)
                Rectangle().fill(Sky.amber).frame(width: 5, height: 60).offset(x: 35 * unit - 2)
            }
        }
        .frame(height: 60)
        .accessibilityHidden(true)
    }
}
