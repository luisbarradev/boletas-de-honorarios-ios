# Boletas de Honorarios CL (iOS)

Aplicación nativa en **SwiftUI** para iPhone, **iPhone Duo** e iPad que permite consultar, resumir, descargar PDF, emitir y anular **Boletas de Honorarios Electrónicas (BHE)** directamente contra el Servicio de Impuestos Internos (SII) de Chile — **sin servidores intermedios ni dependencias de terceros**.

> **Aviso importante:** Esta es una aplicación **no oficial** y **no está afiliada ni respaldada por el Servicio de Impuestos Internos (SII)**. Todas las comunicaciones se realizan directamente entre tu dispositivo y `*.sii.cl`.

---

## Características

- **Resumen anual interactivo:** KPIs (honorario bruto, líquido, retenciones y conteo de boletas), gráfico mensual con **Swift Charts** y desglose mes a mes.
- **Listado y detalle mensual:** búsqueda por receptor/RUT/folio, filtros por estado (vigentes/anuladas), ordenamiento y vista de detalle completa.
- **Visor y descarga de PDF:** vista previa nativa con **QuickLook**, compartir/guardar en Archivos (`ShareLink`) y caché local cifrada con `FileProtectionType.complete`.
- **Emisión en 2 pasos:** borrador con validación de RUT módulo 11, regiones/comunas de Chile, múltiples prestaciones y alerta para personas jurídicas → previsualización oficial del SII → confirmación final.
- **Anulación en 2 pasos:** selección de motivo oficial → previsualización del SII → confirmación destructiva con número de transacción.
- **Calculadora Bruto ↔ Líquido:** escala progresiva de la **Ley 21.133** (2024: 13,75%, 2025: 14,5%, 2026: 15,25%, 2027: 16%, 2028+: 17%).
- **Soporte nativo para iPhone Duo (iOS 27.1+):**
  - `ArrangementView(.split)` en Login, Resumen y Calculadora para respetar la bisagra en modo libro, mesa y desplegado.
  - `NavigationSplitView` maestro-detalle en Boletas y `TabView` con `.sidebarAdaptable`.
  - `.toolbarVerticalCompressionBehavior(.prefersTabBar)` para barras verticales adaptativas.
- **Privacidad y seguridad:**
  - Credenciales guardadas únicamente en el **Keychain** (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
  - Bloqueo con **Face ID / Touch ID / Código**, modo **Ocultar montos** y pantalla de privacidad en el app switcher.
  - Cierre de sesión real contra `autTermino.cgi` del SII + limpieza total de cookies, caché SwiftData y PDFs.
  - Cero analítica, cero tracking (`PrivacyInfo.xcprivacy` incluido).

---

## Arquitectura

La lógica de comunicación y parsing del SII vive en **`BHKit`**, una réplica nativa en Swift (con arquitectura hexagonal) de la librería Python [BH-LIB](https://github.com/luisbarradev/BH-LIB), usando **`JavaScriptCore`** en lugar de QuickJS para evaluar los scripts de datos que devuelve el SII.

```
boletas de honorarios cl/
├── BHKit/
│   ├── Domain/         # RUT (mod-11), modelos Sendable/Codable, BHError, protocolos
│   ├── Application/    # BHClient (actor), SIIService, ReportParser, JSValuesExtractor
│   └── Adapters/       # URLSessionHTTPClient, SIIPasswordAuthenticator, JavaScriptCoreEvaluator
├── Features/           # Login, Summary, Invoices, Issue, Calculator, Settings
├── Stores/             # SessionStore, ReportsStore, PDFStore (@Observable)
├── Persistence/        # SwiftData (CachedAnnualReport, CachedMonthlyReport)
├── Security/           # KeychainStore, BiometricGate
├── DesignSystem/       # Formatters CLP, Ley 21.133, Regiones/Comunas, componentes HIG
└── PrivacyInfo.xcprivacy
```

Consulta la especificación técnica completa en [docs/SPEC.md](docs/SPEC.md).

---

## Requisitos

- **Xcode 27.1+** (probado en Xcode 27.2 / Swift 6.4)
- **iOS 27.1+** (iPhone, iPhone Duo, iPad)
- **Cero dependencias externas** (solo frameworks nativos de Apple: `SwiftUI`, `SwiftData`, `Charts`, `JavaScriptCore`, `QuickLook`, `LocalAuthentication`, `Security`, `OSLog`).

---

## Cómo ejecutar y probar

1. Clona el repositorio y abre `boletas de honorarios cl.xcodeproj` en Xcode.
2. Selecciona un simulador (**iPhone 18 Pro** o **iPhone Duo**) o tu dispositivo físico y presiona **Run (`⌘R`)**.
3. Para ejecutar los tests unitarios (offline, con fixtures HTML anonimizados):

```bash
xcodebuild test \
  -project "boletas de honorarios cl.xcodeproj" \
  -scheme "boletas de honorarios cl" \
  -destination "platform=iOS Simulator,name=iPhone Duo" \
  -only-testing:"boletas de honorarios clTests"
```

---

## Licencia

Distribuido bajo la licencia **MIT**. Consulta [LICENSE](LICENSE) para más detalles.
