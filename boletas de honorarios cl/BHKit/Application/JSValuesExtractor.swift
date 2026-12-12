import Foundation

public struct JSValuesExtractor: Sendable {
    private let evaluator: any JSEvaluating

    public nonisolated init(evaluator: any JSEvaluating = JavaScriptCoreEvaluator()) {
        self.evaluator = evaluator
    }

    public nonisolated func extractObject(from html: String, named arrayName: String) throws(BHError) -> [String: String] {
        guard let scriptBody = findScriptContaining(arrayName: arrayName, in: html) else {
            throw .parsing(stage: "script_\(arrayName)")
        }
        return try evaluator.evaluateObject(script: scriptBody, variable: arrayName)
    }

    private nonisolated func findScriptContaining(arrayName: String, in html: String) -> String? {
        let needle = "var \(arrayName) = new Array();"
        guard let regex = try? NSRegularExpression(
            pattern: #"<script\b[^>]*>([\s\S]*?)</script>"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }

        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, range: range) {
            guard match.numberOfRanges > 1,
                  let bodyRange = Range(match.range(at: 1), in: html) else {
                continue
            }
            let body = String(html[bodyRange])
            if body.contains(needle) {
                return body
            }
        }
        return nil
    }
}
