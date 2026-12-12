# Spec — Boletas de Honorarios CL (iOS)

> **Versión:** 0.1 (borrador) · **Fecha:** 12-12-2026 · **Estado:** En revisión
> **Fuente de referencia:** librería Python `BH-LIB` (`/Users/franciscobarra/Desktop/BH-LIB`)

---

## 1. Visión

App nativa para iPhone/iPad que permite a un trabajador independiente chileno **consultar, listar, resumir, descargar y (en una fase posterior) emitir** sus Boletas de Honorarios Electrónicas (BHE) emitidas en el SII, con una experiencia 100 % nativa que sigue las Human Interface Guidelines de Apple.

**Principios**

1. **Privacidad primero:** las credenciales y los datos nunca salen del dispositivo, salvo para ir directo a `*.sii.cl`. No hay backend propio.
2. **Paridad y luego mejoras:** primero replicamos 1:1 la librería Python en Swift (`BHKit`) y después sumamos lo que la librería no hace.
3. **Nativo de verdad:** SwiftUI, Swift Concurrency, SwiftData, Swift Charts, Keychain, Face ID, Widgets y App Intents. Cero dependencias de terceros en el MVP.
4. **Arquitectura hexagonal:** mantenemos la separación dominio / aplicación / adaptadores de la librería original.

---

## 2. Análisis de la librería fuente (BH-LIB)

### 2.1 Qué hace hoy

| Capacidad | Implementación Python | Endpoint SII |
|---|---|---|
| Login con RUT + clave | `SiiPasswordAuthAdapter.login` | `POST https://zeusr.sii.cl/cgi_AUT2000/CAutInicio.cgi` |
| Informe anual de BHE emitidas | `SiiService.get_annual_report_html` + `ParsingService.parse_annual_report_from_html` | `GET https://loa.sii.cl/cgi_IMT/TMBCOC_InformeAnualBhe.cgi` |
| Informe mensual (detalle de boletas) | `get_monthly_report_html` + `parse_monthly_report_from_html` | `GET https://loa.sii.cl/cgi_IMT/TMBCOC_InformeMensualBhe.cgi` |
| PDF de una boleta | `download_invoice_pdf(barcode)` | `GET https://loa.sii.cl/cgi_IMT/TMBCOT_ConsultaBoletaPdf.cgi` |
| Home Mi SII (validar sesión) | `get_home_html` / `looks_like_home` | `GET https://misiir.sii.cl/cgi_misii/siihome.cgi` |

### 2.2 Cómo funciona el parsing

El SII no entrega JSON: devuelve HTML (**ISO-8859-1**) con un `<script>` que llena arrays JS:

```js
var xml_values = new Array();
xml_values['nombre_contribuyente'] = "LUIS FRANCISCO BARRA SANDOVAL ";
xml_values['suma_honorarios'] = 0;
xml_values['suma_honorarios'] += 123244;            // ← acumulación: hay que ejecutar JS
arr_informe_mensual['totalhonorarios_1'] = formatMiles("123244",'.');
```

Python lo resuelve con BeautifulSoup + QuickJS: reemplaza `new Array()` por `{}`, quita `formatMiles(x, '.')`, evalúa y hace `JSON.stringify`.
**En Swift usaremos `JavaScriptCore`**, que viene en el sistema, así que el reemplazo es directo y sin dependencias.

### 2.3 Diccionario de claves SII → modelo

**Informe anual (`xml_values`)**

| Clave | Campo | Notas |
|---|---|---|
| `nombre_contribuyente` | `taxpayerName` | trim |
| `rut_arrastre` + `dv_arrastre` | `rut` | |
| `anio_consulta` | `year` | |
| `es_sociedad_profesionales` | `isProfessionalPartnership` | `"SI"` → true |
| `{mes}1` | `grossFee` (honorario bruto) | `mes` ∈ ene…dic |
| `{mes}2` | `thirdPartyWithholding` (retención de terceros) | |
| `{mes}3` | `taxpayerWithholding` (retención del contribuyente) | |
| `{mes}4` / `{mes}5` | `startFolio` / `endFolio` | opcionales |
| `{mes}6` / `{mes}7` | `issuedCount` / `voidedCount` | vigentes / anuladas |
| `sum{mes}` | `netAmount` (líquido) | |
| `tot1…tot7`, `sumtot` | totales anuales | misma semántica |

**Informe mensual:** `xml_values` (globales: `total_boletas`, `mes_consulta`, `porcentaje_retencion`, `pagina_solicitada`, `suma_honorarios`, `suma_retencion_emisor`, `suma_retencion_receptor`, `suma_liquido`) + `arr_informe_mensual` con sufijo `_{i}`: `nroboleta`, `usuemisor`, `fechaemision`, `rutreceptor`, `dvreceptor`, `nombrereceptor`, `fecha_boleta`, `totalhonorarios`, `es_soc_profesional`, `email_envio`, `retencion_emisor`, `retencion_receptor`, `honorariosliquidos`, `estado`, `fechaanulacion`, `codigobarras`.

### 2.4 Brechas y bugs de la librería que corregimos en Swift

| # | Problema en Python | Solución en `BHKit` |
|---|---|---|
| G1 | No valida el dígito verificador (módulo 11) | Tipo `RUT` con validación mod-11 |
| G2 | Solo trae `pagina_solicitada=0`; si hay más boletas que las de una página, las pierde | Paginación automática hasta completar `total_boletas` (**ver P3**) |
| G3 | No re-autentica si la sesión expira | Re-login automático y transparente (1 reintento) |
| G4 | Todo error es `AuthError` y a veces incluye HTML del SII en el mensaje | `BHError` tipado; nunca se loguea HTML ni credenciales |
| G5 | Fechas y estado como `String` | `Date` y `enum InvoiceStatus` (se conserva el valor original) |
| G6 | `InvoiceDetail` guarda una referencia al servicio para `get_pdf()` | Modelos puros (`Sendable`, `Codable`); PDF vía `client.pdf(for:)` |
| G7 | `get_issued_invoices` devuelve `Union[...]`; `month=0` se trata como anual | Dos métodos separados y tipados; `Month` como enum |
| G8 | No soporta cancelación ni timeouts globales | `async/await` con cancelación cooperativa |

---

## 3. Alcance por versión

| Funcionalidad | MVP 1.0 | 1.1 | 2.0 |
|---|:-:|:-:|:-:|
| Login RUT + clave, Keychain, Face ID | ✅ | | |
| Resumen anual (KPIs + gráfico) | ✅ | | |
| Listado mensual y detalle de boleta | ✅ | | |
| PDF: ver, compartir y guardar en Archivos | ✅ | | |
| Búsqueda, filtros y ordenamiento | ✅ | | |
| Caché offline (SwiftData) | ✅ | | |
| Calculadora bruto ↔ líquido | ✅ | | |
| Vista de clientes (receptores) agregada | | ✅ | |
| Exportar CSV / PDF de resumen | | ✅ | |
| Widgets (pantalla de inicio y bloqueada) | | ✅ | |
| App Intents / Siri / Atajos / Spotlight | | ✅ | |
| Comparación interanual | | ✅ | |
| **Emitir boleta** | | | ✅ |
| Anular boleta | | | ✅ |
| Boletas recibidas (de terceros) | | | ✅ |
| Multi-cuenta (varios RUT) | | | ✅ |

> ⚠️ **Emitir, anular y recibidas no existen en BH-LIB.** Hay que investigar esos flujos del SII (capturar requests y HTML) y crear fixtures antes de implementarlos. Por eso quedan en 2.0.

---

## 4. Arquitectura

### 4.1 Módulos

```mermaid
flowchart TD
    subgraph App["App (SwiftUI)"]
        UI["Features: Login, Resumen, Boletas, Calculadora, Ajustes"]
        VM["@Observable Stores"]
        Store["Persistencia (SwiftData)"]
        Ext["Widgets / App Intents"]
    end
    subgraph BHKit["BHKit (Swift Package local)"]
        Facade["BHClient (actor) — fachada"]
        subgraph Application
            Svc["SIIService"]
            Parse["ReportParser"]
            JS["JSValuesExtractor"]
        end
        subgraph Domain
            Models["Modelos, RUT, BHError"]
            Ports["Protocolos (puertos)"]
        end
        subgraph Adapters
            Auth["SIIPasswordAuthenticator"]
            HTTP["URLSessionHTTPClient"]
            JSC["JavaScriptCoreEvaluator"]
        end
    end
    UI --> VM --> Facade
    VM --> Store
    Ext --> Facade
    Facade --> Svc & Parse
    Parse --> JS --> JSC
    Svc --> Auth & HTTP
    Application --> Ports
    Adapters -.implementa.-> Ports
```

- **`BHKit`** es un Swift Package local (`Packages/BHKit`), compilable y testeable sin la app. Así queda reutilizable (macOS, CLI, widgets).
- Targets del paquete: `BHDomain`, `BHCore` (aplicación + fachada), `BHSII` (adaptadores) y `BHKitTestSupport` (fixtures y mocks).
- **Swift 6 language mode** con *strict concurrency* completo. Hoy el proyecto está en `SWIFT_VERSION = 5.0` y hay que subirlo.

### 4.2 Mapeo Python → Swift

| Python | Swift |
|---|---|
| `BH` (fachada) | `actor BHClient` |
| `Credentials` | `struct Credentials: Sendable` (la clave solo vive en memoria y en Keychain) |
| `AuthenticationPort` (ABC) | `protocol Authenticating: Sendable` |
| `SiiPasswordAuthAdapter` | `struct SIIPasswordAuthenticator: Authenticating` |
| `requests.Session` + `Retry` | `protocol HTTPClient` → `URLSessionHTTPClient` (cookies propias + `RetryPolicy`) |
| `SiiService` | `struct SIIService` |
| `JsParsingService` (BS4 + QuickJS) | `JSValuesExtractor` + `protocol JSEvaluating` → `JavaScriptCoreEvaluator` |
| `ParsingService` | `struct ReportParser` |
| `AnnualReport`, `MonthlyReport`, `InvoiceDetail`, … | `struct`s `Sendable, Codable, Hashable` |
| `PDF` (bytes/base64/save) | `struct InvoicePDF { data: Data; fileURL }` + `Transferable` |
| `AuthError` | `enum BHError: LocalizedError` |
| `format_rut` | `RUT.formatted` (`12.345.678-9`) |

---

## 5. Especificación de BHKit

### 5.1 Dominio

```swift
public struct RUT: Hashable, Sendable, Codable, CustomStringConvertible {
    public let number: Int          // 12345678
    public let checkDigit: Character // "0"..."9" | "K"
    public init(_ string: String) throws(BHError) // acepta "12.345.678-9", "12345678-9", "123456789"
    public var formatted: String     // "12.345.678-9"
    public var plain: String         // "12345678-9"
    public static func checkDigit(for number: Int) -> Character // módulo 11
}

public enum Month: Int, CaseIterable, Sendable, Codable { case january = 1, …, december
    var siiAbbreviation: String  // "ene"…"dic"
}

public enum InvoiceStatus: Sendable, Codable, Hashable {
    case valid          // estado "N" (vigente) — verificado en vivo 12-12-2026
    case voided         // estado "S" (anulada; la UI del SII muestra "ANUL") — verificado en vivo
    case unknown(String)
}

public struct AnnualReport: Sendable, Codable, Hashable {
    public let taxpayerName: String
    public let rut: RUT
    public let year: Int
    public let isProfessionalPartnership: Bool
    public let totals: Totals
    public let months: [MonthSummary]   // siempre 12
}

public struct Totals: Sendable, Codable, Hashable {   // también se usa en MonthSummary
    public let grossFee: Int                // CLP (sin decimales)
    public let thirdPartyWithholding: Int
    public let taxpayerWithholding: Int
    public let startFolio: Int?
    public let endFolio: Int?
    public let issuedCount: Int
    public let voidedCount: Int
    public let netAmount: Int
}

public struct MonthSummary: Sendable, Codable, Hashable, Identifiable {
    public let month: Month
    public let totals: Totals
    public var id: Month { month }
}

public struct MonthlyReport: Sendable, Codable, Hashable {
    public let taxpayerName: String
    public let rut: RUT
    public let year: Int
    public let month: Month
    public let withholdingRate: Decimal?   // `porcentaje_retencion` (ver P5)
    public let totalInvoices: Int
    public let totalFees: Int
    public let totalIssuerWithholding: Int
    public let totalRecipientWithholding: Int
    public let totalNetAmount: Int
    public let invoices: [Invoice]
}

public struct Invoice: Sendable, Codable, Hashable, Identifiable {
    public let number: Int
    public let issuerName: String
    public let issueDate: Date              // "dd/MM/yyyy" en zona America/Santiago
    public let recipientRUT: RUT?           // opcional: puede faltar o venir malformado
    public let recipientName: String
    public let totalFee: Int
    public let issuerWithholding: Int
    public let recipientWithholding: Int
    public let netAmount: Int
    public let status: InvoiceStatus
    public let rawStatus: String
    public let voidDate: Date?
    public let barcode: String              // clave para el PDF
    public let isProfessionalPartnership: Bool
    public let deliveryEmail: String?
    public var id: String { barcode }
}

public struct InvoicePDF: Sendable { public let invoiceNumber: Int; public let data: Data }
```

> **Dinero:** `Int` en CLP. Nunca `Double`. Para mostrarlo usamos `IntegerFormatStyle.Currency(code: "CLP")` con locale `es_CL` → `$123.244`.

### 5.2 Errores

```swift
public enum BHError: Error, Sendable, Equatable {
    case invalidRUT
    case emptyPassword
    case invalidCredentials          // el SII rechazó RUT/clave
    case accountLocked               // clave bloqueada (detectar mensaje SII)
    case sessionExpired              // se reintenta login 1 vez antes de exponerlo
    case network(URLError.Code)
    case server(statusCode: Int)
    case unexpectedResponse          // p. ej. el PDF no es application/pdf
    case parsing(stage: String)      // sin HTML ni datos sensibles
    case cancelled
}
```

### 5.3 Puertos

```swift
public protocol HTTPClient: Sendable {
    func send(_ request: HTTPRequest) async throws(BHError) -> HTTPResponse
    func clearCookies() async
}
public protocol Authenticating: Sendable {
    func login(credentials: Credentials, using http: HTTPClient) async throws(BHError)
}
public protocol JSEvaluating: Sendable {
    func evaluateObject(script: String, variable: String) throws(BHError) -> [String: JSONValue]
}
```

### 5.4 Flujo de autenticación (paridad con `client.py`)

```mermaid
sequenceDiagram
    participant C as BHClient
    participant A as SIIPasswordAuthenticator
    participant Z as zeusr.sii.cl
    participant M as misiir.sii.cl
    C->>A: login(credentials)
    A->>Z: GET IngresoRutClave.html (precarga cookies, error no fatal)
    A->>Z: POST CAutInicio.cgi (form-urlencoded)
    Z-->>A: 200 + HTML (posible location.replace("…"))
    alt hay redirect JS
        A->>A: set cookie NETSCAPE_LIVEWIRE.locexp (+2h)
        A->>M: GET url del redirect
    else
        A->>M: GET siihome.cgi
    end
    M-->>A: HTML
    A->>A: looksLikeHome? (URL contiene siihome.cgi o marcadores de texto)
    A-->>C: OK o BHError.invalidCredentials
```

- **Body del POST:** `rut`, `dv` (en mayúscula), `referencia=https://misiir.sii.cl/cgi_misii/siihome.cgi`, `411=""`, `rutcntr=12.345.678-9`, `clave`.
- **Headers:** los mismos que en Python (User-Agent de navegador de escritorio, `Accept-Language: es-ES,es-CL;q=0.5`, `Origin`, `Referer`, `Sec-Fetch-*`). Se definen en un único `SIIHeaders` para poder ajustarlos.
- **Detección de error de login:** además de `looksLikeHome`, parsear los mensajes típicos del SII (clave incorrecta o bloqueada) para devolver un `BHError` específico. Primero hay que capturar fixtures reales (**P4**).
- **Cookies:** `URLSessionConfiguration.ephemeral` con un `HTTPCookieStorage` propio por cliente. Las cookies **no** se persisten en disco; si la app pasa a background y vuelve tras más de 30 min, se hace re-login.

### 5.5 Requests de datos

| Método | URL | Query |
|---|---|---|
| Anual | `loa.sii.cl/cgi_IMT/TMBCOC_InformeAnualBhe.cgi` | `rut_arrastre`, `dv_arrastre`, `cbanoinformeanual` |
| Mensual | `loa.sii.cl/cgi_IMT/TMBCOC_InformeMensualBhe.cgi` | `cbanoinformemensual`, `cbmesinformemensual` (`"01"`), `dv_arrastre`, `pagina_solicitada`, `rut_arrastre` |
| PDF | `loa.sii.cl/cgi_IMT/TMBCOT_ConsultaBoletaPdf.cgi` | `txt_codigobarras`, `veroriginal=si`, `origen=PROPIOS`, `enviar=si` |

- **Decodificación:** el body se decodifica como `String.Encoding.isoLatin1`; si no hay `charset` en la respuesta, se intenta `windowsCP1252` como respaldo.
- **Timeouts:** 15 s en HTML y 20 s en PDF, igual que Python.
- **Retry:** 3 intentos con backoff exponencial (0,6 s · 2ⁿ) ante 429/500/502/503/504, solo en GET. Igual que `build_session_with_retries`.
- **Sesión expirada:** si una respuesta de datos parece la página de login, o el PDF no es `application/pdf`, se hace `relogin()` y se reintenta una vez (**G3**).
- **Paginación:** iterar `pagina_solicitada = 0, 1, …` hasta juntar `total_boletas` o hasta que una página llegue vacía (**G2**, ver P3).

### 5.6 Extracción JS (JavaScriptCore)

1. Buscar los bloques `<script>…</script>` con regex (`Regex` de Swift, sin dependencia de un parser HTML).
2. Elegir el bloque que contiene `var <nombre> = new Array();`.
3. Crear un `JSContext` nuevo por evaluación, aislado y sin acceso a red:
   - Inyectar `function formatMiles(v, sep) { return v; }`. Es más robusto que la sustitución por regex que usa Python.
   - Reemplazar `new Array()` por `{}` para que `JSON.stringify` serialice las claves.
   - Fijar `exceptionHandler` y convertir cualquier excepción en `BHError.parsing`.
4. Evaluar `script + "\nJSON.stringify(<nombre>);"` y decodificar a `[String: JSONValue]`.
5. `safeInt`: acepta `Int` o `String`, quita `.` y espacios, y devuelve 0 si viene vacío. Paridad con `_safe_int`.

> El mensual necesita **ejecutar** el script porque los totales se acumulan con `+=`. Por eso no basta con parsear el texto con regex.

### 5.7 Fachada pública

```swift
public actor BHClient {
    public init(rut: RUT, password: String,
                http: HTTPClient = URLSessionHTTPClient(),
                authenticator: Authenticating = SIIPasswordAuthenticator())

    public func login() async throws(BHError)
    public func annualReport(year: Int) async throws(BHError) -> AnnualReport
    public func monthlyReport(year: Int, month: Month) async throws(BHError) -> MonthlyReport
    public func pdf(for invoice: Invoice) async throws(BHError) -> InvoicePDF
    public func pdf(barcode: String) async throws(BHError) -> InvoicePDF
    public func logout() async            // limpia cookies y estado
}
```

A diferencia de Python, el `init` **no** hace login. El login es explícito o perezoso: se hace en la primera llamada si no hay sesión.

### 5.8 Emisión y anulación (2.0) — flujo verificado en vivo el 12-12-2026

> Flujo verificado en vivo mediante emisión y anulación controlada. En el informe mensual una boleta anulada aparece con `estado = "S"` y `fechaanulacion`; en el informe anual incrementa `voided_count` y los totales del mes excluyen boletas anuladas.

> [!WARNING]
> Para 66.666.666-6 el SII cambia el receptor a **"NACIONALES SIN RUT (USO EXCLUSIVO F-29, NO USAR PARA PRUEBAS)"**. Ese RUT **no debe usarse para pruebas**. Las pruebas futuras deben ir contra fixtures/mocks y nunca contra producción.

**Requisitos HTTP comunes:** todos los POST van como `application/x-www-form-urlencoded` (ISO-8859-1), con la sesión autenticada y **`Referer` de la página anterior**. Sin `Referer`, el SII responde *"I015: host no definido"*. Base: `https://loa.sii.cl/cgi_IMT/`.

**Emisión**

| Paso | Request | Campos clave | Efecto |
|---|---|---|---|
| E0 | `GET TMBECN_ValidaTimbrajeContrib.cgi?modo=1` (`modo=2` = con datos de la boleta anterior) | Devuelve `xml_values`: `rut_autentificado`, `dv_autentificado`, `PorcentajeRetencion`, `es_sociedad_profesionales`, `sin_destinatario` | Solo lectura |
| E1 | `POST TMBECN_PresentaDatosBoleta.cgi` | `rut_arrastre`, `dv_arrastre`, `sin_destinatario=NO`, `OptTipoRetencion` = `RETRECEPTOR` \| `RETCONTRIBUYENTE` | Solo lectura: devuelve el formulario. Su `xml_values` trae `razon_social`, `glosa_actividad`, `num_ult_boleta`, `fecha_ult_boleta`, `tipo_retencion`, `dia/mes/anio_actual`, `tiempo`, y `arr_direcciones` (domicilios del emisor: `iddir{n}`, `descdir{n}`, `cod_comuna{n}`) |
| E2 | `POST TMBECN_ConfirmaTimbrajeContrib.cgi` | Ocultos: `dia_actual`, `mes_actual`, `anio_actual`, `rut_arrastre`, `dv_arrastre`, `sin_destinatario`, `OptTipoRetencion`, `hdn_muestra_glosa` (`si`/`no`/`vacio`), `hdn_glosa_actividad`, `cantidad_filas_ingreso` (4 + extras), `txt_comuna_destinatario`. Emisor: `cbo_domicilio` (= `iddir`), `txt_comuna`, `txt_telefono`, `txt_fax`. Fecha: `cbo_dia_boleta`, `cbo_mes_boleta`, `cbo_anio_boleta` (2 dígitos / 4 dígitos). Receptor: `txt_rut_destinatario` (máx. 8), `txt_dv_destinatario`, `txt_nombres_destinatario` (máx. 50), `txt_domicilio_destinatario` (máx. 100), `cod_region`, `cbo_comuna` (código, p. ej. `13101`). Prestaciones: `desc_prestacion_{1..n}` (máx. 100), `valor_prestacion_{1..n}` (máx. 8 dígitos). Las filas > 4 también van en `hidden_data_cantidad`, `hidden_data_descripciones` y `hidden_data_valores` (CSV) | **Previsualización**, todavía no emite |
| E3 | `POST TMBECN_BoletaHonorariosElectronica.cgi` | Reenvía los campos ocultos de E2: `dia_actual`, `mes_actual`, `anio_actual`, `rut_arrastre`, `dv_arrastre`, `OptTipoRetencion`, `cantidad_filas_ingreso`, `CantidadFilas`, `cbo_domicilio`, `cbo_dia_boleta`, `cbo_mes_boleta`, `cbo_anio_boleta`, `txt_rut_destinatario`, `txt_dv_destinatario`, `txt_nombres_destinatario`, `txt_domicilio_destinatario`, `txt_comuna_destinatario`, `hdn_muestra_glosa`, `hdn_glosa_actividad`, `sin_destinatario`, `txt_email_contribuyente`, `origen=SEPTIMO`, `desc_prestacion_{1..n}`, `valor_prestacion_{1..n}` | **EMITE** (irreversible) |
| E4 | Resultado | HTML con `BOLETA DE HONORARIOS ELECTRONICA N° {folio}`, código de barras, iframe `/IMT/pdf/bhe_{rut}-{folio}.html`. Acciones: `TMBECN_PresentaDatosEnvio.cgi` (enviar por email) | — |

**Validaciones del cliente SII que hay que replicar** (`/IMT/js/TMBECN_Emision.js`):
- No se puede emitir a uno mismo (`rut_arrastre == txt_rut_destinatario`).
- Si se elige `RETCONTRIBUYENTE`, el receptor tiene RUT > 50.000.000 (persona jurídica) y el emisor < 50.000.000, el SII muestra un `confirm()` que **sugiere cambiar a `RETRECEPTOR`**, porque las personas jurídicas deben retener. La app debe mostrar el mismo aviso y dejar que el usuario elija.
- Campos obligatorios y tipos (`validaTodo`, `revDetalleBoleta`).

**Anulación**

| Paso | Request | Campos | Efecto |
|---|---|---|---|
| A0 | `GET TMBANU_PrevalidaAnulacion.cgi` | Ocultos `rut_arrastre`, `dv_arrastre`, `origen=SEXTO` | Solo lectura |
| A1 | `POST TMBANU_ConfirmarAnulacion.cgi` | `Txt_BoletaAnular` (folio, máx. 10), `OptCausaAnulacion`: `1` = no se pagó, `2` = no se prestó el servicio, `3` = error de digitación | Previsualización de la boleta a anular |
| A2 | `POST TMBANU_RecepcionAnulacion.cgi` | Reenvía los campos ocultos de A1: `rut_arrastre`, `dv_arrastre`, `Txt_CodigoCausa`, `Txt_BoletaAnular` | **ANULA** y devuelve `Número de transacción` + mensaje de éxito |

**API propuesta**

```swift
public struct InvoiceDraft: Sendable {
    public var withholding: WithholdingMode          // .recipient (RETRECEPTOR) | .issuer (RETCONTRIBUYENTE)
    public var date: Date
    public var recipient: Recipient                  // rut, name, address, regionCode, communeCode
    public var services: [ServiceLine]               // 1...n (description ≤100, amount ≤ 99.999.999)
    public var showActivityGloss: Bool
    public var issuerAddressID: String?              // de arr_direcciones; por defecto el primero
}
public struct IssuancePreview: Sendable { gross, withholding, net, rate, recipientDisplayName, warnings: [IssuanceWarning], token }
public struct IssuedInvoice: Sendable { folio, barcode, issuedAt, recipientDisplayName }
public enum VoidReason: String, Sendable { case notPaid = "1", serviceNotProvided = "2", typo = "3" }

extension BHClient {
    func issuanceContext() async throws(BHError) -> IssuanceContext            // E0+E1: domicilios, glosa, último folio
    func preview(_ draft: InvoiceDraft) async throws(BHError) -> IssuancePreview // E2 (no emite)
    func issue(_ preview: IssuancePreview) async throws(BHError) -> IssuedInvoice // E3 (emite)
    func previewVoid(folio: Int, reason: VoidReason) async throws(BHError) -> VoidPreview // A1
    func void(_ preview: VoidPreview) async throws(BHError) -> VoidReceipt       // A2 (anula)
}
```

- `issue` y `void` **solo** aceptan un preview obtenido en la misma sesión. Así es imposible emitir o anular sin pasar por la previsualización.
- **Nunca** se reintentan automáticamente (ni por retry de red ni por re-login). Si hay un timeout en E3 o A2, se consulta el informe mensual para saber si la operación se hizo antes de ofrecer reintentar. Esto evita emitir boletas duplicadas.

---

## 6. App: experiencia de usuario

### 6.1 Navegación

- **iPhone:** `TabView` con la API `Tab` (iOS 18+) y el estilo Liquid Glass del sistema.
- **iPad / Mac:** `.tabViewStyle(.sidebarAdaptable)` con `NavigationSplitView` para listas y detalles.

| Tab | SF Symbol | Contenido |
|---|---|---|
| Resumen | `chart.bar.xaxis` | Dashboard anual |
| Boletas | `doc.text` | Lista por mes, búsqueda y filtros |
| Calculadora | `function` | Bruto ↔ líquido |
| Ajustes | `gearshape` | Cuenta, seguridad, caché, acerca de |
| *(role: .search)* | `magnifyingglass` | Búsqueda global (número, receptor, RUT, monto) |

### 6.2 Pantallas

**L1 — Bienvenida / Login**
- Hero breve con la propuesta de valor y una nota de privacidad ("Tus datos solo viajan entre tu iPhone y el SII").
- Campo RUT con formato automático mientras se escribe (`12.345.678-9`), validación mod-11 en vivo, `keyboardType(.asciiCapable)` y soporte para `K`.
- Campo Clave Tributaria (`SecureField`, `textContentType(.password)`) para que funcione el autollenado del llavero o de Contraseñas.
- Toggle "Recordar en este dispositivo" (Keychain) y "Desbloquear con Face ID".
- Botón primario `.borderedProminent` que muestra un `ProgressView` mientras carga. Los errores van inline bajo el campo, no en alert.
- Enlace "¿Olvidaste tu clave?" que abre la página de recuperación del SII en `SFSafariViewController`.

**R1 — Resumen (Dashboard)**
- Selector de año en la toolbar (`Menu` con los años disponibles, desde el año actual hacia atrás).
- Tarjetas KPI: **Bruto**, **Retención**, **Líquido**, **Boletas emitidas** y **Anuladas**.
- Gráfico Swift Charts de barras por mes (bruto, con líquido apilado o superpuesto), interactivo con `chartXSelection` para ver el detalle de cada mes.
- Lista de los 12 meses (`MonthSummary`), donde cada fila navega al M1 de ese mes. Los meses sin boletas se ven atenuados.
- Badge "Sociedad de profesionales" si corresponde.
- Pull-to-refresh y la marca de tiempo "Actualizado hace 5 min".

**M1 — Boletas del mes**
- Header con los totales del mes.
- `List` de boletas. Cada fila muestra N°, receptor, fecha, monto bruto y un chip de estado (Vigente / Anulada en rojo y tachada).
- `.searchable` por receptor, RUT o N°. Filtros con `Menu`: estado, ordenar por fecha, monto o N°.
- Swipe actions: **Compartir PDF** y **Copiar N°**. `contextMenu` con vista previa del PDF.
- Cambio de mes con flechas en la toolbar o con un `Picker`.
- Vacío: `ContentUnavailableView("Sin boletas este mes", systemImage: "doc.text")`.

**D1 — Detalle de boleta**
- `Form` agrupado:
  - **Boleta:** N°, fecha, estado y fecha de anulación.
  - **Receptor:** nombre, RUT y email de envío.
  - **Montos:** bruto, retención emisor, retención receptor y **líquido** destacado.
  - **Código de barras:** valor con botón de copiar.
- Acciones: **Ver PDF** (`QuickLookPreview` / `PDFKit`), `ShareLink` (con `Transferable` que exporta `boleta_<N>.pdf`) y **Guardar en Archivos**.

**C1 — Calculadora**
- Entrada de monto y segmento **Bruto → Líquido** / **Líquido → Bruto**.
- Año, que determina la tasa de retención (tabla configurable, Ley 21.133):

  | Año | 2024 | 2025 | 2026 | 2027 | 2028+ |
  |---|---|---|---|---|---|
  | Retención | 13,75 % | 14,5 % | 15,25 % | 16 % | 17 % |

- Fórmulas: `líquido = bruto − round(bruto × tasa)` y `bruto = ceil(líquido / (1 − tasa))`, con verificación inversa.
- Botón "Copiar" para cada resultado.

**S1 — Ajustes**
- Cuenta: nombre del contribuyente, RUT y **Cerrar sesión** (borra Keychain, caché y PDFs, con confirmación destructiva).
- Seguridad: bloqueo con Face ID / Touch ID / código, y "Ocultar montos" (modo privacidad que reemplaza montos por `•••`).
- Datos: tamaño de la caché, **Borrar caché** y "Descargar PDFs automáticamente" (off por defecto).
- Acerca de: versión, aviso legal ("App no oficial, no afiliada al SII") y licencias.

**1.1 — Clientes (K1):** agrega `Invoice` por `recipientRUT` en el año. Muestra un ranking por monto, el número de boletas y la última fecha, y desde cada cliente se puede ver la lista de sus boletas.

**1.1 — Exportar:** CSV de boletas del año o del mes (UTF-8 con BOM para Excel, `;` como separador) y PDF de resumen anual generado con `ImageRenderer`.

**2.0 — Emitir (E1):** formulario de receptor (RUT con autocompletado desde Clientes), prestaciones (descripción y monto), quién retiene (emisor o receptor) y una previsualización con el cálculo. Requiere **doble confirmación** y un resumen final, porque emitir es un acto tributario irreversible (solo se puede anular). Se diseña cuando estén documentados los endpoints (**P1**).

### 6.3 Lineamientos HIG aplicados

- **Liquid Glass / materiales del sistema:** no se pintan fondos custom en barras ni tabs; se usa `.glassEffect` solo en elementos flotantes (por ejemplo, el botón de acción del detalle).
- **Tipografía:** estilos semánticos (`.largeTitle`, `.headline`, …) con soporte completo de **Dynamic Type** hasta AX5. Los montos usan `.monospacedDigit()`.
- **Color:** colores semánticos y `AccentColor` del asset catalog. El estado no depende solo del color (Anulada = rojo + tachado + texto).
- **Modo oscuro** y **Aumentar contraste** verificados en todas las pantallas.
- **VoiceOver:**
  - Montos con `accessibilityLabel` legible ("123.244 pesos").
  - Gráfico con `AXChartDescriptor`.
  - Filas agrupadas con `.accessibilityElement(children: .combine)`.
- **Localización:** español de Chile (`es-CL`) como idioma base con String Catalogs. Moneda CLP sin decimales, fechas `dd-MM-yyyy` y zona horaria `America/Santiago`. Inglés como segundo idioma (opcional).
- **Feedback:** `sensoryFeedback(.success)` al terminar una descarga y `.error` en fallos. Los errores de red se muestran con un banner no bloqueante y botón "Reintentar".
- **Estados:** cada pantalla define *loading* (skeleton con `.redacted(reason: .placeholder)`), *vacío*, *error* y *contenido*.

---

## 7. Capa de estado y persistencia

### 7.1 Stores (`@Observable`, `@MainActor`)

- `SessionStore`: estado de autenticación (`.signedOut`, `.authenticating`, `.signedIn(profile)`, `.locked`) y dueño del `BHClient`.
- `ReportsStore`: carga y caché de reportes anuales y mensuales; aplica la política de caché y deduplica requests en curso.
- `PDFStore`: descarga y caché de PDFs.

### 7.2 SwiftData (caché)

| Modelo | Clave | Contenido |
|---|---|---|
| `CachedAnnualReport` | `rut + year` | JSON codificado del `AnnualReport` + `fetchedAt` |
| `CachedMonthlyReport` | `rut + year + month` | JSON del `MonthlyReport` + `fetchedAt` |
| `CachedInvoice` | `barcode` | campos indexados para búsqueda global y Spotlight |

**Política de frescura**

| Periodo | TTL |
|---|---|
| Mes o año en curso | 15 min |
| Mes anterior | 24 h (pueden aparecer anulaciones) |
| Meses más antiguos | 7 días, o manual con pull-to-refresh |

- Estrategia *stale-while-revalidate*: se muestra la caché al instante y se actualiza en segundo plano.
- PDFs en `Library/Caches/PDFs/<barcode>.pdf` con `FileProtectionType.complete`.
- Se elimina `Item.swift` del template y se reemplaza por estos modelos.

---

## 8. Seguridad y privacidad

1. **Credenciales en Keychain:** `kSecClassGenericPassword` con `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. Si se activa Face ID, se agrega `SecAccessControl` con `.biometryCurrentSet`. Nunca se guardan en `UserDefaults` ni en SwiftData.
2. **Bloqueo de app:** `LocalAuthentication` al abrir y al volver de background (umbral configurable). El snapshot del app switcher se oculta con un overlay de privacidad.
3. **Red:** solo HTTPS a `*.sii.cl`, con ATS por defecto y sin excepciones. Hay una allow-list de hosts en `URLSessionHTTPClient`.
4. **Logging:** `os.Logger` con `privacy: .private` para RUT y montos. Nunca se loguean la clave, las cookies ni el HTML.
5. **Sin analítica ni tracking.** `PrivacyInfo.xcprivacy` declara el uso de APIs requeridas (UserDefaults, file timestamps) y que no se recolectan datos.
6. **Data Protection:** entitlement `NSFileProtectionComplete` para toda la app.
7. **Cerrar sesión** borra el Keychain, el store de SwiftData, los PDFs y las cookies.

---

## 9. Extensiones del sistema (1.1)

- **Widgets (WidgetKit):**
  - Pequeño: líquido del mes.
  - Mediano: bruto, líquido y N° de boletas, con mini gráfico.
  - Pantalla bloqueada: líquido del mes.
  - Los datos salen de la caché compartida por App Group (no hacen login desde el widget). Respetan el modo "Ocultar montos".
- **App Intents:** `GetMonthlyTotalIntent` ("¿Cuánto facturé este mes?"), `GetAnnualSummaryIntent` y `OpenInvoiceIntent`. `AppShortcutsProvider` con frases en es-CL.
- **Spotlight:** indexar boletas (N°, receptor y fecha) con `CSSearchableItem` y abrirlas por deep link.
- **Deep links:** `bhcl://invoice/<barcode>`, `bhcl://month/2026/11`.

---

## 10. Estructura del proyecto

```
boletas de honorarios cl/
├── docs/SPEC.md
├── Packages/BHKit/
│   ├── Package.swift                      # swift-tools 6.x, iOS 18+/macOS 15+
│   ├── Sources/
│   │   ├── BHDomain/   (RUT, Month, Models, BHError, Ports)
│   │   ├── BHCore/     (BHClient, SIIService, ReportParser, JSValuesExtractor)
│   │   └── BHSII/      (SIIPasswordAuthenticator, URLSessionHTTPClient, JavaScriptCoreEvaluator, SIIEndpoints, SIIHeaders)
│   └── Tests/
│       ├── BHDomainTests/   (RUT mod-11, formato)
│       ├── BHCoreTests/     (parser con fixtures, paginación, re-login)
│       └── Fixtures/        (anual.html, mensual.html, login_ok.html, login_error.html, …)
├── boletas de honorarios cl/              # target app
│   ├── App/            (App entry, RootView, AppEnvironment)
│   ├── Features/
│   │   ├── Login/  Summary/  Invoices/  InvoiceDetail/  Calculator/  Settings/  Clients/
│   ├── Stores/         (SessionStore, ReportsStore, PDFStore)
│   ├── Persistence/    (SwiftData models, CacheContainer)
│   ├── Security/       (KeychainStore, BiometricGate)
│   ├── DesignSystem/   (KPICard, AmountText, StatusChip, formatos CLP)
│   └── Resources/      (Assets, Localizable.xcstrings, PrivacyInfo.xcprivacy)
├── BHWidgets/                              # 1.1
├── boletas de honorarios clTests/
└── boletas de honorarios clUITests/
```

---

## 11. Testing

| Nivel | Herramienta | Qué cubre |
|---|---|---|
| Unit (dominio) | Swift Testing (`@Test`, `#expect`) | RUT mod-11 (casos con K y 0), formato, `safeInt`, cálculo de retención |
| Unit (parser) | Swift Testing + fixtures | **Paridad con `test_parsing_service.py`**: nombre, año, `issuedCount == 8`, `months[0].issuedCount == 1`; mensual: N° 3, `EMPRESA SPA`, `totalFee == 123244`, barcode |
| Unit (servicio) | `MockHTTPClient` | Query params exactos por endpoint, decodificación Latin-1, PDF no-PDF → `unexpectedResponse`, retry 5xx, re-login en sesión expirada, paginación |
| Unit (auth) | `MockHTTPClient` | Payload del POST, seguimiento de `location.replace`, cookie `locexp`, detección de home y de error |
| Integración (opt-in) | Env vars `SII_RUT`, `SII_CLAVE` en scheme local | Login real, anual y mensual reales. **Nunca en CI** |
| UI | XCUITest + modo `-UITestMockData` | Flujo login → resumen → mes → detalle → PDF; accesibilidad (`performAccessibilityAudit`) |
| Previews | `#Preview` con datos de muestra | Todos los estados de cada pantalla |

Los fixtures de BH-LIB se copian a `Packages/BHKit/Tests/Fixtures` y se cargan con `Bundle.module`.

---

## 12. Plataforma y configuración

| Ítem | Valor |
|---|---|
| Plataformas | iPhone + iPad (Mac “Designed for iPad” gratis) |
| Deployment target | Hoy `27.2` en el proyecto → **ver P6** |
| Lenguaje | Swift 6, strict concurrency `complete` |
| UI | SwiftUI 100 % (UIKit solo vía representables si hace falta) |
| Dependencias externas | Ninguna en MVP |
| Bundle ID | `cl.<tu-dominio>.boletas` (por definir) |
| Capabilities | Keychain Sharing, App Groups (1.1), Data Protection |

---

## 13. Roadmap de implementación

```mermaid
flowchart LR
    F0["F0 Setup: paquete BHKit, Swift 6, limpiar template"] --> F1["F1 Dominio: RUT, modelos, errores + tests"]
    F1 --> F2["F2 Parser JSC + fixtures (paridad tests Python)"]
    F2 --> F3["F3 HTTP + Auth + SIIService + BHClient"]
    F3 --> F4["F4 Login + Keychain + Face ID"]
    F4 --> F5["F5 Resumen + Boletas + Detalle + PDF"]
    F5 --> F6["F6 Caché SwiftData + Calculadora + Ajustes"]
    F6 --> F7["F7 Pulido HIG, a11y, localización → MVP 1.0"]
    F7 --> F8["1.1 Clientes, Export, Widgets, Intents"]
    F8 --> F9["2.0 Emisión / Anulación / Recibidas"]
```

**Criterio de "Done" del MVP**
- Todos los tests de paridad con la librería Python pasan.
- Login real verificado con una cuenta propia.
- Anual, mensual y PDF funcionan contra el SII.
- Todas las pantallas tienen estados loading, vacío, error y contenido.
- `performAccessibilityAudit` sin issues. Dynamic Type AX5 sin truncamientos críticos.
- La app funciona offline con datos cacheados.

---

## 14. Riesgos

| Riesgo | Impacto | Mitigación |
|---|---|---|
| El SII cambia el HTML, las claves JS o el flujo de login | Alto | Parser aislado y tolerante a claves faltantes; fixtures versionados; errores `parsing(stage:)` claros; "Abrir en SII" como fallback |
| Revisión de App Store: app no oficial que usa credenciales de un servicio de gobierno (guías 5.1.1 / 5.2) | Alto | Aviso claro de app no oficial, todo on-device, política de privacidad explícita y sin backend. Evaluar distribución TestFlight / ad hoc primero |
| CAPTCHA o anti-bot en el login del SII | Alto | No se evade: se detecta y se ofrece login en `ASWebAuthenticationSession` / `WKWebView`, capturando las cookies de la sesión que inicia el usuario (**P2**) |
| Bloqueo de la clave por intentos fallidos | Medio | Nunca reintentar el login automáticamente ante credenciales inválidas; solo ante red o sesión expirada |
| Paginación desconocida en el mensual | Medio | Investigar con una cuenta que tenga muchas boletas en un mes (**P3**) |
| Emisión: errores con consecuencias tributarias | Alto | Fase 2, doble confirmación, previsualización y tests exhaustivos con fixtures |

---

## 15. Preguntas abiertas

| # | Pregunta | Por qué importa |
|---|---|---|
| ~~P1~~ | ✅ **Resuelto:** "generar" = emitir en el SII. El flujo de emisión y anulación ya está documentado (§5.8) | — |
| ~~P10~~ | ✅ **Resuelto:** capturados los campos ocultos de E2 → E3 y A1 → A2, e implementados en `BH-LIB` | — |
| **P2** | ¿Aceptamos un fallback de login vía WebView si el SII cambia el login directo? | Afecta la UX y la robustez |
| **P3** | ¿Tienes algún mes con muchas boletas (>10–20) para capturar la paginación? | La librería solo lee la página 0 |
| **P4** | ¿Podemos capturar fixtures reales de login fallido, clave bloqueada y sesión expirada (anonimizados)? | Mensajes de error precisos |
| **P5** | ✅ `estado`: `N` = vigente, `S` = anulada (verificado en vivo). ❓ `porcentaje_retencion` / `PorcentajeRetencion = "54"` sigue sin explicación: la retención real fue 15,25 % (153 sobre 1.000) | Mapeo de la tasa |
| **P6** | ¿Deployment target iOS 27.2, o bajamos a iOS 26 / 18 para más alcance? | Disponibilidad de APIs (Liquid Glass es iOS 26+) |
| **P7** | ¿Distribución por App Store o uso personal/TestFlight? | Requisitos legales, de privacidad y de revisión |
| **P8** | ¿Multi-cuenta (varios RUT) en el MVP o en 2.0? | Modelo de datos y Keychain |
| **P9** | ¿Nombre final de la app e ícono? | Branding y Bundle ID |
