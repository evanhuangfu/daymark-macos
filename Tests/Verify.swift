import Cocoa
import SwiftUI

@main
struct Verify {
  @MainActor static func main() throws {
    let _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let area = CGRect(x: 0, y: 80, width: 1470, height: 843)
    let inUse = [CGRect(x: 8, y: 555, width: 360, height: 360)]
    var board = Board()
    let frames = Grid.arrange(
      sizes: board.keys.map { board.size($0) }, area: area, occupied: inUse, horizontal: false)
    precondition(frames[0] == CGRect(x: 376, y: 743, width: 344, height: 164))
    precondition(frames[1].maxY == frames[0].minY - 16)
    for screen in [
      CGRect(x: 0, y: 0, width: 800, height: 560), area,
      CGRect(x: -1200, y: 50, width: 1200, height: 900),
      CGRect(x: 0, y: 0, width: 2560, height: 1380),
    ] {
      for h in [false, true] {
        for count in 1...6 {
          board.tasks = (0..<count).map { _ in TaskItem() }
          let boxes = Grid.arrange(
            sizes: board.keys.map { board.size($0) }, area: screen, occupied: [], horizontal: h)
          precondition(!boxes[0].intersects(boxes[1]) && boxes.allSatisfy { screen.contains($0) })
          let p = Placement(boxes[0], on: screen, display: 1)
          precondition(p.rect(on: screen, size: boxes[0].size) == boxes[0])
        }
      }
    }
    print("48 layout combinations + measured system widget placement OK")
    for s in ["-1", "01x", "1,2", "01.2.5", "2E3", "1.00001", "1000000000000", "nan", " ", "+3"] {
      precondition(Numeric.read(s) == nil, s)
    }
    precondition(Numeric.read("３，５００．５０") == 3500.5)
    var g = Goal(name: "a", current: 8, target: 30, unit: "篇")
    precondition(g.percent == "26.7%" && g.fraction > 0.266 && g.fraction < 0.267)
    g.current = 30
    precondition(g.percent == "100%" && g.reached)
    g.change(true)
    precondition(g.percent == "103.3%" && g.fraction == 1)
    g.current = 0
    g.change(false)
    precondition(g.current == 0)
    g.step = Decimal(string: "0.1")!
    for _ in 0..<10 { g.change(true) }
    precondition(g.current == 1)
    g.current = 99.99
    g.target = 100
    precondition(g.percent == "99.9%")
    let model = BoardState(Board())
    let time = ISO8601DateFormatter().date(from: "2026-12-15T15:59:59Z")!
    let tz = TimeZone(identifier: "Asia/Shanghai")!
    precondition(localDay(time, zone: tz) != localDay(time.addingTimeInterval(1), zone: tz))
    var item = TaskItem(name: "阅读")
    item.toggle("today")
    precondition(item.doneOn == "today")
    item.toggle("today")
    precondition(item.doneOn.isEmpty)
    item.toggle("today")
    item.toggle("tomorrow")
    precondition(item.doneOn == "tomorrow")
    let db = Disk(path: base.appendingPathComponent("test-database"))
    board = Board()
    board.goals = [g]
    board.tasks[0] = item
    try db.save(board)
    let result = try db.load()
    precondition(board == result)
    print("number parsing, boundaries, exact increments, midnight, toggle and storage OK")
    let a = GlassPanel(
      contentRect: frames[0], styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    a.isOpaque = false
    a.backgroundColor = .clear
    a.hasShadow = false
    a.hidesOnDeactivate = false
    a.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 3)
    a.isReleasedWhenClosed = false
    func snap<V: View>(_ name: String, _ view: V, _ size: CGSize) throws {
      let host = FrontView(rootView: view)
      host.sizingOptions = []
      a.setContentSize(size)
      a.contentView = host
      a.orderFrontRegardless()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.09))
      host.layoutSubtreeIfNeeded()
      host.displayIfNeeded()
      precondition(host.bounds.size == size, "\(host.bounds.size) vs \(size)")
      let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(
        to: base.appendingPathComponent(name + ".png"))
      a.orderOut(nil)
    }
    func pair(_ name: String) throws {
      for id in model.board.keys {
        try snap(
          name + (id == Board.daily ? "-list" : "-goal"), CardView(model: model, key: id),
          model.board.size(id))
      }
    }
    model.board.theme = "dark"
    try pair("empty")
    model.board.tasks = ["阅读 30 分钟", "写一篇文章", "跑步 5 公里"].map { TaskItem(name: $0) }
    model.board.tasks[0].toggle(model.day)
    model.board.goals[0] = Goal(name: "本季度写作", current: 18, target: 30, unit: "篇")
    try pair("sample")
    model.board.theme = "light"
    model.board.color = "blue"
    model.board.goals[0].current = 32
    for i in 1...2 { model.board.tasks[i].toggle(model.day) }
    try pair("light")
    model.board.tasks[0].name = String(repeating: "测试长文本", count: 12)
    model.board.goals[0] = Goal(
      name: String(repeating: "超长的目标", count: 10), current: 15_876_251, target: 50_000_000,
      unit: "元")
    try pair("long")
    model.board.tasks = ["阅读 30 分钟", "写一篇文章", "跑步 5 公里"].map { TaskItem(name: $0) }
    model.board.tasks[0].toggle(model.day)
    model.board.goals[0] = Goal(name: "本季度写作", current: 18, target: 30, unit: "篇")
    model.board.theme = "dark"
    model.board.color = "mint"
    let stack = VStack(spacing: 16) {
      CardView(model: model, key: Board.daily)
      CardView(model: model, key: model.board.goals[0].key)
    }
    try snap("example", stack, CGSize(width: 344, height: 344))
    model.tick(time)
    model.board.tasks[0].doneOn = model.day
    let yesterday = model.board
    model.tick(time.addingTimeInterval(86400))
    precondition(model.board.complete(model.day) == 0 && model.board == yesterday)
    print("PASS rollover preserves task names, order, goals and positions")
    print("Rendered all real NSPanel views")
  }
}
