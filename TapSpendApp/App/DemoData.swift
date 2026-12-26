import ExpenseCore
import Foundation

/// Debug-only demo data: `-demoData longHistory` stores 1,000 filed payments spread evenly from 1 January of the
/// current year to now, so Activity under "This year" has hundreds of day sections to scroll through. It is for the
/// smooth-scrolling UI test and for checking the list on a device (requirement 29). A Release build ignores the
/// argument, and so does a launch without it.
enum DemoData {
    static let argumentKey = "demoData"
    static let longHistoryName = "longHistory"
    static let longHistoryCount = 1_000

    #if DEBUG
    /// The word after `-demoData`, read from the raw arguments rather than through UserDefaults, which parses
    /// argument values as property lists.
    private static var requestedName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + argumentKey), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// The same 1,000 payments for the same `now` and calendar: dates from the start of the year to `now`, an amount
    /// from 5.25 to 94.25, one of 17 merchants and a built-in category in turn. Every payment is filed and has no card.
    static func longHistory(now: Date, calendar: Calendar = .current) -> [ExpenseSnapshot] {
        let start = calendar.dateInterval(of: .year, for: now)?.start ?? now.addingTimeInterval(-365 * 86_400)
        let span = now.timeIntervalSince(start)
        let categories = CategoryCatalog.builtIn
        return (0..<longHistoryCount).map { index in
            let fraction = Double(index) / Double(longHistoryCount - 1)
            // Whole minutes, so two payments never share an instant by rounding.
            let date = start.addingTimeInterval((span * fraction / 60).rounded(.down) * 60)
            return ExpenseSnapshot(
                id: UUID(uuid: uuid(for: index)),
                money: Money(amount: Decimal(500 + (index % 90) * 100 + 25) / 100, currency: .eur),
                merchant: "Demo merchant \(index % 17)",
                paymentDate: date, createdAt: date, modifiedAt: date, categorizedAt: date,
                source: .automated,
                categoryID: categories[index % categories.count].id)
        }
    }

    /// Stores the long history in the open store, in one transaction. Throws when the app has no store.
    @MainActor
    static func storeLongHistory(in dependencies: AppDependencies, now: Date = Date()) async throws {
        guard let controller = dependencies.controller else { throw PickerFixture.FixtureError.noStore }
        let repository = CoreDataRepository(controller: controller, preferences: dependencies.preferences)
        try await repository.insertAll(longHistory(now: now))
    }

    /// A stable id per index, so the payments have the same identity in every launch.
    private static func uuid(for index: Int) -> uuid_t {
        let value = UInt32(truncatingIfNeeded: index)
        return (0xDE, 0xAD, 0xBE, 0xEF, 0, 0, 0x40, 0, 0x80, 0, 0, 0, UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF),
                UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF))
    }

    #endif

    /// Stores the requested demo data in one transaction. Failures go to the report the shell shows for UI tests.
    /// Does nothing without the launch argument, and always in a Release build.
    @MainActor
    static func seedIfRequested(in dependencies: AppDependencies, report: PickerFixture.Report) async {
        #if DEBUG
        guard let name = requestedName else { return }
        guard name == longHistoryName else {
            report.fail("Unknown demo data \(name)")
            return
        }
        do {
            report.stage = "storing the long history"
            try await storeLongHistory(in: dependencies)
        } catch {
            report.fail("\(report.stage): \(error)")
        }
        #endif
    }
}

#if DEBUG
import CoreData

extension CoreDataRepository {
    /// Inserts finished payments as they are, in one transaction. For demo data and tests only.
    func insertAll(_ expenses: [ExpenseSnapshot]) async throws {
        try await run { context in
            for expense in expenses {
                let record = NSEntityDescription.insertNewObject(forEntityName: PersistenceModel.Entity.expense, into: context)
                RecordMapping.write(expense, to: record)
            }
        }
    }
}
#endif
