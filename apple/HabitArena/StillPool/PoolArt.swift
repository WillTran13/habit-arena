// The Still Pool's painted art (docs/STILL_POOL.md, section 1): the background and the cut pieces
// from the app's StillPool/ folder (apple/Art/StillPool), made by apple/tools/stillpool/build.py.
// Decoded off the main thread and let go when the page closes, like the painted break scenes
// (PaintBank). A frame only draws art that is already decoded; a file that is missing (or not
// decoded yet) is nil, and its layer draws a plain shape in the same place.

import ImageIO
import SwiftUI

enum PoolArt {
    struct Art {
        let image: Image
        let cg: CGImage
        /// The file's size in its own pixels.
        let size: CGSize
        /// Where the piece sits on its canvas (sprites.json): pieces are placed and sized by this box.
        let box: CGRect
        /// A small map of where the piece is solid, for the pointer.
        let mask: [UInt8]
        let maskSize: Int

        /// True where the piece is solid; `u` is a point on the canvas, each axis 0 ... 1.
        func solid(_ u: CGPoint) -> Bool {
            guard maskSize > 0, u.x >= 0, u.x < 1, u.y >= 0, u.y < 1 else { return false }
            return mask[Int(u.y * CGFloat(maskSize)) * maskSize + Int(u.x * CGFloat(maskSize))] > 40
        }
    }

    static let folder = "StillPool"
    static let files = ["sp_back.jpg", "sp_saint.png", "sp_keeper_rest.png", "sp_keeper_pray.png", "sp_column_left.png", "sp_column_right.png",
                        "sp_lantern_round.png", "sp_lantern_tall.png", "sp_lantern_small.png", "sp_river_lotus.png",
                        "sp_koi_pale.png", "sp_koi_yellow.png", "sp_saint_tears.png", "sp_back_gold.png", "sp_saint_gold.png", "sp_saint_rust.png",
                        "sp_keeper_rest_gold.png", "sp_keeper_pray_gold.png", "sp_card_stone.jpg", "sp_card_corner.png"]
    /// Art the scene uses when it is there: the Saint with her light on, the Keeper with light on her face.
    static let optional = ["sp_saint_lit.png", "sp_keeper_rest_lit.png"]

    private static let lock = NSLock()
    private static var store: [String: Art?] = [:]
    private static var boxes: [String: CGRect]? = nil
    private static var generation = 0

    /// A piece that is already decoded; nil when it is missing or not decoded yet. Never decodes,
    /// so a frame can call it.
    static func ready(_ file: String) -> Art? {
        lock.lock(); defer { lock.unlock() }
        return store[file] ?? nil
    }

    /// A piece, decoded now when it is not yet (snapshots, and the preload's own thread).
    @discardableResult static func load(_ file: String) -> Art? {
        lock.lock()
        if let hit = store[file] { lock.unlock(); return hit }
        let started = generation
        lock.unlock()
        let made = decode(file)
        lock.lock(); defer { lock.unlock() }
        if let hit = store[file] { return hit }
        guard generation == started else { return made }
        store[file] = .some(made)
        return made
    }

    /// Decodes all of the art off the main thread, the background first, then tells the page.
    static func preload(then done: @escaping @MainActor () -> Void) {
        Task.detached(priority: .userInitiated) {
            for f in files + optional { load(f) }
            await done()
        }
    }

    /// Lets the art go when the page closes (the background is about 22 MB decoded).
    static func purge() {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        store.removeAll()
    }

    static func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: folder)
    }

    private static func decode(_ file: String) -> Art? {
        let name = (file as NSString).deletingPathExtension, ext = (file as NSString).pathExtension
        guard let url = url(name, ext),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        let size = CGSize(width: cg.width, height: cg.height)
        let placed = placement(file)
        // Where it is solid, 64 x 64 (only pieces with alpha need it).
        var mask: [UInt8] = [], n = 0
        if ext == "png" {
            n = 64
            mask = [UInt8](repeating: 0, count: n * n)
            mask.withUnsafeMutableBytes { buf in
                if let ctx = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) {
                    ctx.interpolationQuality = .medium
                    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
                }
            }
        }
        return Art(image: Image(decorative: cg, scale: 1), cg: cg, size: size,
                   box: placed ?? CGRect(origin: .zero, size: size), mask: mask, maskSize: n)
    }

    /// sprites.json: each piece's box on its canvas.
    private static func placement(_ file: String) -> CGRect? {
        lock.lock()
        if let book = boxes { lock.unlock(); return book[file] }
        lock.unlock()
        var book: [String: CGRect] = [:]
        struct Entry: Decodable { var box: [Double] }
        if let url = url("sprites", "json"), let data = try? Data(contentsOf: url),
           let read = try? JSONDecoder().decode([String: Entry].self, from: data) {
            for (k, e) in read where e.box.count == 4 {
                book[k] = CGRect(x: e.box[0], y: e.box[1], width: e.box[2] - e.box[0], height: e.box[3] - e.box[1])
            }
        }
        lock.lock(); boxes = book; lock.unlock()
        return book[file]
    }
}
