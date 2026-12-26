import SwiftUI

struct PrintTabs<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let color: Color
    let select: (Option) -> Void
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { tab in
                let active = tab == selection
                let title = label(tab)
                Button { select(tab) } label: {
                    Text(title)
                        .font(.headline)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(active ? .black : Color.primary)
                        .background(active ? color : Color.paper)
                        .overlay(alignment: .bottom) {
                            if active { Rectangle().fill(.black).frame(height: 3) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(title) }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
    }
}
