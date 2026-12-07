import SwiftUI

private enum Constants {
    static let iconSize: CGFloat = 44
    static let spacing: CGFloat = 12
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: Constants.spacing) {
            Image(systemName: icon)
                .resizable()
                .scaledToFit()
                .frame(width: Constants.iconSize, height: Constants.iconSize)
                .foregroundStyle(AppColors.textSecondary)

            Text(title)
                .font(AppFonts.title)
                .foregroundStyle(AppColors.textPrimary)

            Text(subtitle)
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
