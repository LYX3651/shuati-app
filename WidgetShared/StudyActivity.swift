import ActivityKit

@available(iOS 16.1, *)
struct StudyAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var today: Int
        var current: Int
        var total: Int
        var exam: Bool
    }
}
