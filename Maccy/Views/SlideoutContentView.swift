import SwiftUI

struct HistoryInsightsView: View {
  @Environment(AppState.self) private var appState
  let insights: HistoryInsights

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("history_insights_title")
          .font(.title3.weight(.semibold))

        VStack(alignment: .leading, spacing: 10) {
          Text("history_insights_streaks")
            .font(.headline)

          HStack(spacing: 12) {
            metric(
              title: "history_insights_current_streak",
              value: "\(insights.streak.currentDays)",
              suffix: "history_insights_days"
            )
            metric(
              title: "history_insights_longest_streak",
              value: "\(insights.streak.longestDays)",
              suffix: "history_insights_days"
            )
            metric(
              title: "history_insights_active_days",
              value: "\(insights.streak.activeDays)",
              suffix: "history_insights_days"
            )
          }
        }
        .padding(12)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

        section(
          title: "history_insights_most_used",
          clips: insights.mostUsed,
          emptyKey: "history_insights_empty_most_used"
        )

        section(
          title: "history_insights_repeated",
          clips: insights.repeatedCopies,
          emptyKey: "history_insights_empty_repeated"
        )
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .controlSize(.small)
  }

  private func metric(title: LocalizedStringKey, value: String, suffix: LocalizedStringKey) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .foregroundStyle(.secondary)
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(value)
          .font(.title2.weight(.semibold))
        Text(suffix)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func section(title: LocalizedStringKey, clips: [HistoryInsights.Clip], emptyKey: LocalizedStringKey) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.headline)

      if clips.isEmpty {
        Text(emptyKey)
          .foregroundStyle(.secondary)
      } else {
        ForEach(clips) { clip in
          Button {
            select(clip.item)
          } label: {
            card(for: clip.item, subtitle: clip.detail)
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  private func select(_ item: HistoryItemDecorator) {
    appState.resetSlideoutContentMode()
    Task { @MainActor in
      appState.history.select(item)
    }
  }

  @ViewBuilder
  private func card(for item: HistoryItemDecorator, subtitle: String) -> some View {
    HStack(alignment: .top, spacing: 10) {
      if item.hasImage {
        Group {
          if let thumbnailImage = item.thumbnailImage {
            Image(nsImage: thumbnailImage)
              .resizable()
              .aspectRatio(contentMode: .fill)
          } else {
            Rectangle()
              .fill(Color.gray.opacity(0.25))
              .overlay {
                Image(systemName: "photo")
                  .foregroundStyle(.secondary)
              }
          }
        }
        .frame(width: 56, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 6))
      }

      VStack(alignment: .leading, spacing: 2) {
        Text(item.displayTitle)
          .lineLimit(2)
        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    .task {
      item.ensureThumbnailImage()
      item.ensureRecognizedText()
    }
  }
}

struct FavoritesView: View {
  @Environment(AppState.self) private var appState
  let items: [HistoryItemDecorator]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("favorites_title")
          .font(.title3.weight(.semibold))

        if items.isEmpty {
          Text("favorites_empty")
            .foregroundStyle(.secondary)
        } else {
          ForEach(items) { item in
            Button {
              select(item)
            } label: {
              card(for: item)
            }
            .buttonStyle(.plain)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .controlSize(.small)
  }

  private func select(_ item: HistoryItemDecorator) {
    appState.resetSlideoutContentMode()
    Task { @MainActor in
      appState.history.select(item)
    }
  }

  @ViewBuilder
  private func card(for item: HistoryItemDecorator) -> some View {
    HStack(alignment: .top, spacing: 10) {
      if item.hasImage {
        Group {
          if let thumbnailImage = item.thumbnailImage {
            Image(nsImage: thumbnailImage)
              .resizable()
              .aspectRatio(contentMode: .fill)
          } else {
            Rectangle()
              .fill(Color.gray.opacity(0.25))
              .overlay {
                Image(systemName: "photo")
                  .foregroundStyle(.secondary)
              }
          }
        }
        .frame(width: 56, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 6))
      }

      VStack(alignment: .leading, spacing: 4) {
        Text(item.displayTitle)
          .lineLimit(2)
        HStack(spacing: 6) {
          if let application = item.application {
            Text(application)
          }
          Text(item.item.lastCopiedAt, style: .relative)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }

      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    .task {
      item.ensureThumbnailImage()
      item.ensureRecognizedText()
    }
  }
}

struct SlideoutContentView: View {
  @Environment(AppState.self) var appState

  var body: some View {
    VStack {
      ToolbarView()

      if appState.slideoutContentMode == .favorites {
        FavoritesView(items: appState.history.favoriteItems)
      } else if appState.slideoutContentMode == .historyInsights {
        HistoryInsightsView(insights: appState.history.insights)
      } else if let item = appState.navigator.leadHistoryItem {
        PreviewItemView(item: item)
      } else if let pasteStack = appState.history.pasteStack,
        appState.navigator.pasteStackSelected {
        PasteStackPreviewView(pasteStack: pasteStack)
      } else {
        EmptyView()
      }
    }
    .padding(.horizontal)
    .padding(.bottom)
    .padding(.top, Popup.verticalPadding)
  }

}
