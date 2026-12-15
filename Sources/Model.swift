import CoreGraphics
import Foundation

func localDay(_ date: Date = Date(), zone: TimeZone = .autoupdatingCurrent) -> String {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = zone
  let parts = calendar.dateComponents([.year, .month, .day], from: date)
  return "\(parts.year!)-\(parts.month!)-\(parts.day!)"
}

func trim(_ value: String) -> String {
  value.trimmingCharacters(in: .whitespacesAndNewlines)
}

struct TaskItem: Codable, Equatable, Identifiable {
  var id = UUID()
  var name = ""
  var doneOn = ""
  mutating func toggle(_ day: String) {
    if !name.isEmpty { doneOn = doneOn == day ? "" : day }
  }
  mutating func rename(_ newName: String) {
    if name != trim(newName) {
      name = trim(newName)
      doneOn = ""
    }
  }
}

enum Numeric {
  static let limit: Decimal = 999_999_999_999
  static func read(_ value: String) -> Decimal? {
    let s = trim(value).applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? trim(value)
    guard
      s.range(
        of: #"^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,4})?$"#, options: .regularExpression)
        != nil,
      let v = Decimal(
        string: s.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")
      ),
      v >= 0, v <= limit
    else { return nil }
    return v
  }
  static func string(_ n: Decimal) -> String { NSDecimalNumber(decimal: n).stringValue }
  static let formatter: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.numberStyle = .decimal
    f.maximumFractionDigits = 4
    f.usesGroupingSeparator = true
    return f
  }()
  static func shown(_ n: Decimal) -> String {
    formatter.string(from: NSDecimalNumber(decimal: n)) ?? string(n)
  }
}

struct Goal: Codable, Equatable, Identifiable {
  var id = UUID()
  var name = ""
  var current: Decimal = 0
  var target: Decimal = 0
  var unit = ""
  var step: Decimal = 1
  var key: String { id.uuidString }
  var valid: Bool { !name.isEmpty && target > 0 }
  var reached: Bool { valid && current >= target }
  var fraction: CGFloat {
    guard valid else { return 0 }
    return min(1, max(0, CGFloat(NSDecimalNumber(decimal: current / target).doubleValue)))
  }
  var percent: String {
    if !valid { return "—" }
    if current == 0 { return "0%" }
    var value = current * 100 / target
    if value < 0.1 { return "<0.1%" }
    if value < 100 && value >= 99.95 { return "99.9%" }
    var rounded = Decimal()
    NSDecimalRound(&rounded, &value, value >= 1000 ? 0 : 1, .plain)
    return Numeric.shown(rounded) + "%"
  }
  mutating func change(_ increment: Bool) {
    current = min(Numeric.limit, max(0, current + (increment ? step : -step)))
  }
}

struct Placement: Codable, Equatable {
  var display: UInt32
  var left: CGFloat
  var top: CGFloat
  init(_ frame: CGRect, on screen: CGRect, display: UInt32) {
    self.display = display
    left = frame.minX - screen.minX
    top = screen.maxY - frame.maxY
  }
  func rect(on screen: CGRect, size: CGSize) -> CGRect {
    Grid.fit(
      CGRect(
        x: screen.minX + left, y: screen.maxY - top - size.height, width: size.width,
        height: size.height), in: screen)
  }
}

struct Board: Codable, Equatable {
  static let daily = "daily"
  var tasks = (1...3).map { _ in TaskItem() }
  var goals = [Goal()]
  var positions: [String: Placement] = [:]
  var hidden = Set<String>()
  var theme = "auto"
  var color = "mint"
  var horizontal = false
  var keys: [String] { [Self.daily] + goals.map(\.key) }
  var visible: [String] { keys.filter { !hidden.contains($0) } }
  func size(_ key: String) -> CGSize {
    CGSize(width: 344, height: key == Self.daily ? 62 + CGFloat(tasks.count) * 34 : 164)
  }
  func title(_ key: String) -> String {
    if key == Self.daily { return tasks.count == 3 ? "今日三件事" : "每日清单" }
    let n = goals.first(where: { $0.key == key })?.name ?? ""
    return n.isEmpty ? "阶段目标" : n
  }
  func complete(_ day: String) -> Int {
    tasks.filter { !$0.name.isEmpty && $0.doneOn == day }.count
  }
}

enum Grid {
  static func fit(_ frame: CGRect, in rect: CGRect) -> CGRect {
    CGRect(
      x: max(rect.minX, min(frame.minX, rect.maxX - frame.width)).rounded(),
      y: max(rect.minY, min(frame.minY, rect.maxY - frame.height)).rounded(),
      width: frame.width, height: frame.height)
  }
  static func arrange(sizes: [CGSize], area: CGRect, occupied: [CGRect], horizontal: Bool)
    -> [CGRect]
  {
    var taken = occupied
    var frames = [CGRect]()
    let w = area.width
    let h = area.height
    var slots: [CGPoint] = []
    for y in stride(from: CGFloat(16), through: h, by: 180) {
      for x in stride(from: CGFloat(16), through: w, by: 180) {
        slots.append(CGPoint(x: area.minX + x, y: area.maxY - y))
      }
    }
    let valid: (CGRect) -> Bool = { r in
      area.contains(r) && !taken.contains(where: { $0.intersects(r.insetBy(dx: -6, dy: -6)) })
    }
    func box(_ p: CGPoint, _ s: CGSize) -> CGRect {
      CGRect(x: p.x, y: p.y - s.height, width: s.width, height: s.height)
    }
    // Prefer a single contiguous stack, starting beside the system widgets.
    for start in slots {
      var p = start
      let proposed = sizes.map { size -> CGRect in
        let frame = box(p, size)
        if horizontal { p.x += size.width + 16 } else { p.y -= max(180, size.height + 16) }
        return frame
      }
      if proposed.allSatisfy(valid) { return proposed }
    }
    if horizontal {
      slots.sort { $0.y == $1.y ? $0.x < $1.x : $0.y > $1.y }
    } else {
      slots.sort { $0.x == $1.x ? $0.y > $1.y : $0.x < $1.x }
    }
    for size in sizes {
      var r = slots.map { box($0, size) }.first(where: valid)
      if r == nil {
        outer: for y in stride(from: area.maxY - 8, through: area.minY, by: -12) {
          for x in stride(from: area.minX + 8, through: area.maxX, by: 12) {
            let f = box(.init(x: x, y: y), size)
            if valid(f) {
              r = f
              break outer
            }
          }
        }
      }
      let picked =
        r
        ?? fit(
          box(
            CGPoint(
              x: area.minX + 16 + CGFloat(frames.count) * 24,
              y: area.maxY - 16 - CGFloat(frames.count) * 34), size), in: area)
      frames.append(picked)
      taken.append(picked)
    }
    return frames
  }
}

struct Disk {
  let path: URL
  var file: URL { path.appendingPathComponent("board.json") }
  var backup: URL { path.appendingPathComponent("previous.json") }
  func load() throws -> Board {
    if !FileManager.default.fileExists(atPath: file.path) { return Board() }
    let b = try JSONDecoder().decode(Board.self, from: Data(contentsOf: file))
    guard (1...6).contains(b.tasks.count), !b.goals.isEmpty, Set(b.keys).count == b.keys.count
    else { throw CocoaError(.fileReadCorruptFile) }
    return b
  }
  func save(_ board: Board) throws {
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(board)
    if FileManager.default.fileExists(atPath: file.path) {
      let old = try Data(contentsOf: file)
      if old == data { return }
      try old.write(to: backup, options: .atomic)
    }
    try data.write(to: file, options: .atomic)
  }
}
