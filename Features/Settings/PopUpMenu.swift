import NaqshViews
import SwiftUI

/// Pop-up in the house style: a well capsule with the value in ink and an up-down chevron.
/// Native pop-ups draw their value in grey, which Naqsh doesn't allow for text.
struct PopUpMenu<Value: Hashable>: View {
  let title: String
  let options: [(value: Value, label: String)]
  @Binding var selection: Value

  var body: some View {
    Menu {
      Picker(title, selection: $selection) {
        ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
      }
      .pickerStyle(.inline)
      .labelsHidden()
    } label: {
      PopUpLabel(options.first(where: { $0.value == selection })?.label ?? "–")
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel(title)
  }
}

/// The capsule face of a pop-up.
struct PopUpLabel: View {
  let text: String
  init(_ text: String) { self.text = text }

  var body: some View {
    HStack(spacing: NaqshSpace.xs) {
      Text(text).lineLimit(1)
      Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
    }
    .font(NaqshType.small.font)
    .foregroundStyle(NaqshColor.ink)
    .padding(.horizontal, NaqshSpace.m)
    .frame(minHeight: NaqshSpace.rowHeight)
    .background(Capsule().fill(NaqshColor.well))
    .contentShape(Capsule())
  }
}
