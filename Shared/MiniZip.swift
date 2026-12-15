import Foundation
import Compression

/// 轻量 ZIP 解压 / 打包（支持存储 / Deflate，兼容 UTF-8 与 GBK 文件名）
enum MiniZip {

    enum ZipError: LocalizedError {
        case invalidArchive
        case corrupted
        case unsupportedMethod(Int)
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .invalidArchive: return "不是有效的 ZIP 压缩包"
            case .corrupted: return "压缩包已损坏"
            case .unsupportedMethod(let m): return "不支持的压缩方式（\(m)），请使用标准 ZIP 压缩"
            case .tooLarge: return "数据太大，无法打包成 ZIP"
            }
        }
    }

    static func extract(zipURL: URL, to destination: URL) throws {
        let data = try Data(contentsOf: zipURL, options: .mappedIfSafe)
        try extract(data: data, to: destination)
    }

    static func extract(data: Data, to destination: URL) throws {
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            try extract(bytes: bytes, to: destination)
        }
    }

    private static func extract(bytes: UnsafeRawBufferPointer, to destination: URL) throws {
        let n = bytes.count
        guard n >= 22, let base = bytes.baseAddress else { throw ZipError.invalidArchive }

        func u16(_ o: Int) -> Int { Int(bytes[o]) | (Int(bytes[o + 1]) << 8) }
        func u32(_ o: Int) -> Int { u16(o) | (u16(o + 2) << 16) }

        // 查找中央目录结束标记
        var eocd = -1
        var i = n - 22
        let lowest = max(0, n - 22 - 65_535)
        while i >= lowest {
            if bytes[i] == 0x50 && bytes[i + 1] == 0x4B && bytes[i + 2] == 0x05 && bytes[i + 3] == 0x06 {
                eocd = i
                break
            }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.invalidArchive }

        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        for _ in 0..<count {
            guard p + 46 <= n, u32(p) == 0x02014B50 else { throw ZipError.corrupted }
            let flags = u16(p + 8)
            let method = u16(p + 10)
            let compSize = u32(p + 20)
            let uncompSize = u32(p + 24)
            let nameLen = u16(p + 28)
            let extraLen = u16(p + 30)
            let commentLen = u16(p + 32)
            let localOffset = u32(p + 42)
            guard p + 46 + nameLen <= n else { throw ZipError.corrupted }
            let nameData = Data(bytes: base + p + 46, count: nameLen)
            p += 46 + nameLen + extraLen + commentLen

            let name = decodeName(nameData, utf8Flag: flags & 0x800 != 0).replacingOccurrences(of: "\\", with: "/")
            let components = name.split(separator: "/").map(String.init)
            if name.hasSuffix("/") || components.isEmpty { continue }
            if components.contains("..") || components.first == "__MACOSX" || components.last?.hasPrefix("._") == true { continue }
            if components.last == ".DS_Store" { continue }

            guard localOffset + 30 <= n, u32(localOffset) == 0x04034B50 else { throw ZipError.corrupted }
            let lNameLen = u16(localOffset + 26)
            let lExtraLen = u16(localOffset + 28)
            let start = localOffset + 30 + lNameLen + lExtraLen
            guard start + compSize <= n else { throw ZipError.corrupted }

            let fileData: Data
            switch method {
            case 0:
                fileData = Data(bytes: base + start, count: compSize)
            case 8:
                fileData = try inflate(base + start, count: compSize, expected: uncompSize)
            default:
                throw ZipError.unsupportedMethod(method)
            }

            var target = destination
            for c in components { target.appendPathComponent(c) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fileData.write(to: target, options: .atomic)
        }
    }

    private static func inflate(_ src: UnsafeRawPointer, count: Int, expected: Int) throws -> Data {
        if expected == 0 { return Data() }
        guard count > 0 else { throw ZipError.corrupted }
        var out = Data(count: expected)
        let written: Int = out.withUnsafeMutableBytes { (d: UnsafeMutableRawBufferPointer) -> Int in
            compression_decode_buffer(d.bindMemory(to: UInt8.self).baseAddress!, expected,
                                      src.assumingMemoryBound(to: UInt8.self), count, nil, COMPRESSION_ZLIB)
        }
        guard written == expected else { throw ZipError.corrupted }
        return out
    }

    private static func decodeName(_ data: Data, utf8Flag: Bool) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gb)) { return s }
        return String(decoding: data, as: UTF8.self)
    }
}

/// 逐个文件写入的 ZIP 打包器（内存中只保留当前文件）
final class ZipWriter {
    private let handle: FileHandle
    private var offset = 0
    private var central = Data()
    private var count = 0

    init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)
    }

    func add(_ name: String, data: Data) throws {
        let nameBytes = Data(name.precomposedStringWithCanonicalMapping.utf8)
        let crc = ZipWriter.crc32(data)
        var method = 0
        var body = data
        if let d = ZipWriter.deflate(data), d.count < data.count {
            method = 8
            body = d
        }
        guard count < 65_535, data.count < 0xFFFF_FFFF, offset + body.count + nameBytes.count + 30 < 0xFFFF_FFFF else {
            throw MiniZip.ZipError.tooLarge
        }

        // 版本、UTF-8 标记、压缩方式、时间、CRC、大小（本地头与中央目录相同的部分）
        var common = Data()
        common.le16(20); common.le16(0x800); common.le16(method)
        common.le16(0); common.le16(0x21)
        common.le32(Int(crc)); common.le32(body.count); common.le32(data.count)
        common.le16(nameBytes.count); common.le16(0)

        var local = Data()
        local.le32(0x04034B50)
        local.append(common)
        local.append(nameBytes)
        handle.write(local)
        handle.write(body)

        central.le32(0x02014B50)
        central.le16(20)
        central.append(common)
        central.le16(0); central.le16(0); central.le16(0); central.le32(0)
        central.le32(offset)
        central.append(nameBytes)

        offset += local.count + body.count
        count += 1
    }

    func finish() {
        var end = Data()
        end.le32(0x06054B50)
        end.le16(0); end.le16(0)
        end.le16(count); end.le16(count)
        end.le32(central.count); end.le32(offset)
        end.le16(0)
        handle.write(central)
        handle.write(end)
        handle.closeFile()
    }

    private static func deflate(_ data: Data) -> Data? {
        guard data.count > 64 else { return nil }
        var out = Data(count: data.count)
        let written: Int = out.withUnsafeMutableBytes { (d: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (s: UnsafeRawBufferPointer) -> Int in
                compression_encode_buffer(d.bindMemory(to: UInt8.self).baseAddress!, data.count,
                                          s.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written > 0 ? out.prefix(written) : nil
    }

    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        let table = crcTable
        data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            for x in b { c = table[Int((c ^ UInt32(x)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func le16(_ v: Int) {
        append(UInt8(v & 0xFF))
        append(UInt8((v >> 8) & 0xFF))
    }

    mutating func le32(_ v: Int) {
        le16(v & 0xFFFF)
        le16((v >> 16) & 0xFFFF)
    }
}
