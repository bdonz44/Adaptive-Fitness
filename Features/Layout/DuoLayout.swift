import SwiftUI

/// iPhone Duo: the outer screen is a normal (compact) iPhone width; the inner screen is regular width.
/// Layout follows the size class, never the device or orientation, and re-flows when you fold or unfold.
enum DuoLayout {
    /// Widest a single column of cards or text should get (lines stay readable on the inner screen).
    static let readableWidth: CGFloat = 720
    /// Widest the two-column card layout gets.
    static let twoColumnWidth: CGFloat = 1180
}

/// Cards in one column on a phone-width screen, two balanced columns on a wide one.
struct CardColumns<ID: Hashable, Content: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let ids: [ID]
    var spacing: CGFloat = 18
    @ViewBuilder let content: (ID) -> Content

    var body: some View {
        if sizeClass == .regular && ids.count > 1 {
            HStack(alignment: .top, spacing: spacing) {
                column(Array(ids.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)))
                column(Array(ids.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)))
            }
            .frame(maxWidth: DuoLayout.twoColumnWidth)
            .frame(maxWidth: .infinity)
        } else {
            column(ids)
        }
    }

    private func column(_ list: [ID]) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(list, id: \.self) { content($0) }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

extension View {
    /// Keeps a single column at a comfortable width, centered, on the wide inner screen.
    func readableWidth(_ width: CGFloat = DuoLayout.readableWidth) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}
