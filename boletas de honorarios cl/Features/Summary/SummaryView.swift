import Charts
import SwiftData
import SwiftUI

struct SummaryView: View {
    @Environment(SessionStore.self) private var session
    @Environment(ReportsStore.self) private var reports
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var onSelectMonth: (Month) -> Void

    @State private var selectedChartMonth: String?
    @State private var showingIssueSheet = false

    private var annual: AnnualReport? { reports.currentAnnualReport }

    var body: some View {
        @Bindable var reports = reports

        Group {
            if let annual {
                if horizontalSizeClass == .regular {
                    // iPhone Duo unfolded / iPad: split cleanly across panes using ArrangementView
                    ArrangementView {
                        ScrollView {
                            VStack(spacing: 16) {
                                errorBannerIfNeeded
                                headerCard(annual)
                                kpiGrid(annual)
                                monthlyChart(annual)
                                updatedFooter
                            }
                            .padding()
                        }
                        .refreshable { await refresh(force: true) }
                    } secondary: {
                        ScrollView {
                            monthsList(annual)
                                .padding()
                        }
                        .refreshable { await refresh(force: true) }
                    }
                    .arrangementViewStyle(.split)
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            errorBannerIfNeeded
                            headerCard(annual)
                            kpiGrid(annual)
                            monthlyChart(annual)
                            monthsList(annual)
                            updatedFooter
                        }
                        .padding()
                    }
                    .refreshable { await refresh(force: true) }
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        errorBannerIfNeeded
                        if reports.isLoadingAnnual {
                            loadingPlaceholder
                        } else {
                            ContentUnavailableView {
                                Label("Sin datos para \(String(reports.selectedYear))", systemImage: "chart.bar.xaxis")
                            } description: {
                                Text("Desliza hacia abajo para consultar tu resumen anual en el SII.")
                            } actions: {
                                Button("Consultar SII") {
                                    Task { await refresh(force: true) }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(.top, 40)
                        }
                    }
                    .padding()
                }
                .refreshable { await refresh(force: true) }
            }
        }
        .navigationTitle("Resumen")
        .toolbarVerticalCompressionBehavior(.prefersTabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Picker("Año", selection: $reports.selectedYear) {
                        ForEach(reports.availableYears, id: \.self) { year in
                            Text(String(year)).tag(year)
                        }
                    }
                } label: {
                    Label(String(reports.selectedYear), systemImage: "calendar")
                        .fontWeight(.semibold)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingIssueSheet = true
                } label: {
                    Label("Emitir boleta", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingIssueSheet) {
            IssueInvoiceView()
        }
        .task(id: reports.selectedYear) {
            await refresh(force: false)
        }
    }

    @ViewBuilder
    private var errorBannerIfNeeded: some View {
        if let error = reports.annualError {
            ErrorBanner(message: error) {
                Task { await refresh(force: true) }
            }
        }
    }

    @ViewBuilder
    private var updatedFooter: some View {
        if let updated = reports.annualUpdatedAt[reports.selectedYear] {
            Text("Actualizado \(CLPFormatter.relativeDate(updated))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private func headerCard(_ annual: AnnualReport) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(annual.taxpayerName.isEmpty ? annual.rut : annual.taxpayerName)
                    .font(.headline)
                    .lineLimit(1)
                Text("RUT \(annual.rut)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if annual.isProfessionalPartnership {
                Text("Soc. Profesionales")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.blue.opacity(0.14), in: Capsule())
                    .foregroundStyle(.blue)
            }
        }
        .padding(14)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func kpiGrid(_ annual: AnnualReport) -> some View {
        let hide = session.hideAmounts
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            KPICard(
                title: "Honorario Bruto",
                value: hide ? "••••••" : CLPFormatter.currency(annual.totals.grossFee),
                systemImage: "banknote",
                tint: .blue
            )
            KPICard(
                title: "Total Líquido",
                value: hide ? "••••••" : CLPFormatter.currency(annual.totals.netAmount),
                systemImage: "dollarsign.circle.fill",
                tint: .green
            )
            KPICard(
                title: "Retenciones",
                value: hide ? "••••••" : CLPFormatter.currency(annual.totals.totalWithholding),
                subtitle: "Terceros: \(hide ? "•••" : CLPFormatter.compactCurrency(annual.totals.thirdPartyWithholding))",
                systemImage: "percent",
                tint: .orange
            )
            KPICard(
                title: "Boletas Emitidas",
                value: "\(annual.totals.issuedCount)",
                subtitle: annual.totals.voidedCount > 0 ? "\(annual.totals.voidedCount) anuladas" : "Sin anuladas",
                systemImage: "doc.text.fill",
                tint: .purple
            )
        }
    }

    private func monthlyChart(_ annual: AnnualReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Ingresos mensuales \(String(annual.year))")
                    .font(.headline)
                Spacer()
                if let abbr = selectedChartMonth,
                   let summary = annual.months.first(where: { $0.month.shortName == abbr }) {
                    Text("\(summary.month.fullName): \(session.hideAmounts ? "•••" : CLPFormatter.currency(summary.totals.grossFee))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Chart(annual.months) { item in
                BarMark(
                    x: .value("Mes", item.month.shortName),
                    y: .value("Bruto", session.hideAmounts ? 0 : item.totals.grossFee)
                )
                .foregroundStyle(selectedChartMonth == item.month.shortName ? Color.accentColor : Color.accentColor.opacity(0.75))
                .cornerRadius(4)
            }
            .chartXSelection(value: $selectedChartMonth)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let intVal = value.as(Int.self) {
                            Text(session.hideAmounts ? "•••" : CLPFormatter.compactCurrency(intVal))
                                .font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 200)
        }
        .padding(14)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func monthsList(_ annual: AnnualReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Detalle por mes")
                .font(.headline)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(annual.months) { item in
                    let hasActivity = item.totals.issuedCount > 0 || item.totals.voidedCount > 0
                    Button {
                        onSelectMonth(item.month)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.month.fullName)
                                    .font(.body.weight(hasActivity ? .medium : .regular))
                                    .foregroundStyle(hasActivity ? .primary : .secondary)
                                if hasActivity {
                                    Text("\(item.totals.issuedCount) vigentes" + (item.totals.voidedCount > 0 ? " · \(item.totals.voidedCount) anuladas" : ""))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Sin boletas")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                AmountText(
                                    amount: item.totals.grossFee,
                                    hideAmounts: session.hideAmounts,
                                    style: .subheadline,
                                    weight: hasActivity ? .semibold : .regular,
                                    color: hasActivity ? .primary : .secondary
                                )
                                if hasActivity {
                                    Text("Líq. \(session.hideAmounts ? "•••" : CLPFormatter.currency(item.totals.netAmount))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 4)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if item.month != .december {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 12) {
            ProgressView("Consultando informe anual en el SII…")
                .padding(.vertical, 48)
        }
        .frame(maxWidth: .infinity)
    }

    private func refresh(force: Bool) async {
        guard let client = session.client else { return }
        await reports.loadAnnual(year: reports.selectedYear, forceRefresh: force, client: client, modelContext: modelContext)
        if let name = reports.currentAnnualReport?.taxpayerName, !name.isEmpty {
            session.taxpayerName = name
        }
    }
}
