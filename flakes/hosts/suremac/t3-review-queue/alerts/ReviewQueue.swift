import AppKit
import UserNotifications

// A click must only navigate to a local T3 thread. No review action is taken.
final class ReviewQueue: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let center = UNUserNotificationCenter.current()
    func applicationWillFinishLaunching(_ notification: Notification) {
        center.delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        // Notification Center launches the app without arguments on a click.
        guard args.count > 1, !args[1].hasPrefix("-psn") else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) }
            return
        }
        let id = args[1]
        guard id == "--authorize" || valid(id) else { exit(2) }
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            guard granted else { fputs("Review alerts unavailable\n", stderr); exit(1) }
            if id == "--authorize" { exit(0) }
            let note = UNMutableNotificationContent()
            note.title = args.contains("--test") ? "Test · Review decision" : "Review decision needed"
            note.body = "Click to open the review in T3 Code."
            note.sound = .default
            let request = UNNotificationRequest(identifier: id, content: note, trigger: nil)
            self.center.add(request) { error in
                if let error { fputs("\(error)\n", stderr); exit(1) }
                exit(0)
            }
        }
    }

    private func valid(_ id: String) -> Bool {
        id.wholeMatch(of: /workflow:[a-f0-9]{64}|mcp:launch:[a-f0-9]{64}|(?:mcp:)?[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}/) != nil
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let id = response.notification.request.identifier
        DispatchQueue.main.async {
            guard response.actionIdentifier == UNNotificationDefaultActionIdentifier, self.valid(id),
                  let env = try? String(contentsOf: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3/userdata/environment-id"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
                  UUID(uuidString: env) != nil,
                  let url = URL(string: "t3code://threads/\(env)/\(id)") else { done(); exit(1) }
            let opened = NSWorkspace.shared.open(url)
            done()
            exit(opened ? 0 : 1)
        }
    }
}

let app = NSApplication.shared
let delegate = ReviewQueue()
app.delegate = delegate
app.run()
