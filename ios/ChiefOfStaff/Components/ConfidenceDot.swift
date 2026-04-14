import SwiftUI

struct ConfidenceDot: View {
    let confidence: Double

    private var color: Color {
        if confidence > 0.85 { return .actionAdded }
        if confidence > 0.60 { return .actionConflict }
        return .actionSkipped
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .shadow(color: color.opacity(0.6), radius: 3)
    }
}
