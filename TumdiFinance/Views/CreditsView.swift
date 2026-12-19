import SwiftUI
import SwiftData
import Charts

struct CreditsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var loans: [LoanItem]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @State private var showAddLoan = false
    @State private var loanName = ""
    @State private var principalStr = ""
    @State private var ratePctStr = ""
    @State private var emiStr = ""
    @State private var durationStr = "96"

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }

    var body: some View {
        NavigationStack {
            List {
                ForEach(loans) { loan in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(loan.name).font(.headline)
                                Spacer()
                                Text(String(format: "%.3f%% p.a.", loan.annualInterestRate * 100))
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(.blue.opacity(0.15), in: Capsule())
                            }
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("Remaining").font(.caption).foregroundStyle(.secondary)
                                    Text(MoneyFormatter.format(loan.currentRemainingBalanceEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                        .font(.subheadline.bold()).monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .center) {
                                    Text("EMI / mo").font(.caption).foregroundStyle(.secondary)
                                    Text(MoneyFormatter.format(loan.monthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 2))
                                        .font(.subheadline.bold()).monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text("Payoff Date").font(.caption).foregroundStyle(.secondary)
                                    Text(loan.endDate.formatted(.dateTime.month(.abbreviated).year()))
                                        .font(.subheadline.bold())
                                }
                            }

                            Chart(loan.amortizationSchedule) { row in
                                LineMark(
                                    x: .value("Date", row.date),
                                    y: .value("Balance", row.remainingBalance)
                                )
                                .foregroundStyle(.purple)
                                .interpolationMethod(.catmullRom)
                            }
                            .frame(height: 110)
                            .padding(.top, 4)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete { idx in
                    for i in idx { context.delete(loans[i]) }
                    try? context.save()
                }
            }
            .navigationTitle("Credits (\(loans.count))")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { CurrencyToggleButton(currencyRaw: $currencyRaw) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddLoan = true } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $showAddLoan) {
                NavigationStack {
                    Form {
                        TextField("Loan Name (e.g. Car Loan)", text: $loanName)
                        TextField("Principal Amount (EUR)", text: $principalStr).keyboardType(.decimalPad)
                        TextField("Annual Interest Rate % (e.g. 4.89)", text: $ratePctStr).keyboardType(.decimalPad)
                        TextField("Monthly EMI (EUR)", text: $emiStr).keyboardType(.decimalPad)
                        TextField("Duration (Months)", text: $durationStr).keyboardType(.numberPad)
                    }
                    .navigationTitle("Add Loan")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAddLoan = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                if let p = Double(principalStr.replacingOccurrences(of: ",", with: ".")),
                                   let r = Double(ratePctStr.replacingOccurrences(of: ",", with: ".")),
                                   let emi = Double(emiStr.replacingOccurrences(of: ",", with: ".")),
                                   let d = Int(durationStr), !loanName.isEmpty {
                                    context.insert(LoanItem(name: loanName, principalEUR: p, annualInterestRate: r / 100.0, monthlyEMI_EUR: emi, startDate: .now, durationMonths: d))
                                    try? context.save()
                                    loanName = ""; principalStr = ""; ratePctStr = ""; emiStr = ""; durationStr = "96"
                                    showAddLoan = false
                                }
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }
}
