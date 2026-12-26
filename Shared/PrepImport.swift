import Foundation

struct PrepImport {
    let name: String
    let ext: String
    let data: Data
    var local: Bool { ["txt", "md", "markdown"].contains(ext) }

    static func read(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard ["txt","md","markdown","doc","docx","ppt","pptx","pdf","png","jpg","jpeg","bmp","gif","webp","tif","tiff"].contains(ext) else {
            throw AIError.http(0, "不支持该格式，照片请导出为 JPG 或 PNG")
        }
        let limit = 20 * 1024 * 1024
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let bytes = try handle.read(upToCount: 65536), !bytes.isEmpty {
            guard data.count + bytes.count <= limit else { throw AIError.http(0, "文件超过 20 MB，请拆分后添加") }
            data.append(bytes)
        }
        guard !data.isEmpty else { throw AIError.http(0, "空文件") }
        return Self(name: url.lastPathComponent, ext: ext, data: data)
    }

    static func source(_ name: String, _ raw: String) throws -> StudySource {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIError.http(0, "没有可用文字，请检查文件") }
        guard text.count <= 120000 else { throw AIError.http(0, "超过 12 万字，请拆分资料") }
        return StudySource(name: name, text: text)
    }

    func plain() throws -> StudySource {
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        let utf16 = data.starts(with: [255,254]) || data.starts(with: [254,255])
        guard let raw = String(data: data, encoding: utf16 ? .utf16 : .utf8) ?? String(data: data, encoding: .init(rawValue: gb)),
              !raw.contains("\0") else { throw AIError.http(0, "请将文本另存为 UTF-8") }
        return try Self.source(name, raw)
    }

    static func parse(_ data: Data) throws -> String {
        struct Document: Decodable {
            struct Page: Decodable {
                let text: String
                let finish_reason: String
            }
            let pages: [Page]
        }
        let pages = try JSONDecoder().decode(Document.self, from: data).pages
        guard !pages.isEmpty, pages.allSatisfy({ $0.finish_reason == "stop" }) else {
            throw AIError.http(0, "识别不完整，请将文件拆分后重试")
        }
        return pages.map(\.text).joined(separator: "\n")
            .replacingOccurrences(of: "(?s)<｜box｜>.*?<｜/box｜>|<｜/?ref｜>", with: "", options: .regularExpression)
    }

    func recognize(key: String, done: @escaping (Result<StudySource, Error>) -> Void) -> URLSessionDataTask {
        let boundary = UUID().uuidString
        var request = URLRequest(url: URL(string: "https://api.deepseek.com/v1/tools/ocr")!)
        request.timeoutInterval = 195
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"purpose\"\r\n\r\ntext_recognition\r\n".utf8)
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"material.\(ext)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            let result = Result<StudySource, Error> {
                if let error { throw error }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200, let data else { throw AIError.http(status, "DeepSeek 识别失败，请检查 Key、余额或文件格式") }
                return try Self.source(name, Self.parse(data))
            }
            DispatchQueue.main.async { done(result) }
        }
        task.resume()
        return task
    }
}
