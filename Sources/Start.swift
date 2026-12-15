import Cocoa

@main
struct Entry {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    #if INTEGRATION
      let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(
        "integration")
    #else
      if let id = Bundle.main.bundleIdentifier,
        let previous = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(
          where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })
      {
        previous.activate(options: [])
        return
      }
      let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
        0
      ].appendingPathComponent("com.evvn.Daymark", isDirectory: true)
    #endif
    let disk = Disk(path: folder)
    do {
      let board = try disk.load()
      let d = DaymarkApp(disk, board)
      app.delegate = d
      withExtendedLifetime(d) { app.run() }
    } catch {
      app.activate(ignoringOtherApps: true)
      let alert = NSAlert()
      alert.messageText = "无法读取今日进度"
      alert.informativeText = "原始数据仍在，未被覆盖。\n" + error.localizedDescription
      alert.addButton(withTitle: "打开数据文件夹")
      alert.addButton(withTitle: "退出")
      if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(folder) }
    }
  }
}
