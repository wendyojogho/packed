import UIKit

final class ImageCache {
    static let shared = ImageCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 240
    }

    func image(for id: UUID, data: Data?) -> UIImage? {
        guard let data else { return nil }
        let key = cacheKey(id: id, data: data)
        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    private func cacheKey(id: UUID, data: Data) -> String {
        let prefix = data.prefix(24).reduce(into: UInt64(0)) { hash, byte in
            hash = hash &* 31 &+ UInt64(byte)
        }
        let suffix = data.suffix(24).reduce(into: UInt64(0)) { hash, byte in
            hash = hash &* 31 &+ UInt64(byte)
        }
        return "\(id.uuidString)-\(data.count)-\(prefix)-\(suffix)"
    }
}
