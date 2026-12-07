import Foundation

struct RefreshStatus: Equatable {
  var lastRefresh: Date?
  var nextRefresh: Date?
  var isStale: Bool
  var isRefreshing: Bool
  var error: String?
  /// When the last refresh failed, for "Update failed 2 min ago".
  var lastFailure: Date? = nil

  static let idle = RefreshStatus(lastRefresh: nil, nextRefresh: nil, isStale: false, isRefreshing: false, error: nil)
}
