import Foundation

public enum BHError: Error, LocalizedError, Sendable, Equatable {
    case invalidRUT
    case emptyPassword
    case invalidCredentials
    case sessionExpired
    case validation(String)
    case siiMessage(String)
    case network(URLError.Code)
    case server(statusCode: Int)
    case unexpectedResponse
    case parsing(stage: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidRUT:
            return "El RUT ingresado no es válido."
        case .emptyPassword:
            return "Ingresa tu Clave Tributaria."
        case .invalidCredentials:
            return "RUT o Clave Tributaria incorrectos, o el SII no permitió iniciar sesión."
        case .sessionExpired:
            return "Tu sesión con el SII expiró. Vuelve a intentar."
        case .validation(let message):
            return message
        case .siiMessage(let message):
            return message
        case .network(let code):
            switch code {
            case .notConnectedToInternet:
                return "Sin conexión a internet."
            case .timedOut:
                return "El SII tardó demasiado en responder. Intenta nuevamente."
            default:
                return "Error de conexión con el SII (\(code.rawValue))."
            }
        case .server(let statusCode):
            return "El SII respondió con un error del servidor (HTTP \(statusCode))."
        case .unexpectedResponse:
            return "Respuesta inesperada del SII."
        case .parsing(let stage):
            return "No se pudieron interpretar los datos del SII (\(stage))."
        case .cancelled:
            return "Operación cancelada."
        }
    }
}
