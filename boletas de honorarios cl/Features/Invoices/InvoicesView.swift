import SwiftData
import SwiftUI

struct InvoicesView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(PDFStore.self) private var pdfStore
    @Environment(\.modelContext) private var modelContext

    @State private var searchText = ""
    @State private var statusFilter: StatusFilter = .all
    @State private var sortOrder: SortOrder = .numberDesc
    @State private var showingIssueSheet = false
    @State private var selectedInvoice: Invoice?

    private enum StatusFilter: String, CaseIterable, Identifiable {
        case all = "Todas"
        case valid = "Vigentes"
        case voided = "Anuladas"
        var id: String { rawValue }
    }

    private enum SortOrder: String, CaseIterable, Identifiable {
        case numberDesc = "N° (mayor a menor)"
        case numberAsc = "N° (menor a mayor)"
        case amountDesc = "Monto (mayor a menor)"
        var id: String { rawValue }
    }

    private var monthly: MonthlyReport? { reports.currentMonthlyReport }

    private var filteredInvoices: [Invoice] {
        guard let invoices = monthly?.invoices else { return [] }
        let byStatus = invoices.filter { inv in
            switch statusFilter {
            case .all: return true
            case .valid: return inv.status == .valid
            case .voided: return inv.status == .voided
            }
        }
        let bySearch: [Invoice]
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            bySearch = byStatus
        } else {
            let q = searchText.lowercased()
            bySearch = byStatus.filter {
                $0.recipientName.lowercased().contains(q)
                    || $0.recipientRUT.lowercased().contains(q)
                    || String($0.number).contains(q)
            }
        }

        switch sortOrder {
        case .numberDesc: return bySearch.sorted { $0.number > $1.number }
        case .numberAsc: return bySearch.sorted { $0.number < $1.number }
        case .amountDesc: return bySearch.sorted { $0.totalFee > $1.totalFee }
        }
    }

    var body: some View {
        @Bindable var reports = reports

        NavigationSplitView {
            List(selection: $selectedInvoice) {
                if let error = reports.monthlyError {
                    Section {
                        ErrorBanner(message: error) {
                            Task { await refresh(force: true) }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                if let monthly {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bruto del mes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                AmountText(amount: monthly.totalFees, hideAmounts: session.hideAmounts, style: .headline, weight: .bold)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Líquido")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                AmountText(amount: monthly.totalNetAmount, hideAmounts: session.hideAmounts, style: .headline, weight: .bold, color: .green)
                            }
                        }
                    } header: {
                        Text("\(reports.selectedMonth.fullName) \(String(reports.selectedYear))")
                    }

                    if filteredInvoices.isEmpty {
                        Section {
                            ContentUnavailableView(
                                searchText.isEmpty ? "Sin boletas este mes" : "Sin resultados",
                                systemImage: "doc.text",
                                description: Text(searchText.isEmpty ? "No hay boletas registradas en \(reports.selectedMonth.fullName) \(String(reports.selectedYear))." : "Prueba con otro nombre, RUT o número de boleta.")
                            )
                        }
                    } else {
                        Section("\(filteredInvoices.count) boleta\(filteredInvoices.count == 1 ? "" : "s")") {
                            ForEach(filteredInvoices) { invoice in
                                NavigationLink(value: invoice) {
                                    invoiceRow(invoice)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button {
                                        UIPasteboard.general.string = String(invoice.number)
                                    } label: {
                                        Label("Copiar N°", systemImage: "doc.on.doc")
                                    }
                                    .tint(.blue)
                                }
                            }
                        }
                    }
                } else if reports.isLoadingMonthly {
                    Section {
                        HStack {
                            Spacer()
                            ProgressView("Consultando boletas del mes…")
                                .padding(.vertical, 28)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Boletas")
            .searchable(text: $searchText, prompt: "Buscar receptor, RUT o N°")
            .refreshable {
                await refresh(force: true)
            }
            .toolbarVerticalCompressionBehavior(.prefersTabBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 4) {
                        Button { stepMonth(by: -1) } label: {
                            Image(systemName: "chevron.left")
                        }
                        .accessibilityLabel("Mes anterior")

                        Menu {
                            Picker("Mes", selection: $reports.selectedMonth) {
                                ForEach(Month.allCases) { month in
                                    Text(month.fullName).tag(month)
                                }
                            }
                            Picker("Año", selection: $reports.selectedYear) {
                                ForEach(reports.availableYears, id: \.self) { year in
                                    Text(String(year)).tag(year)
                                }
                            }
                        } label: {
                            Text("\(reports.selectedMonth.shortName) \(String(reports.selectedYear))")
                                .fontWeight(.semibold)
                        }

                        Button { stepMonth(by: 1) } label: {
                            Image(systemName: "chevron.right")
                        }
                        .accessibilityLabel("Mes siguiente")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Estado", selection: $statusFilter) {
                            ForEach(StatusFilter.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        Picker("Ordenar", selection: $sortOrder) {
                            ForEach(SortOrder.allCases) { o in
                                Text(o.rawValue).tag(o)
                            }
                        }
                    } label: {
                        Label("Filtrar", systemImage: "line.3.horizontal.decrease.circle")
                    }

                    Button {
                        showingIssueSheet = true
                    } label: {
                        Label("Emitir", systemImage: "plus")
                    }
                }
            }
        } detail: {
            if let invoice = selectedInvoice {
                InvoiceDetailView(
                    invoice: invoice,
                    year: reports.selectedYear,
                    month: reports.selectedMonth
                )
            } else {
                ContentUnavailableView(
                    "Selecciona una boleta",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Elige una boleta de la lista para ver su detalle, descargar el PDF o anularla.")
                )
            }
        }
        .sheet(isPresented: $showingIssueSheet) {
            IssueInvoiceView()
        }
        .task(id: "\(reports.selectedYear)-\(reports.selectedMonth.rawValue)") {
            selectedInvoice = nil
            await refresh(force: false)
        }
    }

    private func invoiceRow(_ invoice: Invoice) -> some View {
        let isVoided = invoice.status == .voided
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("N° \(invoice.number)")
                        .font(.headline)
                        .strikethrough(isVoided)
                    StatusChip(status: invoice.status)
                }
                Text(invoice.recipientName)
                    .font(.subheadline)
                    .foregroundStyle(isVoided ? .secondary : .primary)
                    .lineLimit(2)
                Text("\(invoice.recipientRUT) · \(invoice.issueDateString)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                AmountText(
                    amount: invoice.totalFee,
                    hideAmounts: session.hideAmounts,
                    style: .subheadline,
                    weight: .semibold,
                    color: isVoided ? .secondary : .primary
                )
                .strikethrough(isVoided)

                Text("Líq. \(session.hideAmounts ? "•••" : CLPFormatter.currency(invoice.netAmount))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func stepMonth(by delta: Int) {
        let newRaw = reports.selectedMonth.rawValue + delta
        if newRaw < 1 {
            reports.selectedYear -= 1
            reports.selectedMonth = .december
        } else if newRaw > 12 {
            reports.selectedYear += 1
            reports.selectedMonth = .january
        } else if let m = Month(rawValue: newRaw) {
            reports.selectedMonth = m
        }
    }

    private func refresh(force: Bool) async {
        guard let client = session.client else { return }
        await reports.loadMonthly(
            year: reports.selectedYear,
            month: reports.selectedMonth,
            forceRefresh: force,
            client: client,
            modelContext: modelContext
        )
    }
}
