import Foundation
import Compression

/// 轻量 ZIP 解压（支持存储 / Deflate，兼容 UTF-8 与 GBK 文件名）
enum MiniZip {

    enum ZipError: LocalizedError {
        case invalidArchive
        case corrupted
        case unsupportedMethod(Int)

        var errorDescription: String? {
            switch self {
            case .invalidArchive: return "不是有效的 ZIP 压缩包"
            case .corrupted: return "压缩包已损坏"
            case .unsupportedMethod(let m): return "不支持的压缩方式（\(m)），请使用标准 ZIP 压缩"
            }
        }
    }

    static func extract(zipURL: URL, to destination: URL) throws {
        let data = try Data(contentsOf: zipURL, options: .mappedIfSafe)
        try extract(data: data, to: destination)
    }

    static func extract(data: Data, to destination: URL) throws {
        let bytes = [UInt8](data)
        let n = bytes.count
        guard n >= 22 else { throw ZipError.invalidArchive }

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
            let nameData = Data(bytes[(p + 46)..<(p + 46 + nameLen)])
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
                fileData = Data(bytes[start..<(start + compSize)])
            case 8:
                fileData = try inflate(Array(bytes[start..<(start + compSize)]), expected: uncompSize)
            default:
                throw ZipError.unsupportedMethod(method)
            }

            var target = destination
            for c in components { target.appendPathComponent(c) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fileData.write(to: target, options: .atomic)
        }
    }

    private static func inflate(_ src: [UInt8], expected: Int) throws -> Data {
        if expected == 0 { return Data() }
        guard !src.isEmpty else { throw ZipError.corrupted }
        var out = [UInt8](repeating: 0, count: expected)
        let written: Int = src.withUnsafeBufferPointer { s -> Int in
            out.withUnsafeMutableBufferPointer { d -> Int in
                compression_decode_buffer(d.baseAddress!, expected, s.baseAddress!, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expected else { throw ZipError.corrupted }
        return Data(out)
    }

    private static func decodeName(_ data: Data, utf8Flag: Bool) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gb)) { return s }
        return String(decoding: data, as: UTF8.self)
    }
}
