import Foundation
import Observation
import SwiftData

@Observable
final class ReportsStore {
    var selectedYear: Int
    var selectedMonth: Month

    var annualReports: [Int: AnnualReport] = [:]
    var annualUpdatedAt: [Int: Date] = [:]

    var monthlyReports: [String: MonthlyReport] = [:]
    var monthlyUpdatedAt: [String: Date] = [:]

    var isLoadingAnnual = false
    var isLoadingMonthly = false
    var annualError: String?
    var monthlyError: String?

    init() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Santiago") ?? .current
        let now = Date()
        self.selectedYear = cal.component(.year, from: now)
        self.selectedMonth = Month(rawValue: cal.component(.month, from: now)) ?? .january
    }

    var currentAnnualReport: AnnualReport? {
        annualReports[selectedYear]
    }

    var currentMonthlyReport: MonthlyReport? {
        monthlyReports[monthKey(year: selectedYear, month: selectedMonth)]
    }

    var availableYears: [Int] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Santiago") ?? .current
        let current = cal.component(.year, from: Date())
        return Array((max(2015, current - 6)...current).reversed())
    }

    func monthKey(year: Int, month: Month) -> String {
        "\(year)-\(month.rawValue)"
    }

    func loadAnnual(year: Int? = nil, forceRefresh: Bool = false, client: BHClient, modelContext: ModelContext?) async {
        let targetYear = year ?? selectedYear
        let rutPlain = client.credentials.rut.plain
        annualError = nil

        // 1. Load from SwiftData cache first (stale-while-revalidate)
        if !forceRefresh, annualReports[targetYear] == nil, let modelContext {
            let key = "\(rutPlain)-\(targetYear)"
            let descriptor = FetchDescriptor<CachedAnnualReport>(predicate: #Predicate { $0.cacheKey == key })
            if let cached = try? modelContext.fetch(descriptor).first, let decoded = cached.decode() {
                annualReports[targetYear] = decoded
                annualUpdatedAt[targetYear] = cached.fetchedAt
            }
        }

        // Skip network if fresh (< 15 min for current year, < 24h for past years)
        if !forceRefresh, let updated = annualUpdatedAt[targetYear], annualReports[targetYear] != nil {
            let currentYear = availableYears.first ?? targetYear
            let ttl: TimeInterval = (targetYear == currentYear) ? 900 : 86_400
            if Date().timeIntervalSince(updated) < ttl {
                return
            }
        }

        isLoadingAnnual = true
        defer { isLoadingAnnual = false }

        do {
            let report = try await client.annualReport(year: targetYear)
            annualReports[targetYear] = report
            let now = Date()
            annualUpdatedAt[targetYear] = now
            persistAnnual(report, rutPlain: rutPlain, fetchedAt: now, modelContext: modelContext)
        } catch let error as BHError {
            annualError = error.localizedDescription
        } catch {
            annualError = error.localizedDescription
        }
    }

    func loadMonthly(year: Int? = nil, month: Month? = nil, forceRefresh: Bool = false, client: BHClient, modelContext: ModelContext?) async {
        let targetYear = year ?? selectedYear
        let targetMonth = month ?? selectedMonth
        let key = monthKey(year: targetYear, month: targetMonth)
        let rutPlain = client.credentials.rut.plain
        monthlyError = nil

        // 1. Load from SwiftData cache first
        if !forceRefresh, monthlyReports[key] == nil, let modelContext {
            let cacheKey = "\(rutPlain)-\(targetYear)-\(targetMonth.rawValue)"
            let descriptor = FetchDescriptor<CachedMonthlyReport>(predicate: #Predicate { $0.cacheKey == cacheKey })
            if let cached = try? modelContext.fetch(descriptor).first, let decoded = cached.decode() {
                monthlyReports[key] = decoded
                monthlyUpdatedAt[key] = cached.fetchedAt
            }
        }

        if !forceRefresh, let updated = monthlyUpdatedAt[key], monthlyReports[key] != nil {
            let currentYear = availableYears.first ?? targetYear
            let ttl: TimeInterval = (targetYear == currentYear) ? 900 : 86_400
            if Date().timeIntervalSince(updated) < ttl {
                return
            }
        }

        isLoadingMonthly = true
        defer { isLoadingMonthly = false }

        do {
            let report = try await client.monthlyReport(year: targetYear, month: targetMonth)
            monthlyReports[key] = report
            let now = Date()
            monthlyUpdatedAt[key] = now
            persistMonthly(report, rutPlain: rutPlain, fetchedAt: now, modelContext: modelContext)
        } catch let error as BHError {
            monthlyError = error.localizedDescription
        } catch {
            monthlyError = error.localizedDescription
        }
    }

    func invalidateAndRefresh(year: Int, month: Month, client: BHClient, modelContext: ModelContext?) async {
        await loadMonthly(year: year, month: month, forceRefresh: true, client: client, modelContext: modelContext)
        await loadAnnual(year: year, forceRefresh: true, client: client, modelContext: modelContext)
    }

    func clearMemory() {
        annualReports.removeAll()
        annualUpdatedAt.removeAll()
        monthlyReports.removeAll()
        monthlyUpdatedAt.removeAll()
        annualError = nil
        monthlyError = nil
    }

    private func persistAnnual(_ report: AnnualReport, rutPlain: String, fetchedAt: Date, modelContext: ModelContext?) {
        guard let modelContext, let data = try? JSONEncoder().encode(report) else { return }
        let key = "\(rutPlain)-\(report.year)"
        let descriptor = FetchDescriptor<CachedAnnualReport>(predicate: #Predicate { $0.cacheKey == key })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.payload = data
            existing.fetchedAt = fetchedAt
        } else {
            modelContext.insert(CachedAnnualReport(rut: rutPlain, year: report.year, payload: data, fetchedAt: fetchedAt))
        }
        try? modelContext.save()
    }

    private func persistMonthly(_ report: MonthlyReport, rutPlain: String, fetchedAt: Date, modelContext: ModelContext?) {
        guard let modelContext, let data = try? JSONEncoder().encode(report) else { return }
        let key = "\(rutPlain)-\(report.year)-\(report.month.rawValue)"
        let descriptor = FetchDescriptor<CachedMonthlyReport>(predicate: #Predicate { $0.cacheKey == key })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.payload = data
            existing.fetchedAt = fetchedAt
        } else {
            modelContext.insert(CachedMonthlyReport(rut: rutPlain, year: report.year, month: report.month.rawValue, payload: data, fetchedAt: fetchedAt))
        }
        try? modelContext.save()
    }
}
