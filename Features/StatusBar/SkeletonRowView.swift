import NaqshViews
import SwiftUI

/// Loading placeholder: idle dot and two well capsules where the project and commit go.
struct SkeletonRowView: View {
  var body: some View {
    HStack(alignment: .top, spacing: NaqshSpace.s) {
      StatusDot(.idle).padding(.top, 4)
      GeometryReader { geo in
        VStack(alignment: .leading, spacing: NaqshSpace.s) {
          HStack {
            Capsule().fill(NaqshColor.well).frame(width: geo.size.width * 0.45, height: 8)
            Spacer()
            Capsule().fill(NaqshColor.well).frame(width: 40, height: 8)
          }
          Capsule().fill(NaqshColor.well).frame(width: geo.size.width * 0.8, height: 6)
        }
        .padding(.top, 4)
      }
    }
    .frame(height: 38)
  }
}
