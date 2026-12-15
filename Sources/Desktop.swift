import Cocoa
import ServiceManagement
import SwiftUI

extension NSScreen {
  var identifier: UInt32 {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
      ?? CGMainDisplayID()
  }
}

@MainActor
final class DaymarkApp: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
  let disk: Disk
  let model: BoardState
  var panels = [String: GlassPanel]()
  var editor: NSWindow?
  var editKey: String?
  var status: NSStatusItem?
  var clock: Timer?
  var history = [Board]()
  let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
  init(_ disk: Disk, _ board: Board) {
    self.disk = disk
    self.model = BoardState(board)
    super.init()
    model.act = { [weak self] in self?.perform($0) }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    prepareMenu()
    place()
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(screensChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    for n in [
      NSNotification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange,
    ] {
      center.addObserver(self, selector: #selector(timeChanged), name: n, object: nil)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(timeChanged), name: NSWorkspace.didWakeNotification, object: nil)
    timeChanged()
    #if INTEGRATION
      Timer.scheduledTimer(
        timeInterval: 0.4, target: self, selector: #selector(testSession), userInfo: nil,
        repeats: false)
    #endif
  }
  @objc func timeChanged() {
    model.tick()
    clock?.invalidate()
    let tomorrow =
      Calendar.autoupdatingCurrent.dateInterval(of: .day, for: Date())?.end
      ?? Date().addingTimeInterval(60)
    let timer = Timer(
      fireAt: tomorrow.addingTimeInterval(0.05), interval: 0, target: self,
      selector: #selector(timeChanged), userInfo: nil, repeats: false)
    RunLoop.main.add(timer, forMode: .common)
    clock = timer
  }
  @objc func screensChanged() { place() }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if model.board.visible.isEmpty { editBoard { $0.hidden.removeAll() } }
    if let editor {
      NSApp.activate(ignoringOtherApps: true)
      editor.makeKeyAndOrderFront(nil)
    } else {
      reveal()
    }
    return false
  }
  func makePanel(_ key: String, frame: CGRect) -> GlassPanel {
    let p = GlassPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    p.title = model.board.title(key)
    p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.hidesOnDeactivate = false
    p.isFloatingPanel = false
    p.level = NSWindow.Level(rawValue: desktopLevel + 3)
    p.isRestorable = false
    p.isReleasedWhenClosed = false
    p.isExcludedFromWindowsMenu = true
    p.isMovable = true
    p.isMovableByWindowBackground = false
    p.animationBehavior = .none
    let host = FrontView(rootView: CardView(model: model, key: key))
    host.sizingOptions = []
    p.contentView = host
    p.dragged = { [weak self] in self?.moved(key) }
    p.context = { [weak self] in self?.perform(.menu(key)) }
    return p
  }
  func systemWidgets() -> [CGRect] {
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    let info =
      CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return info.compactMap { w -> CGRect? in
      guard let level = w["kCGWindowLayer"] as? Int, level == desktopLevel + 2,
        let b = w["kCGWindowBounds"] as? [String: CGFloat],
        let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
        width > 60, height > 60, width < 1200, height < 1200
      else { return nil }
      return CGRect(x: x, y: top - y - height, width: width, height: height)
    }
  }
  func auto(_ board: inout Board, on screen: NSScreen, keys: [String], extra: [CGRect] = []) {
    let area = screen.visibleFrame
    let frames = Grid.arrange(
      sizes: keys.map { board.size($0) }, area: area, occupied: systemWidgets() + extra,
      horizontal: board.horizontal)
    for (key, f) in zip(keys, frames) {
      board.positions[key] = Placement(f, on: area, display: screen.identifier)
    }
  }
  func place() {
    guard let main = NSScreen.screens.first else { return }
    var b = model.board
    let keys = b.visible
    let detached = panels.keys.filter { !keys.contains($0) }
    for key in detached { panels.removeValue(forKey: key)?.orderOut(nil) }
    let missing = keys.filter { key in
      !NSScreen.screens.contains(where: { $0.identifier == b.positions[key]?.display })
    }
    if !missing.isEmpty {
      let occupied = keys.compactMap { key -> CGRect? in
        guard let p = b.positions[key], p.display == main.identifier else { return nil }
        return p.rect(on: main.visibleFrame, size: b.size(key))
      }
      auto(&b, on: main, keys: missing, extra: occupied)
    }
    if b.positions != model.board.positions {
      do {
        try disk.save(b)
        model.board = b
      } catch { warn(error) }
    }
    for key in keys {
      guard let pos = b.positions[key] else { continue }
      let monitor = NSScreen.screens.first(where: { $0.identifier == pos.display }) ?? main
      let frame = pos.rect(on: monitor.visibleFrame, size: b.size(key))
      let p = panels[key] ?? makePanel(key, frame: frame)
      panels[key] = p
      if p.frame != frame { p.setFrame(frame, display: true) }
      p.title = b.title(key)
      if !p.isVisible { p.orderFrontRegardless() }
    }
  }
  func moved(_ key: String) {
    guard let panel = panels[key], let screen = panel.screen ?? NSScreen.screens.first else {
      return
    }
    var f = panel.frame
    var x = [screen.visibleFrame.minX + 16, screen.visibleFrame.maxX - 16 - f.width]
    var y = [screen.visibleFrame.maxY - 16 - f.height, screen.visibleFrame.minY + 16]
    for (k, p) in panels where k != key {
      x += [p.frame.minX, p.frame.maxX + 16, p.frame.minX - 16 - f.width]
      y += [p.frame.minY, p.frame.maxY - f.height, p.frame.minY - 16 - f.height, p.frame.maxY + 16]
    }
    if let left = x.first(where: { abs($0 - f.minX) <= 8 }) { f.origin.x = left }
    if let bottom = y.first(where: { abs($0 - f.minY) <= 8 }) { f.origin.y = bottom }
    f = Grid.fit(f, in: screen.visibleFrame)
    panel.setFrame(f, display: true)
    var b = model.board
    b.positions[key] = Placement(f, on: screen.visibleFrame, display: screen.identifier)
    if b != model.board { commit(b, record: false, relayout: false) }
  }
  func arrange(_ horizontal: Bool) {
    guard let screen = NSScreen.screens.first else { return }
    var b = model.board
    b.horizontal = horizontal
    if b.visible.isEmpty { b.hidden.removeAll() }
    let keys = b.visible
    auto(&b, on: screen, keys: keys)
    commit(b)
  }
  func reveal() {
    for panel in panels.values {
      panel.level = .floating
      panel.orderFrontRegardless()
    }
    NSObject.cancelPreviousPerformRequests(
      withTarget: self, selector: #selector(sendBack), object: nil)
    self.perform(#selector(sendBack), with: nil, afterDelay: 6)
  }
  @objc func sendBack() {
    for p in panels.values { p.level = NSWindow.Level(rawValue: desktopLevel + 3) }
  }
  func editBoard(_ change: (inout Board) -> Void) {
    var next = model.board
    change(&next)
    commit(next)
  }
  @discardableResult
  func commit(_ b: Board, record: Bool = true, relayout: Bool = true) -> Bool {
    if b == model.board { return true }
    do {
      try disk.save(b)
      if record {
        history.append(model.board)
        if history.count > 30 { history.removeFirst() }
      }
      model.board = b
      if relayout { place() }
      return true
    } catch {
      warn(error)
      return false
    }
  }
  func warn(_ error: Error) {
    NSApp.activate(ignoringOtherApps: true)
    NSAlert(error: error).runModal()
  }
  func perform(_ action: Action) {
    model.tick()
    switch action {
    case .tick(let id):
      guard let i = model.board.tasks.firstIndex(where: { $0.id == id }) else { return }
      var b = model.board
      b.tasks[i].toggle(model.day)
      commit(b, relayout: false)
    case .step(let key, let up):
      guard let i = model.board.goals.firstIndex(where: { $0.key == key }) else { return }
      if editKey == key, let editor {
        NSApp.activate(ignoringOtherApps: true)
        editor.makeKeyAndOrderFront(nil)
        return
      }
      var b = model.board
      b.goals[i].change(up)
      commit(b, relayout: false)
    case .edit(let key, let field): edit(key, first: field)
    case .menu(let key):
      let menu = NSMenu()
      fill(menu, key: key)
      menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
  }
  func edit(_ key: String, first: Int? = nil) {
    if let editor {
      NSApp.activate(ignoringOtherApps: true)
      editor.makeKeyAndOrderFront(nil)
      return
    }
    sendBack()
    let cancel: () -> Void = { [weak self] in self?.editor?.close() }
    if key == Board.daily {
      let form = DailyEditor(items: model.board.tasks, first: first, cancel: cancel) {
        [weak self] updated in
        guard let self else { return }
        var b = self.model.board
        b.hidden.remove(key)
        let old = b.tasks
        b.tasks = updated.map { entry in
          var item = entry
          item.doneOn =
            old.first(where: { $0.id == entry.id && $0.name == entry.name })?.doneOn ?? ""
          return item
        }
        // Keep the daily card at the same top edge when its height changes.
        if old.count != updated.count, let pos = b.positions[key],
          let screen = NSScreen.screens.first(where: { $0.identifier == pos.display })
        {
          let frame = pos.rect(on: screen.visibleFrame, size: b.size(key))
          let otherKeys = b.visible.filter { $0 != key }
          var used = [frame] + self.systemWidgets()
          for k in otherKeys {
            guard let p = b.positions[k], p.display == screen.identifier else { continue }
            var f = p.rect(on: screen.visibleFrame, size: b.size(k))
            if used.contains(where: { f.intersects($0.insetBy(dx: -6, dy: -6)) }) {
              f.origin.y = frame.minY - 16 - f.height
              if !screen.visibleFrame.contains(f) || used.contains(where: { $0.intersects(f) }) {
                f =
                  Grid.arrange(
                    sizes: [b.size(k)], area: screen.visibleFrame, occupied: used,
                    horizontal: b.horizontal)[0]
              }
              b.positions[k] = Placement(f, on: screen.visibleFrame, display: screen.identifier)
            }
            used.append(f)
          }
        }
        if self.commit(b) { cancel() }
      }
      editor = showForm(form, title: "编辑每日清单")
    } else {
      let g = model.board.goals.first(where: { $0.key == key }) ?? Goal()
      let form = GoalEditor(goal: g, first: first, cancel: cancel) { [weak self] updated in
        guard let self else { return }
        var b = self.model.board
        if let i = b.goals.firstIndex(where: { $0.id == updated.id }) {
          b.goals[i] = updated
        } else {
          b.goals.append(updated)
        }
        b.hidden.remove(updated.key)
        if self.commit(b) { cancel() }
      }
      editor = showForm(form, title: "编辑阶段目标")
    }
    editKey = key
    editor?.delegate = self
  }
  func windowWillClose(_ notification: Notification) {
    if let w = notification.object as? NSWindow, w === editor {
      editor = nil
      editKey = nil
    }
  }
}
