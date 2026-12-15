import UIKit

/// 题目图片缓存：避免每次界面刷新都从磁盘解码图片
enum ImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 60
        return c
    }()

    static func clear() { cache.removeAllObjects() }

    static func image(at url: URL) -> UIImage? {
        let key = url.path as NSString
        if let img = cache.object(forKey: key) { return img }
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}
