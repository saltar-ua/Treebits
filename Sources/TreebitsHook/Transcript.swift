// TreebitsHook — розбір транскрипту Claude Code: питання, токени, назва

import Foundation
import Darwin

// MARK: - Розбір транскрипту: чи закінчив Claude відповідь питанням?

func trailingQuestion(_ transcriptPath: String?) -> String? {
    guard let path = transcriptPath, let fh = FileHandle(forReadingAtPath: path) else { return nil }
    defer { try? fh.close() }
    let end = fh.seekToEndOfFile()
    let chunk: UInt64 = 512 * 1024
    fh.seek(toFileOffset: end > chunk ? end - chunk : 0)
    let data = fh.readDataToEndOfFile()
    guard let text = String(data: data, encoding: .utf8) else { return nil }

    for line in text.split(separator: "\n").reversed() {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else { continue }
        if (obj["isSidechain"] as? Bool) == true { continue }           // повідомлення саб-агентів
        guard (obj["type"] as? String) == "assistant",
              let msg = obj["message"] as? [String: Any],
              let content = msg["content"] as? [[String: Any]] else { continue }
        let texts = content.compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }
        let full = texts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if full.isEmpty { continue }                                   // лише tool_use — шукаємо далі
        let paragraphs = full.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let last = paragraphs.last ?? full
        let stripped = last.trimmingCharacters(in: CharacterSet(charactersIn: " *_`)»\"'\n"))
        if stripped.hasSuffix("?") || stripped.hasSuffix("？") {
            return String(last.prefix(300))
        }
        return nil
    }
    return nil
}

func askQuestionText(_ toolInput: Any?) -> String? {
    guard let input = toolInput as? [String: Any] else { return nil }
    if let qs = input["questions"] as? [[String: Any]], let q = qs.first?["question"] as? String { return q }
    return input["question"] as? String
}

// MARK: - Токени та назва сесії з транскрипту

/// Інкрементально (з місця, де зупинились минулого разу) рахує токени виводу і поточний розмір контексту.
func updateUsage(_ s: inout [String: Any]) {
    guard let path = s["transcript_path"] as? String, let fh = FileHandle(forReadingAtPath: path) else { return }
    defer { try? fh.close() }
    let size = fh.seekToEndOfFile()
    var offset = UInt64((s["usage_offset"] as? Int) ?? 0)
    if (s["usage_path"] as? String) != path || offset > size {
        offset = 0
        s["tokens_out"] = 0; s["usage_last_id"] = nil; s["usage_last_out"] = 0; s["context_tokens"] = 0
    }
    let cap: UInt64 = 32 * 1024 * 1024
    if size - offset > cap { offset = size - cap }          // дуже великий транскрипт — лише хвіст
    fh.seek(toFileOffset: offset)
    let data = fh.readDataToEndOfFile()
    guard let lastNL = data.lastIndex(of: 0x0A) else { return }
    let complete = data[data.startIndex...lastNL]

    var out = (s["tokens_out"] as? Int) ?? 0
    var lastId = s["usage_last_id"] as? String
    var lastOut = (s["usage_last_out"] as? Int) ?? 0
    var context = (s["context_tokens"] as? Int) ?? 0
    var model = s["model"] as? String

    for line in complete.split(separator: 0x0A) {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
              (obj["type"] as? String) == "assistant",
              let msg = obj["message"] as? [String: Any],
              let usage = msg["usage"] as? [String: Any] else { continue }
        let o = usage["output_tokens"] as? Int ?? 0
        let id = msg["id"] as? String
        if let id = id, id == lastId { out += o - lastOut } else { out += o }   // стрімінг пише одне повідомлення кількома рядками
        lastId = id
        lastOut = o
        if (obj["isSidechain"] as? Bool) != true {
            context = (usage["input_tokens"] as? Int ?? 0)
                + (usage["cache_read_input_tokens"] as? Int ?? 0)
                + (usage["cache_creation_input_tokens"] as? Int ?? 0)
            if let m = msg["model"] as? String, !m.hasPrefix("<") { model = m }
        }
    }
    s["usage_path"] = path
    s["usage_offset"] = Int(offset) + complete.count
    s["tokens_out"] = max(0, out)
    s["usage_last_id"] = lastId
    s["usage_last_out"] = lastOut
    s["context_tokens"] = context
    s["model"] = model
}

/// Назва сесії: /rename (custom-title) або автоматичний summary Claude Code, якщо вони є.
func sessionTitle(_ path: String?) -> String? {
    guard let p = path, let fh = FileHandle(forReadingAtPath: p) else { return nil }
    defer { try? fh.close() }
    let size = fh.seekToEndOfFile()
    let chunk: UInt64 = 256 * 1024
    var blobs: [Data] = []
    fh.seek(toFileOffset: 0)
    blobs.append(fh.readData(ofLength: Int(min(size, chunk))))
    if size > chunk {
        fh.seek(toFileOffset: max(chunk, size - chunk))
        blobs.append(fh.readDataToEndOfFile())
    }
    var summary: String?
    var custom: String?
    for blob in blobs {
        guard let text = String(data: blob, encoding: .utf8) else { continue }
        for line in text.split(separator: "\n") where line.contains("\"summary\"") || line.contains("custom-title") {
            guard let obj = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else { continue }
            if (obj["type"] as? String) == "custom-title", let t = obj["customTitle"] as? String { custom = t }
            if (obj["type"] as? String) == "summary", let t = obj["summary"] as? String { summary = t }
        }
    }
    return custom ?? summary
}
