import Foundation

/// A short record of what the app did, kept on the iPhone, to know afterwards why something went wrong on a trip. It
/// never says where: no places, no addresses, no positions.
enum Diagnostics {
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("diagnostics.log")
    private static let queue = DispatchQueue(label: "diagnostics", qos: .utility)
    private static let clock: DateFormatter = {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "MM-dd HH:mm:ss"
        return clock
    }()

    static func start() {
        queue.async {
            // A fresh file once it gets long.
            if let size = try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int, size > 400_000 {
                try? FileManager.default.removeItem(at: file)
            }
        }
        log("START version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "?")")
    }

    static func log(_ text: String) {
        let now = Date()
        queue.async {
            let line = Data("\(clock.string(from: now)) \(text)\n".utf8)
            if let handle = try? FileHandle(forWritingTo: file) {
                handle.seekToEndOfFile()
                handle.write(line)
                try? handle.close()
            } else {
                try? line.write(to: file)
            }
        }
    }
}
