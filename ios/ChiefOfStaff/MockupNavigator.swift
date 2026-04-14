import SwiftUI

struct MockupNavigator: View {
    var body: some View {
        NavigationStack {
            HomeView()
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    MockupNavigator()
}
