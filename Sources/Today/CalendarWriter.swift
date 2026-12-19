import EventKit
import Foundation
import TodayCore

struct CalendarOffer: Equatable {
    let id: UUID
    let title: String
    let moment: Moment
    struct StepSource: Equatable {
        let parent: UUID
        let day: String
        let text: String
    }
    var step: StepSource?
    let links: [MeetingLink]
    var includeLink = false
    var linkIndex = 0
    var eventURL: URL? {
        guard includeLink, links.indices.contains(linkIndex) else { return nil }
        return links[linkIndex].url
    }
    var minutes = 30
    var end: Date { moment.start.addingTimeInterval(Double(minutes)*60) }

    func matches(_ plan: Plan) -> Bool {
        if let step {
            guard plan.day(of:step.parent) == step.day,
                  let current = plan.entry(step.parent)?.subtasks.first(where:{ $0.id == id }) else { return false }
            return current.title == step.text
        }
        guard let entry = plan.entry(id) else { return false }
        let current = entry.meeting
        return plan.day(of:id) == moment.day && entry.time == moment.time &&
               current.title == title && current.links == links
    }
}

protocol CalendarWriter {
    // Both operations run only after an explicit per-task confirmation.
    func authorize(_ completion: @escaping (Result<Void,Error>) -> Void)
    func save(_ offer: CalendarOffer) throws
}

final class SystemCalendar: CalendarWriter {
    enum Failure: LocalizedError {
        case unbundled, denied, unavailable
        var errorDescription: String? {
            switch self {
            case .unbundled: return "Open the packaged Today.app to use Calendar."
            case .denied: return "Allow Today in System Settings → Privacy & Security → Calendars."
            case .unavailable: return "Set a writable default calendar in Calendar settings."
            }
        }
    }

    private lazy var store = EKEventStore()

    func authorize(_ completion: @escaping (Result<Void,Error>) -> Void) {
        let key: String
        if #available(macOS 14, *) { key = "NSCalendarsWriteOnlyAccessUsageDescription" }
        else { key = "NSCalendarsUsageDescription" }
        guard Bundle.main.object(forInfoDictionaryKey:key) != nil else {
            completion(.failure(Failure.unbundled))
            return
        }
        let status = EKEventStore.authorizationStatus(for:.event)
        if status == .denied || status == .restricted {
            completion(.failure(Failure.denied))
            return
        }
        let reply: (Bool,Error?) -> Void = { allowed, error in
            DispatchQueue.main.async {
                completion(allowed ? .success(()) : .failure(error ?? Failure.denied))
            }
        }
        if #available(macOS 14, *) {
            store.requestWriteOnlyAccessToEvents(completion:reply)
        } else {
            store.requestAccess(to:.event,completion:reply)
        }
    }

    // Creating a draft alone never reads or saves an event.
    static func makeEvent(_ offer: CalendarOffer, in store: EKEventStore) -> EKEvent {
        let event = EKEvent(eventStore:store)
        event.title = offer.title
        event.startDate = offer.moment.start
        event.endDate = offer.end
        event.timeZone = offer.moment.zone
        event.url = offer.eventURL
        return event
    }

    func save(_ offer: CalendarOffer) throws {
        guard let calendar = store.defaultCalendarForNewEvents else { throw Failure.unavailable }
        let event = Self.makeEvent(offer,in:store)
        event.calendar = calendar
        try store.save(event,span:.thisEvent,commit:true)
    }
}
