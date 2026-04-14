import SwiftUI

// MARK: - Domain top line helper
private struct DomainTopLine: View {
    let color: Color

    var body: some View {
        color
            .frame(height: 1)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 20,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 20
                )
            )
    }
}

// MARK: - View modifiers

extension View {

    /// Standard bento card — warm dark surface, frost border, domain top line
    func eventCardStyle(domain: EventDomain) -> some View {
        self
            .background(Color.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
            )
            .overlay(alignment: .top) {
                DomainTopLine(color: domain.color)
            }
    }

    /// Amber-filled card — for conflict alerts and primary action cards
    func amberCardStyle() -> some View {
        self
            .background(Color.accentAmber)
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    /// CoS reasoning card — dark surface, amber left accent
    func cosCardStyle() -> some View {
        self
            .background(Color.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
            )
            .overlay(alignment: .leading) {
                Color.accentAmber
                    .frame(width: 2)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 20,
                            bottomLeadingRadius: 20,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 0
                        )
                    )
            }
    }

    /// Trust prompt card — amber gradient top line
    func trustPromptCardStyle() -> some View {
        self
            .background(Color.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
            )
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [Color.accentAmber, Color.orbPurple],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 1)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 20,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 20
                    )
                )
            }
    }

    /// Settings group card
    func settingsGroupStyle() -> some View {
        self
            .background(Color.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.frostBorder, lineWidth: 0.5)
            )
    }

    /// Pill button — prominent: amber fill, white text (primary CTA); quiet: dark surface, secondary text
    func pillButtonStyle(prominent: Bool) -> some View {
        self
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(prominent ? Color.accentAmber : Color.cardSurface)
            .foregroundStyle(prominent ? Color.white : Color.secondaryText)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(prominent ? Color.clear : Color.frostBorderMed, lineWidth: 0.5)
            )
    }
}
