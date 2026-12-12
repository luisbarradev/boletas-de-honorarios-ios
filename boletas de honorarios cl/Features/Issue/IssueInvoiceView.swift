import SwiftData
import SwiftUI

struct IssueInvoiceView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var withholdingType: WithholdingType = .recipient
    @State private var recipientRUTInput = ""
    @State private var recipientName = ""
    @State private var recipientAddress = ""
    @State private var selectedRegionCode = "13"
    @State private var selectedCommuneCode = "13101"
    @State private var showActivityGloss = false
    @State private var services: [EditableServiceLine] = [EditableServiceLine()]

    @State private var preview: IssuancePreview?
    @State private var issuedInvoice: IssuedInvoice?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var confirmingFinalEmit = false

    private struct EditableServiceLine: Identifiable {
        let id = UUID()
        var description = ""
        var amountText = ""
        var amountInt: Int { Int(amountText.filter(\.isNumber)) ?? 0 }
    }

    private var selectedRegion: ChileRegion {
        ChileGeography.regions.first(where: { $0.code == selectedRegionCode }) ?? ChileGeography.regions[0]
    }

    private var selectedCommune: ChileCommune {
        selectedRegion.communes.first(where: { $0.code == selectedCommuneCode }) ?? selectedRegion.communes[0]
    }

    private var parsedRecipientRUT: RUT? {
        try? RUT(recipientRUTInput)
    }

    private var isLegalEntityIssuerRetentionWarning: Bool {
        guard withholdingType == .issuer, let rut = parsedRecipientRUT else { return false }
        return rut.number >= 50_000_000
    }

    private var totalDraftGross: Int {
        services.reduce(0) { $0 + $1.amountInt }
    }

    private var canPreview: Bool {
        parsedRecipientRUT != nil
            && !recipientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && services.contains(where: { !$0.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.amountInt > 0 })
            && !isLoading
    }

    var body: some View {
        NavigationStack {
            Form {
                if let issued = issuedInvoice {
                    issuedSuccessSection(issued)
                } else if let preview {
                    previewSection(preview)
                } else {
                    draftFormSections
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(issuedInvoice == nil ? "Cancelar" : "Cerrar") {
                        dismiss()
                    }
                }
                if preview != nil && issuedInvoice == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Editar") {
                            preview = nil
                            errorMessage = nil
                        }
                    }
                }
            }
            .confirmationDialog(
                "¿Emitir boleta definitivamente en el SII?",
                isPresented: $confirmingFinalEmit,
                titleVisibility: .visible
            ) {
                Button("Emitir boleta", role: .destructive) {
                    Task { await confirmEmit() }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                if let preview {
                    Text("Se emitirá una boleta por \(CLPFormatter.currency(preview.grossAmount)) a \(preview.recipientName). Esta acción es irreversible (solo se puede anular después).")
                }
            }
        }
    }

    private var navigationTitle: String {
        if issuedInvoice != nil { return "Boleta Emitida" }
        if preview != nil { return "Revisar Boleta" }
        return "Emitir Boleta"
    }

    @ViewBuilder
    private var draftFormSections: some View {
        Section {
            Picker("Tipo de retención", selection: $withholdingType) {
                ForEach(WithholdingType.allCases) { type in
                    Text(type.displayTitle).tag(type)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Retención de impuesto (PPM)")
        } footer: {
            Text(withholdingType.subtitle)
        }

        Section("Receptor") {
            HStack {
                TextField("RUT receptor (ej. 76.539.813-4)", text: $recipientRUTInput)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: recipientRUTInput) { _, newValue in
                        let formatted = RUT.formatInput(newValue)
                        if formatted != newValue { recipientRUTInput = formatted }
                    }
                if !recipientRUTInput.isEmpty {
                    Image(systemName: parsedRecipientRUT != nil ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(parsedRecipientRUT != nil ? .green : .orange)
                }
            }

            if isLegalEntityIssuerRetentionWarning {
                Label("El RUT ingresado parece persona jurídica (> 50 millones). Normalmente en estos casos retiene el receptor.", systemImage: "info.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            TextField("Nombre o razón social", text: $recipientName)
                .textInputAutocapitalization(.words)

            TextField("Domicilio", text: $recipientAddress)

            Picker("Región", selection: $selectedRegionCode) {
                ForEach(ChileGeography.regions) { region in
                    Text(region.name).tag(region.code)
                }
            }
            .onChange(of: selectedRegionCode) { _, _ in
                if let first = selectedRegion.communes.first {
                    selectedCommuneCode = first.code
                }
            }

            Picker("Comuna", selection: $selectedCommuneCode) {
                ForEach(selectedRegion.communes) { commune in
                    Text(commune.name.capitalized).tag(commune.code)
                }
            }
        }

        Section {
            ForEach($services) { $line in
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Descripción de la prestación", text: $line.description)
                    HStack {
                        Text("CLP $")
                            .foregroundStyle(.secondary)
                        TextField("Monto bruto", text: $line.amountText)
                            .keyboardType(.numberPad)
                    }
                }
                .padding(.vertical, 2)
            }
            .onDelete { offsets in
                if services.count > 1 {
                    services.remove(atOffsets: offsets)
                }
            }

            Button {
                services.append(EditableServiceLine())
            } label: {
                Label("Agregar otra prestación", systemImage: "plus.circle")
            }
        } header: {
            Text("Prestaciones")
        } footer: {
            if totalDraftGross > 0 {
                let est = RetentionCalculator.fromGross(totalDraftGross, year: reports.selectedYear)
                Text("Estimado: Bruto \(CLPFormatter.currency(est.gross)) · Retención (\(RetentionCalculator.ratePercentString(for: reports.selectedYear))) \(CLPFormatter.currency(est.withholding)) · Líquido \(CLPFormatter.currency(est.net))")
            }
        }

        Section {
            Toggle("Mostrar glosa de actividad económica", isOn: $showActivityGloss)
        }

        Section {
            Button {
                Task { await loadPreview() }
            } label: {
                HStack {
                    Spacer()
                    if isLoading {
                        ProgressView().padding(.trailing, 6)
                        Text("Consultando previsualización en SII…")
                    } else {
                        Text("Previsualizar en el SII")
                            .fontWeight(.semibold)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canPreview)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private func previewSection(_ preview: IssuancePreview) -> some View {
        Section("Datos verificados por el SII") {
            LabeledContent("Fecha", value: preview.issueDate)
            LabeledContent("Receptor", value: preview.recipientName)
            LabeledContent("RUT receptor", value: preview.recipientRUT)
            LabeledContent("Domicilio", value: "\(preview.recipientAddress), \(preview.recipientCommune)")
            LabeledContent("Retención", value: preview.withholdingType.displayTitle)
        }

        Section("Prestaciones") {
            ForEach(preview.services) { line in
                LabeledContent(line.description, value: CLPFormatter.currency(line.amount))
            }
        }

        Section("Totales calculados por el SII") {
            LabeledContent("Total honorarios bruto", value: CLPFormatter.currency(preview.grossAmount))
            LabeledContent("Retención (\(preview.withholdingRate)%)") {
                Text(CLPFormatter.currency(preview.withholdingAmount))
                    .foregroundStyle(.orange)
                    .monospacedDigit()
            }
            LabeledContent("Total líquido") {
                Text(CLPFormatter.currency(preview.netAmount))
                    .font(.headline)
                    .foregroundStyle(.green)
                    .monospacedDigit()
            }
        }

        Section {
            Button {
                confirmingFinalEmit = true
            } label: {
                HStack {
                    Spacer()
                    if isLoading {
                        ProgressView().padding(.trailing, 6)
                        Text("Emitiendo en el SII…")
                    } else {
                        Text("Emitir Boleta Electrónica")
                            .fontWeight(.semibold)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func issuedSuccessSection(_ issued: IssuedInvoice) -> some View {
        Section {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)
                Text("Boleta N° \(issued.number) emitida")
                    .font(.title3.bold())
                Text(issued.recipientName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 20) {
                    VStack {
                        Text("Bruto").font(.caption).foregroundStyle(.secondary)
                        Text(CLPFormatter.currency(issued.grossAmount)).font(.headline).monospacedDigit()
                    }
                    VStack {
                        Text("Líquido").font(.caption).foregroundStyle(.secondary)
                        Text(CLPFormatter.currency(issued.netAmount)).font(.headline).foregroundStyle(.green).monospacedDigit()
                    }
                }
                if !issued.barcode.isEmpty {
                    Text("Código: \(issued.barcode)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private func loadPreview() async {
        guard let client = session.client, let rut = parsedRecipientRUT else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let validLines = services.compactMap { line -> ServiceLine? in
            let desc = line.description.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !desc.isEmpty, line.amountInt > 0 else { return nil }
            return ServiceLine(description: desc, amount: line.amountInt)
        }

        let draft = InvoiceDraft(
            recipient: Recipient(
                rut: rut,
                name: recipientName.trimmingCharacters(in: .whitespacesAndNewlines),
                address: recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines),
                regionCode: selectedRegion.code,
                communeCode: selectedCommune.code,
                communeName: selectedCommune.name
            ),
            services: validLines,
            withholdingType: withholdingType,
            showActivityGloss: showActivityGloss
        )

        do {
            preview = try await client.previewInvoice(draft)
        } catch let error as BHError {
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmEmit() async {
        guard let client = session.client, let preview else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let issued = try await client.issueInvoice(preview)
            issuedInvoice = issued
            await reports.invalidateAndRefresh(
                year: reports.selectedYear,
                month: reports.selectedMonth,
                client: client,
                modelContext: modelContext
            )
        } catch let error as BHError {
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
