import Foundation
import SwiftDatabase

// The store: employees, customers, invoices.
// - one-to-many on one type: Employee.reports / Employee.manager (an org chart)
// - one-to-many across types: Employee.customers / Customer.supportRep
// - one-to-one with `.cascade`: Customer.card / LoyaltyCard.holder
// - one-to-many `.cascade` twice deep: Customer.invoices -> Invoice.lines
// - one-sided to-one from a line to the track it sold: InvoiceLine.track

struct Address: Codable, Hashable, Sendable {
    var street: String = ""
    var city: String = ""
    var state: String? = nil
    var country: String = ""
    var postalCode: String? = nil
}

struct Employee: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var firstName: String = ""
    var lastName: String = ""
    var title: String = ""
    var birthDate: Date? = nil
    var hireDate: Date? = nil
    var address: Address = Address()
    var phone: String? = nil
    var email: String = ""
    @References(to: Employee.self) var reports: References<Employee>
    @Reference(from: \Employee.reports) var manager: Reference<Employee>
    @References var customers: References<Customer>

    var name: String { "\(firstName) \(lastName)" }

    init(id: Int, firstName: String, lastName: String, title: String, birthDate: Date?, hireDate: Date?, address: Address, phone: String?, email: String) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.title = title
        self.birthDate = birthDate
        self.hireDate = hireDate
        self.address = address
        self.phone = phone
        self.email = email
    }
}

struct Customer: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var lastName: String = ""
    var firstName: String = ""
    var company: String? = nil
    var address: Address = Address()
    var phone: String? = nil
    @Indexed var email: String = ""
    @Reference(from: \Employee.customers) var supportRep: Reference<Employee>
    @References(deleteRule: .cascade) var invoices: References<Invoice>
    @Reference(deleteRule: .cascade) var card: Reference<LoyaltyCard>

    var name: String { "\(firstName) \(lastName)" }

    init(id: Int, lastName: String, firstName: String, company: String?, address: Address, phone: String?, email: String) {
        self.id = id
        self.lastName = lastName
        self.firstName = firstName
        self.company = company
        self.address = address
        self.phone = phone
        self.email = email
    }
}

struct LoyaltyCard: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var number: String
    var points: PlayCount = PlayCount(rawValue: 0)
    @Reference(from: \Customer.card) var holder: Reference<Customer>

    init(number: String) {
        self.number = number
    }
}

struct Invoice: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    @Indexed var date: Date = .distantPast
    var billing: Address = Address()
    @Reference(from: \Customer.invoices) var customer: Reference<Customer>
    @References(deleteRule: .cascade) var lines: References<InvoiceLine>

    init(id: Int, date: Date, billing: Address) {
        self.id = id
        self.date = date
        self.billing = billing
    }
}

struct InvoiceLine: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var unitPrice: Decimal = 0
    var quantity: Int = 1
    @Reference(from: \Invoice.lines) var invoice: Reference<Invoice>
    @Reference var track: Reference<Track>

    var total: Decimal { unitPrice * Decimal(quantity) }

    init(id: Int, unitPrice: Decimal, quantity: Int) {
        self.id = id
        self.unitPrice = unitPrice
        self.quantity = quantity
    }
}
