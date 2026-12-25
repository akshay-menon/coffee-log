import SwiftUI

/// Lays out children left to right, wrapping onto new rows. Used for note chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    struct Cache {
        let idealSizes: [CGSize]
        var width: CGFloat?
        var spacing: CGFloat?
        var positions: [CGPoint] = []
        var size: CGSize = .zero
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(idealSizes: subviews.map { $0.sizeThatFits(.unspecified) })
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        arrange(maxWidth: proposal.width ?? .infinity, subviews: subviews, cache: &cache)
        return cache.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        arrange(maxWidth: bounds.width, subviews: subviews, cache: &cache)
        for (index, position) in cache.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                proposal: ProposedViewSize(width: min(bounds.width, cache.idealSizes[index].width), height: nil)
            )
        }
    }

    private func arrange(maxWidth: CGFloat, subviews: Subviews, cache: inout Cache) {
        guard cache.width != maxWidth || cache.spacing != spacing else { return }
        cache.width = maxWidth
        cache.spacing = spacing
        cache.positions.removeAll(keepingCapacity: true)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0

        for (index, ideal) in cache.idealSizes.enumerated() {
            let size = ideal.width > maxWidth
                ? subviews[index].sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                : ideal
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            cache.positions.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        cache.size = CGSize(width: widest, height: y + rowHeight)
    }
}
