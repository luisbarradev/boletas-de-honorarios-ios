import Foundation
import SwiftData

@Model
final class CachedAnnualReport {
    @Attribute(.unique) var cacheKey: String
    var rut: String
    var year: Int
    var payload: Data
    var fetchedAt: Date

    init(rut: String, year: Int, payload: Data, fetchedAt: Date = Date()) {
        self.cacheKey = "\(rut)-\(year)"
        self.rut = rut
        self.year = year
        self.payload = payload
        self.fetchedAt = fetchedAt
    }

    func decode() -> AnnualReport? {
        try? JSONDecoder().decode(AnnualReport.self, from: payload)
    }
}

@Model
final class CachedMonthlyReport {
    @Attribute(.unique) var cacheKey: String
    var rut: String
    var year: Int
    var month: Int
    var payload: Data
    var fetchedAt: Date

    init(rut: String, year: Int, month: Int, payload: Data, fetchedAt: Date = Date()) {
        self.cacheKey = "\(rut)-\(year)-\(month)"
        self.rut = rut
        self.year = year
        self.month = month
        self.payload = payload
        self.fetchedAt = fetchedAt
    }

    func decode() -> MonthlyReport? {
        try? JSONDecoder().decode(MonthlyReport.self, from: payload)
    }
}
