import Foundation

/// On-device persistence: a single JSON file in Documents. No account, no network.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var items: [ReminderItem] = []
    @Published private(set) var notificationsDenied = false

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("items.json")
    }

    init() {
        load()
    }

    // MARK: - Queries

    var unresolved: [ReminderItem] {
        items.filter { !$0.isDone }.sorted { $0.dueDate < $1.dueDate }
    }
    var overdue: [ReminderItem] { unresolved.filter { $0.isOverdue } }
    var dueToday: [ReminderItem] {
        unresolved.filter { Calendar.current.isDateInToday($0.dueDate) }
    }
    var nextAlarm: ReminderItem? {
        let now = Date()
        return unresolved
            .compactMap { item in item.nextFireDate(after: now).map { (item, $0) } }
            .min { $0.1 < $1.1 }?.0
    }
    func items(on day: Date) -> [ReminderItem] {
        items.filter { Calendar.current.isDate($0.dueDate, inSameDayAs: day) }
            .sorted { $0.dueDate < $1.dueDate }
    }
    func item(id: UUID) -> ReminderItem? { items.first { $0.id == id } }

    // MARK: - Mutations (each reschedules notifications)

    func add(_ item: ReminderItem) {
        items.append(item)
        persistAndReschedule()
    }

    func update(_ item: ReminderItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i] = item
        persistAndReschedule()
    }

    func delete(_ item: ReminderItem) {
        items.removeAll { $0.id == item.id }
        persistAndReschedule()
    }

    func delete(id: UUID) {
        items.removeAll { $0.id == id }
        persistAndReschedule()
    }

    /// Marking a repeating item done advances it to its next occurrence
    /// instead of completing it forever.
    func markDone(id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        if items[i].repeatRule != .none {
            items[i].dueDate = items[i].nextDueDate(after: Date())
            items[i].isDone = false
        } else {
            items[i].isDone = true
        }
        persistAndReschedule()
    }

    func toggleDone(_ item: ReminderItem) {
        if item.isDone {
            guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
            items[i].isDone = false
            persistAndReschedule()
        } else {
            markDone(id: item.id)
        }
    }

    func refreshNotifications() {
        NotificationManager.shared.reschedule(items: items)
        NotificationManager.shared.authorizationStatus { [weak self] status in
            Task { @MainActor in
                self?.notificationsDenied = (status == .denied)
            }
        }
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([ReminderItem].self, from: data)
        else { return }
        items = decoded
    }

    private func persistAndReschedule() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
        NotificationManager.shared.reschedule(items: items)
    }
}
