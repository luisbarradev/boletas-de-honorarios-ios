import QuickLook
import SwiftData
import SwiftUI

struct InvoiceDetailView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(PDFStore.self) private var pdfStore
    @Environment(\.modelContext) private var modelContext

    let invoice: Invoice
    let year: Int
    let month: Month

    @State private var pdfURL: URL?
    @State private var quickLookURL: URL?
    @State private var copiedFeedback = false

    // Void flow state (2-step: reason -> preview -> confirm)
    @State private var showingVoidSheet = false
    @State private var selectedVoidReason: VoidReason = .serviceNotProvided
    @State private var voidPreview: VoidPreview?
    @State private var voidReceipt: VoidReceipt?
    @State private var isLoadingVoid = false
    @State private var voidError: String?
    @State private var confirmingFinalVoid = false

    private var isDownloadingPDF: Bool {
        pdfStore.downloadingBarcodes.contains(invoice.barcode)
    }

    var body: some View {
        Form {
            Section("Boleta") {
                LabeledContent("Número", value: "N° \(invoice.number)")
                LabeledContent("Fecha de emisión", value: invoice.issueDateString)
                LabeledContent("Estado") {
                    StatusChip(status: invoice.status)
                }
                if let voidDate = invoice.voidDateString {
                    LabeledContent("Fecha de anulación", value: voidDate)
                }
            }

            Section("Receptor") {
                LabeledContent("Nombre", value: invoice.recipientName)
                LabeledContent("RUT", value: invoice.recipientRUT)
                if let email = invoice.deliveryEmail {
                    LabeledContent("Email de envío", value: email)
                }
            }

            Section("Montos") {
                LabeledContent("Honorario bruto") {
                    AmountText(amount: invoice.totalFee, hideAmounts: session.hideAmounts)
                }
                if invoice.issuerWithholding > 0 {
                    LabeledContent("Retención emisor") {
                        AmountText(amount: invoice.issuerWithholding, hideAmounts: session.hideAmounts, color: .orange)
                    }
                }
                if invoice.recipientWithholding > 0 {
                    LabeledContent("Retención receptor") {
                        AmountText(amount: invoice.recipientWithholding, hideAmounts: session.hideAmounts, color: .orange)
                    }
                }
                LabeledContent("Total líquido") {
                    AmountText(amount: invoice.netAmount, hideAmounts: session.hideAmounts, style: .headline, weight: .bold, color: .green)
                }
            }

            Section("Documento PDF") {
                Button {
                    Task { await openPDF() }
                } label: {
                    HStack {
                        Label("Ver PDF", systemImage: "doc.richtext")
                        Spacer()
                        if isDownloadingPDF {
                            ProgressView()
                        }
                    }
                }
                .disabled(isDownloadingPDF || invoice.barcode.isEmpty)

                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("Compartir o guardar PDF", systemImage: "square.and.arrow.up")
                    }
                }

                if let error = pdfStore.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Código de barras") {
                HStack {
                    Text(invoice.barcode)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = invoice.barcode
                        copiedFeedback.toggle()
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .accessibilityLabel("Copiar código de barras")
                }
            }

            if invoice.status == .valid {
                Section {
                    Button(role: .destructive) {
                        voidPreview = nil
                        voidReceipt = nil
                        voidError = nil
                        showingVoidSheet = true
                    } label: {
                        Label("Anular boleta en el SII", systemImage: "xmark.circle")
                    }
                } footer: {
                    Text("La anulación requiere vista previa y confirmación final, y es irreversible en el SII.")
                }
            }
        }
        .navigationTitle("Boleta N° \(invoice.number)")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: copiedFeedback)
        .quickLookPreview($quickLookURL)
        .task {
            pdfURL = pdfStore.cachedURL(for: invoice)
        }
        .sheet(isPresented: $showingVoidSheet) {
            voidSheetView
        }
    }

    private var voidSheetView: some View {
        NavigationStack {
            Form {
                if let receipt = voidReceipt {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(.green)
                            Text("Boleta N° \(receipt.number) anulada")
                                .font(.headline)
                            if !receipt.transactionNumber.isEmpty {
                                Text("Transacción N° \(receipt.transactionNumber)")
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Text(receipt.message)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                } else if let preview = voidPreview {
                    Section("Previsualización SII") {
                        LabeledContent("Boleta", value: "N° \(preview.number)")
                        LabeledContent("Receptor", value: preview.recipientName)
                        LabeledContent("RUT", value: preview.recipientRUT)
                        LabeledContent("Monto bruto", value: CLPFormatter.currency(preview.grossAmount))
                        LabeledContent("Motivo", value: preview.reason.displayTitle)
                    }

                    Section {
                        Button(role: .destructive) {
                            confirmingFinalVoid = true
                        } label: {
                            HStack {
                                Spacer()
                                if isLoadingVoid {
                                    ProgressView().padding(.trailing, 6)
                                }
                                Text("Confirmar anulación definitiva")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .disabled(isLoadingVoid)
                    } footer: {
                        Text("Esta acción anulará la boleta de forma definitiva en el SII.")
                    }
                } else {
                    Section("Motivo de anulación") {
                        Picker("Motivo", selection: $selectedVoidReason) {
                            ForEach(VoidReason.allCases) { reason in
                                Text(reason.displayTitle).tag(reason)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }

                    Section {
                        Button {
                            Task { await loadVoidPreview() }
                        } label: {
                            HStack {
                                Spacer()
                                if isLoadingVoid {
                                    ProgressView().padding(.trailing, 6)
                                }
                                Text("Previsualizar anulación")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoadingVoid)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                if let voidError {
                    Section {
                        Label(voidError, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Anular boleta N° \(invoice.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(voidReceipt == nil ? "Cancelar" : "Cerrar") {
                        showingVoidSheet = false
                    }
                }
            }
            .confirmationDialog(
                "¿Confirmar anulación de la boleta N° \(invoice.number)?",
                isPresented: $confirmingFinalVoid,
                titleVisibility: .visible
            ) {
                Button("Sí, anular en el SII", role: .destructive) {
                    Task { await executeVoid() }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Esta acción es irreversible y quedará registrada en el SII.")
            }
        }
    }

    private func openPDF() async {
        guard let client = session.client else { return }
        if let url = await pdfStore.fetchPDFURL(for: invoice, client: client) {
            pdfURL = url
            quickLookURL = url
        }
    }

    private func loadVoidPreview() async {
        guard let client = session.client else { return }
        isLoadingVoid = true
        voidError = nil
        defer { isLoadingVoid = false }

        do {
            voidPreview = try await client.previewVoidInvoice(number: invoice.number, reason: selectedVoidReason)
        } catch let error as BHError {
            voidError = error.localizedDescription
        } catch {
            voidError = error.localizedDescription
        }
    }

    private func executeVoid() async {
        guard let client = session.client, let preview = voidPreview else { return }
        isLoadingVoid = true
        voidError = nil
        defer { isLoadingVoid = false }

        do {
            let receipt = try await client.voidInvoice(preview)
            voidReceipt = receipt
            await reports.invalidateAndRefresh(year: year, month: month, client: client, modelContext: modelContext)
        } catch let error as BHError {
            voidError = error.localizedDescription
        } catch {
            voidError = error.localizedDescription
        }
    }
}
