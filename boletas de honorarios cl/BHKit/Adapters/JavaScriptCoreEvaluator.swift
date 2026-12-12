import Foundation
import JavaScriptCore

public struct JavaScriptCoreEvaluator: JSEvaluating, Sendable {
    private static let prelude = """
    function formatMiles(v, sep) { return v == null ? "" : String(v); }
    function uppercase(v) { return v == null ? "" : String(v).toUpperCase(); }
    function obtieneComuna(c) { return c == null ? "" : String(c); }
    function nombreMes(m) { return m == null ? "" : String(m); }
    function Trim(v) { return v == null ? "" : String(v).trim(); }
    """

    public nonisolated init() {}

    public nonisolated func evaluateObject(script: String, variable: String) throws(BHError) -> [String: String] {
        guard let context = JSContext() else {
            throw .parsing(stage: "jsc_context")
        }

        var jsExceptionMessage: String?
        context.exceptionHandler = { _, exception in
            jsExceptionMessage = exception?.toString()
        }

        // Replace `var X = new Array();` with `var X = {};` so JSON.stringify serializes string keys.
        let normalizedScript = script.replacingOccurrences(
            of: #"var\s+(\w+)\s*=\s*new\s+Array\(\)\s*;"#,
            with: "var $1 = {};",
            options: .regularExpression
        )

        let fullScript = """
        \(Self.prelude)
        \(normalizedScript)
        JSON.stringify(\(variable));
        """

        guard let value = context.evaluateScript(fullScript),
              jsExceptionMessage == nil,
              let jsonString = value.toString(),
              jsonString != "undefined",
              let data = jsonString.data(using: .utf8) else {
            throw .parsing(stage: "jsc_eval_\(variable)")
        }

        guard let rawObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw .parsing(stage: "jsc_json_\(variable)")
        }

        var result: [String: String] = [:]
        result.reserveCapacity(rawObject.count)
        for (key, val) in rawObject {
            if let str = val as? String {
                result[key] = str
            } else if let num = val as? NSNumber {
                result[key] = num.stringValue
            } else if !(val is NSNull) {
                result[key] = String(describing: val)
            }
        }
        return result
    }
}
