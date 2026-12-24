/// The API key of the process. The first key given stays in use until the app
/// restarts, as on Android, where the SDK is created with its key. Another
/// key, from a Dart side that started over in the same process, is not taken,
/// which is said once.
struct ProcessKey {
  enum Answer: Equatable {
    /// The first key: the SDK is given it.
    case use
    /// The key in use already, or another one after the warning was given.
    case keep
    /// Another key, for the first time: the SDK keeps its own, and the log says so.
    case keepAndWarn
  }

  private var key: String?
  private var hasWarned = false

  mutating func take(_ candidate: String) -> Answer {
    guard let key else {
      self.key = candidate
      return .use
    }
    guard candidate != key, !hasWarned else { return .keep }
    hasWarned = true
    return .keepAndWarn
  }
}
