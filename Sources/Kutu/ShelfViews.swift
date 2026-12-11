import AppKit
import SwiftUI

/// Satıra sığmayan düğmeleri alt satıra geçirir.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        let h = rows.last.map { $0.y + $0.h } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.w).max() ?? 0, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let sz = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(sz))
                x += sz.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var y: CGFloat = 0; var w: CGFloat = 0; var h: CGFloat = 0 }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, v) in subviews.enumerated() {
            let sz = v.sizeThatFits(.unspecified)
            if !rows[rows.count - 1].items.isEmpty, rows[rows.count - 1].w + spacing + sz.width > width {
                let prev = rows[rows.count - 1]
                rows.append(Row(y: prev.y + prev.h + spacing))
            }
            var r = rows[rows.count - 1]
            r.w += (r.items.isEmpty ? 0 : spacing) + sz.width
            r.h = max(r.h, sz.height)
            r.items.append(i)
            rows[rows.count - 1] = r
        }
        return rows
    }
}

// MARK: - Kamera aynası

struct MirrorPanel: View {
    @ObservedObject var mirror: Mirror

    var body: some View {
        ZStack {
            if let p = mirror.problem {
                Text(p).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            } else {
                MirrorView(session: mirror.session)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.05)))
    }
}
