import SwiftUI

struct CalculatorView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private enum Mode: String, CaseIterable, Identifiable {
        case grossToNet = "Bruto → Líquido"
        case netToGross = "Líquido → Bruto"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .netToGross
    @State private var amountText = "100000"
    @State private var selectedYear: Int = {
        let year = Calendar.current.component(.year, from: Date())
        return RetentionCalculator.supportedYears.contains(year) ? year : 2026
    }()
    @State private var copiedTrigger = false

    private var inputAmount: Int {
        Int(amountText.filter(\.isNumber)) ?? 0
    }

    private var result: RetentionCalculator.Result {
        switch mode {
        case .grossToNet:
            return RetentionCalculator.fromGross(inputAmount, year: selectedYear)
        case .netToGross:
            return RetentionCalculator.fromNet(inputAmount, year: selectedYear)
        }
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                // iPhone Duo unfolded / tabletop / iPad: inputs on one side of the hinge, results on the other
                ArrangementView {
                    Form {
                        inputSection
                        legalSection
                    }
                } secondary: {
                    Form {
                        resultSection
                    }
                }
                .arrangementViewStyle(.split)
            } else {
                Form {
                    inputSection
                    resultSection
                    legalSection
                }
            }
        }
        .navigationTitle("Calculadora")
        .toolbarVerticalCompressionBehavior(.prefersTabBar)
        .sensoryFeedback(.success, trigger: copiedTrigger)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }

    private var inputSection: some View {
        Section("Datos") {
            Picker("Modo de cálculo", selection: $mode) {
                ForEach(Mode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)

            Picker("Año tributario", selection: $selectedYear) {
                ForEach(RetentionCalculator.supportedYears, id: \.self) { year in
                    Text("\(String(year)) (\(RetentionCalculator.ratePercentString(for: year)))").tag(year)
                }
            }

            HStack {
                Text("CLP $")
                    .foregroundStyle(.secondary)
                TextField(mode == .grossToNet ? "Monto bruto" : "Monto líquido deseado", text: $amountText)
                    .keyboardType(.numberPad)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
            }
        }
    }

    private var resultSection: some View {
        Section("Resultado") {
            resultRow(title: "Monto bruto (a ingresar en SII)", amount: result.gross, tint: .primary, bold: mode == .netToGross)
            resultRow(title: "Retención (\(RetentionCalculator.ratePercentString(for: selectedYear)))", amount: result.withholding, tint: .orange, bold: false)
            resultRow(title: "Monto líquido (a recibir)", amount: result.net, tint: .green, bold: mode == .grossToNet)
        }
    }

    private var legalSection: some View {
        Section("Referencia legal") {
            Text("Tasas según la escala progresiva de la Ley 21.133: 13,75% (2024), 14,5% (2025), 15,25% (2026), 16% (2027) y 17% (2028 en adelante).")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func resultRow(title: String, amount: Int, tint: Color, bold: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(CLPFormatter.currency(amount))
                    .font(bold ? .title3.bold() : .headline)
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = String(amount)
                copiedTrigger.toggle()
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Copiar \(title)")
        }
    }
}
