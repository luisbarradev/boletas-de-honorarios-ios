import Foundation
import Observation

@Observable
final class PDFStore {
    var downloadingBarcodes: Set<String> = []
    var lastError: String?

    private let fileManager = FileManager.default

    private var cacheDirectory: URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("PDFs", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func cachedURL(for invoice: Invoice) -> URL? {
        let url = fileURL(for: invoice.number, barcode: invoice.barcode)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func fetchPDFURL(for invoice: Invoice, client: BHClient) async -> URL? {
        lastError = nil
        let targetURL = fileURL(for: invoice.number, barcode: invoice.barcode)
        if fileManager.fileExists(atPath: targetURL.path) {
            return targetURL
        }

        downloadingBarcodes.insert(invoice.barcode)
        defer { downloadingBarcodes.remove(invoice.barcode) }

        do {
            let pdf = try await client.pdf(for: invoice)
            try pdf.data.write(to: targetURL, options: [.atomic, .completeFileProtection])
            return targetURL
        } catch let error as BHError {
            lastError = error.localizedDescription
            return nil
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    func cacheSizeBytes() -> Int64 {
        guard let urls = try? fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        return urls.reduce(0) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + Int64(size)
        }
    }

    func clearCache() {
        try? fileManager.removeItem(at: cacheDirectory)
    }

    private func fileURL(for number: Int, barcode: String) -> URL {
        let safeBarcode = barcode.filter { $0.isLetter || $0.isNumber }
        return cacheDirectory.appendingPathComponent("boleta_\(number)_\(safeBarcode).pdf")
    }
}
