// TreebitsHook — файли стану сесій і блокування

import Foundation
import Darwin

// MARK: - Файли стану

func load(_ url: URL) -> [String: Any]? {
    guard let d = try? Data(contentsOf: url) else { return nil }
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
}

func save(_ dict: [String: Any], to url: URL) {
    guard let d = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted]) else { return }
    try? d.write(to: url, options: .atomic)
}

func withLock(_ body: () -> Void) {
    let fd = open(baseDir.appendingPathComponent(".lock").path, O_CREAT | O_RDWR, 0o644)
    if fd >= 0 { flock(fd, LOCK_EX) }
    body()
    if fd >= 0 { flock(fd, LOCK_UN); close(fd) }
}
