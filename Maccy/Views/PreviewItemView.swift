import KeyboardShortcuts
import SwiftUI

struct PreviewItemView: View {
  var item: HistoryItemDecorator

  @ViewBuilder
  private func extractedTextSection(text: String?) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("ExtractedText", tableName: "PreviewItemView")
          .font(.headline)

        Spacer()

        if let text, !text.isEmpty {
          Button {
            Clipboard.shared.copy(text)
          } label: {
            Label {
              Text("CopyExtractedText", tableName: "PreviewItemView")
            } icon: {
              Image(systemName: "doc.on.doc")
            }
            .labelStyle(.titleAndIcon)
          }
          .buttonStyle(.borderless)
        }
      }

      Group {
        if let text, !text.isEmpty {
          ScrollView {
            Text(text)
              .frame(maxWidth: .infinity, alignment: .leading)
              .font(.body)
              .textSelection(.enabled)
          }
        } else {
          Text("NoExtractedText", tableName: "PreviewItemView")
            .foregroundStyle(.secondary)
        }
      }
      .frame(minHeight: 120, maxHeight: 220, alignment: .topLeading)
      .padding(10)
      .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }
  }

  @ViewBuilder
  func previewImage(content: () -> some View) -> some View {
    content()
      .aspectRatio(contentMode: .fit)
      .clipShape(.rect(cornerRadius: 5))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if item.hasImage {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            AsyncView<NSImage?, _, _> {
              return await item.asyncGetPreviewImage()
            } content: { image in
              if let image = image {
                previewImage {
                  Image(nsImage: image)
                    .resizable()
                }
              } else {
                previewImage {
                  ZStack {
                    Color.gray.opacity(0.3)
                      .frame(
                        idealWidth: HistoryItemDecorator.previewImageSize.width,
                        idealHeight: HistoryItemDecorator.previewImageSize.height
                      )
                    Image(systemName: "photo.badge.exclamationmark")
                      .symbolRenderingMode(.multicolor)
                      .frame(alignment: .center)
                  }
                }
              }
            } placeholder: {
              previewImage {
                ZStack {
                  Color.gray.opacity(0.3)
                    .frame(
                      idealWidth: HistoryItemDecorator.previewImageSize.width,
                      idealHeight: HistoryItemDecorator.previewImageSize.height
                    )
                  ProgressView()
                    .frame(alignment: .center)
                }
              }
            }

            AsyncView<String?, _, _> {
              return await item.asyncGetRecognizedText()
            } content: { text in
              extractedTextSection(text: text)
            } placeholder: {
              VStack(alignment: .leading, spacing: 8) {
                Text("ExtractedText", tableName: "PreviewItemView")
                  .font(.headline)
                HStack(spacing: 8) {
                  ProgressView()
                  Text("ExtractingText", tableName: "PreviewItemView")
                    .foregroundStyle(.secondary)
                }
                .frame(minHeight: 120, maxHeight: 220, alignment: .topLeading)
                .padding(10)
                .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
              }
            }
          }
        }
      } else {
        ScrollView {
          Text(item.text)
            .font(.body)
        }
      }

      Spacer(minLength: 0)

      Divider()
        .padding(.vertical)

      if let application = item.application {
        HStack(spacing: 3) {
          Text("Application", tableName: "PreviewItemView")
          AppImageView(
            appImage: item.applicationImage,
            size: NSSize(width: 11, height: 11)
          )
          Text(application)
        }
      }

      HStack(spacing: 3) {
        Text("FirstCopyTime", tableName: "PreviewItemView")
        Text(item.item.firstCopiedAt, style: .date)
        Text(item.item.firstCopiedAt, style: .time)
      }

      HStack(spacing: 3) {
        Text("LastCopyTime", tableName: "PreviewItemView")
        Text(item.item.lastCopiedAt, style: .date)
        Text(item.item.lastCopiedAt, style: .time)
      }

      HStack(spacing: 3) {
        Text("NumberOfCopies", tableName: "PreviewItemView")
        Text(String(item.item.numberOfCopies))
      }
    }
    .controlSize(.small)
  }
}
