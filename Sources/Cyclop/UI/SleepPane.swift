import SwiftUI

/// One button across the whole pane, same as Utilities: the tab is a single
/// switch, and a switch reads as a state, not a list.
struct SleepPane: View {
    @ObservedObject var store: SleepStore

    var body: some View {
        Button {
            store.toggle()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.white)

                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)

                Text(caption)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(Theme.contentAnimation, value: store.status)
    }

    private var symbol: String {
        switch store.status {
        case .off: return "moon.zzz"
        case .on: return "moon.zzz.fill"
        case .needsPassword: return "lock.fill"
        case .askingPassword: return "lock.rotation"
        }
    }

    private var title: String {
        switch store.status {
        case .off: return localized("Sleep")
        case .on: return localized("Staying Awake")
        case .needsPassword: return localized("Password Needed")
        case .askingPassword: return localized("Waiting for Password")
        }
    }

    private var caption: String {
        switch store.status {
        case .off:
            return localized("The Mac sleeps when the lid closes.\nTap to keep it awake")
        case .on:
            return localized("The lid can close — the Mac stays awake and\nreachable. Not in a bag on battery: it can overheat")
        case .needsPassword:
            return localized("The switch needs one password entry.\nTap again and confirm in the macOS window")
        case .askingPassword:
            return localized("Confirm the permission in the macOS window —\nasked once, for this switch only")
        }
    }
}
