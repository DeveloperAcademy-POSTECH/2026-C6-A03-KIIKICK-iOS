//
//  FieldThumbnailView.swift
//  KIIKICK
//

import CoreLocation
import SwiftData
import SwiftUI

struct FieldThumbnailView: View {
    let coordinates: [CLLocationCoordinate2D]
    /// 저장된 경기장이면 넘겨서 스냅샷을 캐싱한다. 아직 저장 전(FieldNamingView)이면
    /// nil로 둬서 매번 새로 렌더링한다 — 어차피 최초 1회뿐이라 캐싱 대상이 아니다.
    var field: Field? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var snapshotImage: UIImage?

    private static let size = CGSize(width: 354, height: 138)

    var body: some View {
        ZStack {
            if let snapshotImage {
                Image(uiImage: snapshotImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Color.gray800
                ProgressView()
                    .tint(.mint500)
            }
        }
        .frame(height: 138)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        // .padding(24)
        .background(Color.gray900, in: RoundedRectangle(cornerRadius: 12))
        .task(id: coordinates) {
            if let cachedData = field?.thumbnailData, let cachedImage = UIImage(data: cachedData) {
                snapshotImage = cachedImage
                return
            }
            guard let rendered = await NaverMapSnapshotter.renderSnapshot(for: coordinates, size: Self.size) else { return }
            snapshotImage = rendered
            if let field {
                field.thumbnailData = rendered.pngData()
                try? modelContext.save()
            }
        }
    }
}

extension CLLocationCoordinate2D: @retroactive Equatable {
    public static func == (lhs: CLLocationCoordinate2D, rhs: CLLocationCoordinate2D) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}

#Preview {
    FieldThumbnailView(coordinates: [
        CLLocationCoordinate2D(latitude: 37.5, longitude: 127.0),
        CLLocationCoordinate2D(latitude: 37.5, longitude: 127.001),
        CLLocationCoordinate2D(latitude: 37.501, longitude: 127.001),
        CLLocationCoordinate2D(latitude: 37.501, longitude: 127.0),
    ])
    .padding()
    .background(Color.gray950)
}
