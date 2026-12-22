import PenciledInCore
import SwiftData
import SwiftUI

/// Settings: the services the household subscribes to, the sync status, the
/// required data credits, and the version.
struct SettingsScreen: View {
    let viewModel: SettingsViewModel

    @Query private var entries: [WatchlistEntry]
    @Query private var serviceSelections: [ServiceSelection]
    @Environment(\.scenePhase) private var scenePhase

    /// From `docs/DESIGN.md` and the mockup.
    private static let sideMargin: CGFloat = 82
    private static let screenWidth: CGFloat = 1920
    private static let tileSize = CGSize(width: 244, height: 150)
    private static let tileSpacing: CGFloat = 22
    private static let cardWidth: CGFloat = 636
    private static let columns = Array(
        repeating: GridItem(.fixed(tileSize.width), spacing: tileSpacing), count: 4)

    var body: some View {
        // A scroll view, as on the other screens, so the content sits under
        // the tab bar and reaches the side margins the same way. Everything
        // fits on one screen.
        ScrollView {
            HStack(alignment: .top, spacing: 0) {
                services
                    // The grid would otherwise take all the width it is
                    // offered, leaving none to push the cards to the margin.
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 40)
                cards
            }
            // The tvOS screen is always 1920 points wide. Given its width
            // outright, the row reaches both margins; left to stretch, it
            // settles at its narrowest.
            .frame(width: Self.screenWidth - 2 * Self.sideMargin, alignment: .topLeading)
            .padding(.horizontal, Self.sideMargin)
            // The heading and the cards start 178 from the top, as in the
            // mockup.
            .padding(.top, 20)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // A focused tile grows past the grid; do not cut it off.
        .scrollClipDisabled()
        .ignoresSafeArea(edges: .horizontal)
        .background(Palette.background.ignoresSafeArea())
        // A choice made on another Apple TV shows here when iCloud delivers it.
        .task(id: serviceSelections.map(\.dateModified)) {
            viewModel.refresh()
        }
        // Signing in or out of iCloud happens outside the app.
        .task(id: scenePhase) {
            if scenePhase == .active {
                await viewModel.refreshSync()
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } })
        ) {
            Button("OK") { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: My services

    private var services: some View {
        VStack(alignment: .leading, spacing: 0) {
            PencilHeading("My Services")

            Text(SettingsViewModel.introduction)
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
                .lineSpacing(4)
                .frame(width: 1000, alignment: .leading)
                .padding(.top, 22)

            LazyVGrid(columns: Self.columns, alignment: .leading, spacing: Self.tileSpacing) {
                ForEach(viewModel.tiles) { tile in
                    Button {
                        viewModel.toggle(tile.id)
                    } label: {
                        ServiceTileLabel(tile: tile, size: Self.tileSize)
                    }
                    .buttonStyle(.pencilFocus)
                    .accessibilityLabel(tile.name)
                    .accessibilityValue(tile.statusText)
                    .accessibilityAddTraits(tile.isSubscribed ? .isSelected : [])
                    .accessibilityHint(
                        tile.isSubscribed
                            ? "Removes it from your services." : "Adds it to your services."
                    )
                    .accessibilityIdentifier("settings-service-\(tile.id)")
                }
            }
            .padding(.top, 32)

            Text(SettingsViewModel.syncNote)
                .font(.metadata)
                .foregroundStyle(.tertiaryText)
                .padding(.top, 30)
        }
    }

    // MARK: Cards

    private var cards: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SectionLabel("Sync")
                ForEach(viewModel.syncRows(titleCount: entries.count)) { row in
                    HStack {
                        Text(row.label)
                            .foregroundStyle(Palette.textSecondary)
                        Spacer(minLength: 20)
                        Text(row.value)
                            .fontWeight(.semibold)
                            .foregroundStyle(Palette.textPrimary)
                    }
                    .font(.bodyText)
                    .lineLimit(1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.label): \(row.value)")
                    .accessibilityIdentifier("settings-sync-\(row.label)")
                }
            }

            SettingsCard {
                SectionLabel("Data credits")
                ForEach(SettingsViewModel.credits, id: \.self) { credit in
                    Text(credit)
                        .font(.metadata)
                        .foregroundStyle(Palette.textSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityIdentifier("settings-credits")

            SettingsCard {
                HStack {
                    Text(viewModel.appName)
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 20)
                    Text(viewModel.versionText)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.textPrimary)
                }
                .font(.bodyText)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings-version")
            }
        }
        .frame(width: Self.cardWidth)
    }
}

/// A service tile: cream when subscribed, surface when not, with the state
/// in words so the color is never the only sign.
private struct ServiceTileLabel: View {
    let tile: ServiceTile
    let size: CGSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tile.name)
                .font(.tileTitle)
            Spacer(minLength: 0)
            Text(tile.statusText)
                .font(.tileStatus)
        }
        .foregroundStyle(tile.isSubscribed ? Palette.graphite : Palette.textPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(20)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(
            tile.isSubscribed ? Palette.textPrimary : Palette.surface,
            in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A card on the right of Settings.
private struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

#if DEBUG
    #Preview("Settings", traits: .fixedLayout(width: 1920, height: 1080)) {
        let dependencies = SampleData.dependencies()
        RootView(dependencies: dependencies, tab: .settings)
            .modelContainer(dependencies.modelContainer)
    }
#endif
