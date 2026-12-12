import XCTest
@testable import boletas_de_honorarios_cl

final class boletas_de_honorarios_clTests: XCTestCase {

    // MARK: - RUT Validation & Formatting

    func testRUTMod11AndFormatting() throws {
        let rut = try RUT("12.345.678-5")
        XCTAssertEqual(rut.number, 12345678)
        XCTAssertEqual(rut.checkDigit, "5")
        XCTAssertEqual(rut.plain, "12345678-5")
        XCTAssertEqual(rut.formatted, "12.345.678-5")

        let rut2 = try RUT("11111111-1")
        XCTAssertEqual(rut2.formatted, "11.111.111-1")

        XCTAssertEqual(RUT.formatInput("123456785"), "12.345.678-5")
        XCTAssertThrowsError(try RUT("12.345.678-9")) { error in
            XCTAssertEqual(error as? BHError, .invalidRUT)
        }
    }

    // MARK: - Retention Calculator (Ley 21.133)

    func testRetentionCalculator2026() {
        let res = RetentionCalculator.fromGross(1000, year: 2026)
        XCTAssertEqual(res.gross, 1000)
        XCTAssertEqual(res.withholding, 153)
        XCTAssertEqual(res.net, 847)

        let inv = RetentionCalculator.fromNet(240_000, year: 2026)
        XCTAssertEqual(inv.gross, 283_186)
        XCTAssertEqual(inv.withholding, 43_186)
        XCTAssertEqual(inv.net, 240_000)
    }

    // MARK: - ReportParser Parity with BH-LIB Python

    func testParseAnnualReportFixture() throws {
        let html = try loadFixture("anual", encoding: .isoLatin1)
        let parser = ReportParser()
        let report = try parser.parseAnnualReport(from: html)

        XCTAssertEqual(report.taxpayerName, "LUIS FRANCISCO BARRA SANDOVAL")
        XCTAssertEqual(report.year, 2025)
        XCTAssertFalse(report.isProfessionalPartnership)
        XCTAssertEqual(report.totals.issuedCount, 8)
        XCTAssertEqual(report.months.count, 12)
        XCTAssertEqual(report.months[0].totals.issuedCount, 1)
    }

    func testParseMonthlyReportFixture() throws {
        let html = try loadFixture("mensual", encoding: .isoLatin1)
        let parser = ReportParser()
        let report = try parser.parseMonthlyReport(from: html)

        XCTAssertEqual(report.taxpayerName, "LUIS FRANCISCO BARRA SANDOVAL")
        XCTAssertEqual(report.year, 2025)
        XCTAssertEqual(report.month, .january)
        XCTAssertEqual(report.totalInvoices, 1)
        XCTAssertEqual(report.invoices.count, 1)

        let invoice = report.invoices[0]
        XCTAssertEqual(invoice.number, 3)
        XCTAssertEqual(invoice.recipientName, "EMPRESA SPA")
        XCTAssertEqual(invoice.totalFee, 123_244)
        XCTAssertEqual(invoice.barcode, "12345678AAAAAAAAABB")
        XCTAssertEqual(invoice.status, .valid)
    }

    func testParseIssuanceFlowFixtures() throws {
        let initHTML = try loadFixture("emision_init", encoding: .utf8)
        let formHTML = try loadFixture("emision_form", encoding: .utf8)
        let previewHTML = try loadFixture("emision_preview", encoding: .utf8)
        let confirmHTML = try loadFixture("emision_confirm", encoding: .utf8)

        let parser = ReportParser()
        let ctx = try parser.parseIssuanceContext(initHTML: initHTML, formHTML: formHTML)
        XCTAssertEqual(ctx.taxpayerName, "USUARIO PRUEBA")
        XCTAssertEqual(ctx.activityGloss, "CONSULTORIA TI")
        XCTAssertEqual(ctx.withholdingType, .issuer)
        XCTAssertEqual(ctx.addresses.count, 1)
        XCTAssertEqual(ctx.addresses[0].addressID, "000111222")

        let preview = try parser.parseIssuancePreview(from: previewHTML)
        XCTAssertEqual(preview.grossAmount, 1000)
        XCTAssertEqual(preview.withholdingAmount, 153)
        XCTAssertEqual(preview.netAmount, 847)
        XCTAssertEqual(preview.withholdingRate, "15.25")
        XCTAssertEqual(preview.services.count, 1)
        XCTAssertEqual(preview.confirmPayload["origen"], "SEPTIMO")

        let issued = try parser.parseIssuedInvoice(from: confirmHTML, preview: preview)
        XCTAssertEqual(issued.number, 20)
        XCTAssertEqual(issued.barcode, "1234567800020ABCDEF1")
    }

    func testParseVoidFlowFixtures() throws {
        let previewHTML = try loadFixture("anulacion_preview", encoding: .utf8)
        let alreadyVoidedHTML = try loadFixture("anulacion_ya_anulada", encoding: .utf8)
        let confirmHTML = try loadFixture("anulacion_confirm", encoding: .utf8)

        let parser = ReportParser()
        let preview = try parser.parseVoidPreview(from: previewHTML, reason: .serviceNotProvided)
        XCTAssertEqual(preview.number, 18)
        XCTAssertEqual(preview.grossAmount, 283_186)
        XCTAssertEqual(preview.netAmount, 240_000)
        XCTAssertEqual(preview.confirmPayload["Txt_BoletaAnular"], "18")
        XCTAssertEqual(preview.confirmPayload["Txt_CodigoCausa"], "2")

        XCTAssertThrowsError(try parser.parseVoidPreview(from: alreadyVoidedHTML, reason: .serviceNotProvided)) { error in
            guard case let BHError.siiMessage(msg) = error else {
                return XCTFail("Expected BHError.siiMessage, got \(error)")
            }
            XCTAssertTrue(msg.contains("ya fue anulada"))
        }

        let receipt = try parser.parseVoidReceipt(from: confirmHTML, invoiceNumber: 18)
        XCTAssertEqual(receipt.number, 18)
        XCTAssertEqual(receipt.transactionNumber, "99900012345")
        XCTAssertTrue(receipt.message.contains("anulado exitosamente"))
    }

    // MARK: - Opt-in Live Smoke Test (skipped unless SII_RUT & SII_CLAVE are set)

    func testLiveSIISmokeIfConfigured() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let rutStr = env["SII_RUT"], let pass = env["SII_CLAVE"], !rutStr.isEmpty, !pass.isEmpty else {
            throw XCTSkip("Live SII credentials not provided in environment.")
        }

        let rut = try RUT(rutStr)
        let creds = try Credentials(rut: rut, password: pass)
        let client = BHClient(credentials: creds)

        try await client.login()
        let annual = try await client.annualReport(year: 2026)
        XCTAssertEqual(annual.year, 2026)
        XCTAssertFalse(annual.taxpayerName.isEmpty)

        let april = try await client.monthlyReport(year: 2026, month: .april)
        XCTAssertEqual(april.year, 2026)
        XCTAssertEqual(april.month, .april)
        XCTAssertGreaterThanOrEqual(april.invoices.count, 1)
    }

    // MARK: - Helper

    private func loadFixture(_ name: String, encoding: String.Encoding) throws -> String {
        let bundle = Bundle(for: type(of: self))
        let url = bundle.url(forResource: name, withExtension: "html", subdirectory: "Fixtures")
            ?? bundle.url(forResource: name, withExtension: "html")
        guard let url else {
            throw NSError(domain: "FixtureNotFound", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing fixture \(name).html"])
        }
        return try String(contentsOf: url, encoding: encoding)
    }
}
