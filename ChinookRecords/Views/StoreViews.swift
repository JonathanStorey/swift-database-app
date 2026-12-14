import SwiftDatabase
import SwiftUI

struct StoreView: View {
    enum Section: String, CaseIterable { case customers = "Customers", employees = "Employees" }
    @State private var section: Section = .customers

    var body: some View {
        Group {
            switch section {
            case .customers: CustomerList()
            case .employees: OrgChart()
            }
        }
        .navigationTitle(section.rawValue)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $section) { ForEach(Section.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
            }
        }
    }
}

// MARK: Customers

private struct CustomerList: View {
    @Environment(AppDatabase.Context.self) private var context
    @Records(sortBy: [SortDescriptor(\.lastName), SortDescriptor(\.firstName)], batchSize: 30) private var customers: [Customer]

    var body: some View {
        List {
            ForEach(customers) { customer in
                NavigationLink(value: Route.customer(customer.id)) {
                    VStack(alignment: .leading) {
                        Text(customer.name)
                        Text(customer.address.country).font(.caption).foregroundStyle(.secondary)
                    }
                    .badge((try? context.fetch(customer.$invoices).count) ?? 0)
                }
                .onAppear { if customer.id == customers.last?.id { $customers.loadMore() } }
            }
            // Cascades: each customer's invoices, their lines, and the loyalty card go too.
            .onDelete { try? $customers.delete(atOffsets: $0) }
        }
    }
}

struct CustomerDetail: View {
    @Environment(AppDatabase.Context.self) private var context
    @Binding var customer: Customer
    @Reference private var supportRep: Employee?
    @Reference private var card: LoyaltyCard?
    @References private var invoices: [Invoice]
    @Records private var employees: [Employee]

    init(customer: Binding<Customer>) {
        _customer = customer
        _supportRep = customer.wrappedValue.$supportRep
        _card = customer.wrappedValue.$card
        _invoices = customer.wrappedValue.$invoices
        _employees = Records(where: #Predicate { $0.title.localizedStandardContains("Sales") }, sortBy: [SortDescriptor(\.lastName)])
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("First", text: $customer.firstName)
                TextField("Last", text: $customer.lastName)
                TextField("Company", text: Binding($customer.company, replacingNilWith: ""))
                TextField("Email", text: $customer.email).textContentType(.emailAddress)
            }
            // A nested struct: edits to different keys of it from two devices merge key by key.
            Section("Address") {
                TextField("Street", text: $customer.address.street)
                TextField("City", text: $customer.address.city)
                TextField("State", text: Binding($customer.address.state, replacingNilWith: ""))
                TextField("Country", text: $customer.address.country)
            }
            Section("Support") {
                Picker("Representative", selection: $supportRep.binding) {
                    Text("None").tag(Employee?.none)
                    ForEach(employees) { Text($0.name).tag(Optional($0)) }
                }
                if let supportRep { NavigationLink("About \(supportRep.firstName)", value: Route.employee(supportRep.id)) }
            }
            Section("Loyalty Card") {
                // One-to-one with `.cascade`: setting a new card replaces the old reference, and deleting the
                // customer deletes the card.
                if let card {
                    LabeledContent("Number", value: card.number)
                    LabeledContent("Points", value: card.points.rawValue.formatted())
                    Button("Add 10 Points") {
                        var edited: LoyaltyCard = card
                        edited.points.rawValue += 10
                        $card.binding.wrappedValue = edited   // the same value edited: drafted through the reference's binding
                    }
                    Button("Remove Card", role: .destructive) { $card.remove() }   // the card itself stays
                } else {
                    Button("Issue Card") { $card.insert(LoyaltyCard(number: String(Int.random(in: 100_000...999_999)))) }
                }
            }
            Section("\(invoices.count) Invoices") {
                ForEach(invoices.sorted { $0.date > $1.date }) { invoice in
                    NavigationLink(value: Route.invoice(invoice.id)) {
                        LabeledContent(invoice.date.formatted(date: .abbreviated, time: .omitted), value: "\((try? context.fetch(invoice.$lines).count) ?? 0) lines")
                    }
                }
            }
            SyncStatus(value: customer)
        }
        .navigationTitle(customer.name)
    }
}

struct InvoiceDetail: View {
    @Binding var invoice: Invoice
    @Reference private var customer: Customer?
    @References private var lines: [InvoiceLine]

    init(invoice: Binding<Invoice>) {
        _invoice = invoice
        _customer = invoice.wrappedValue.$customer
        _lines = invoice.wrappedValue.$lines
    }

    var body: some View {
        Form {
            Section {
                DatePicker("Date", selection: $invoice.date, displayedComponents: .date)
                if let customer { NavigationLink(customer.name, value: Route.customer(customer.id)) }
                LabeledContent("Bill To", value: "\(invoice.billing.city), \(invoice.billing.country)")
            }
            Section("Lines") {
                // Each row reads its line's track alone.
                ForEach(lines) { InvoiceLineRow(line: $0) }
                LabeledContent("Total", value: lines.map(\.total).reduce(Decimal.zero, +), format: .currency(code: "USD"))
            }
        }
        .navigationTitle("Invoice \(invoice.id)")
    }
}

/// One line of an invoice, with the track it sold: one view for the one reference hop past the invoice's lines.
private struct InvoiceLineRow: View {
    let line: InvoiceLine
    @Reference private var track: Track?

    init(line: InvoiceLine) {
        self.line = line
        _track = line.$track
    }

    var body: some View {
        LabeledContent(track?.name ?? "Deleted Track", value: line.total, format: .currency(code: "USD"))
    }
}

// MARK: Employees

/// The org chart: a one-to-many relationship from `Employee` to itself.
private struct OrgChart: View {
    // A predicate on a reference: employees who report to nobody.
    @Records(where: #Predicate { $0.$manager.id == nil }, sortBy: [SortDescriptor(\.lastName)]) private var tops: [Employee]

    var body: some View {
        List(tops) { EmployeeNode(employee: $0) }
    }
}

private struct EmployeeNode: View {
    let employee: Employee
    @References private var reports: [Employee]

    init(employee: Employee) {
        self.employee = employee
        _reports = employee.$reports
    }

    var body: some View {
        if reports.isEmpty {
            NavigationLink(value: Route.employee(employee.id)) { label }
        } else {
            DisclosureGroup {
                ForEach(reports) { EmployeeNode(employee: $0) }
            } label: {
                NavigationLink(value: Route.employee(employee.id)) { label }
            }
        }
    }

    private var label: some View {
        VStack(alignment: .leading) {
            Text(employee.name)
            Text(employee.title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct EmployeeDetail: View {
    @Binding var employee: Employee
    @Reference private var manager: Employee?
    @References private var customers: [Customer]
    @Records private var everyone: [Employee]

    init(employee: Binding<Employee>) {
        _employee = employee
        _manager = employee.wrappedValue.$manager
        _customers = employee.wrappedValue.$customers
        _everyone = Records(sortBy: [SortDescriptor(\.lastName)])
    }

    var body: some View {
        Form {
            Section {
                TextField("First", text: $employee.firstName)
                TextField("Last", text: $employee.lastName)
                TextField("Title", text: $employee.title)
                Picker("Reports To", selection: $manager.binding) {
                    Text("Nobody").tag(Employee?.none)
                    ForEach(everyone.filter { $0.id != employee.id }) { Text($0.name).tag(Optional($0)) }
                }
            }
            Section("\(customers.count) Customers") {
                ForEach(customers) { NavigationLink($0.name, value: Route.customer($0.id)) }
                    .onDelete { $customers.remove(atOffsets: $0) }
            }
        }
        .navigationTitle(employee.name)
    }
}
