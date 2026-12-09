// TreebitsHook — процеси: PID сесії й tty

import Foundation
import Darwin

// MARK: - Процеси (щоб знати PID сесії claude і її tty)

func procInfo(_ pid: pid_t) -> (ppid: pid_t, name: String, tdev: dev_t)? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let name = withUnsafeBytes(of: &info.kp_proc.p_comm) { raw -> String in
        String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
    return (info.kp_eproc.e_ppid, name, info.kp_eproc.e_tdev)
}

func ttyPath(_ dev: dev_t) -> String? {
    if dev == -1 || dev == 0 { return nil }
    guard let c = devname(dev, mode_t(S_IFCHR)) else { return nil }
    let name = String(cString: c)
    if name.isEmpty || name == "??" { return nil }
    return "/dev/" + name
}

/// Хук запускається як claude → sh -c → treebits-hook. Перший предок, що не є шелом, — це claude.
func findClaude() -> (pid: pid_t, tty: String?) {
    let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "env"]
    var pid = getppid()
    for _ in 0..<6 {
        guard pid > 1, let p = procInfo(pid) else { break }
        if !shells.contains(p.name) { return (pid, ttyPath(p.tdev)) }
        pid = p.ppid
    }
    return (0, procInfo(getppid()).flatMap { ttyPath($0.tdev) })
}
