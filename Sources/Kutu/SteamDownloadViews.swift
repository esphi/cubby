import SwiftUI

struct SteamDownloadCard: View {
    let items: [SteamDownloads.Item]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                CardTitle(text: L("Steam indirmeleri"), icon: "gamecontroller.fill")
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    .help(item.name)
                                Text(item.status).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: 68)
            }
        }
    }
}
