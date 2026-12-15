import Cocoa
import ServiceManagement

extension DaymarkApp {
  func prepareMenu() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let symbol = NSImage(systemSymbolName: "checklist", accessibilityDescription: "今日进度")
    symbol?.isTemplate = true
    item.button?.image = symbol
    item.button?.toolTip = "今日进度"
    item.menu = NSMenu()
    item.menu?.delegate = self
    status = item

    let main = NSMenu()
    let app = NSMenu()
    app.addItem(
      withTitle: "退出今日进度", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let edit = NSMenu()
    let actions: [(String, String, String)] = [
      ("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"), ("拷贝", "copy:", "c"),
      ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a"),
    ]
    for (t, sel, k) in actions {
      edit.addItem(withTitle: t, action: Selector(sel), keyEquivalent: k)
    }
    let a = NSMenuItem()
    main.addItem(a)
    a.submenu = app
    let e = NSMenuItem()
    edit.title = "编辑"
    main.addItem(e)
    e.submenu = edit
    NSApp.mainMenu = main
  }
  func menuNeedsUpdate(_ menu: NSMenu) { fill(menu, key: nil) }
  func fill(_ menu: NSMenu, key: String?) {
    menu.removeAllItems()
    menu.autoenablesItems = false
    let b = model.board
    @discardableResult
    func add(
      _ title: String, _ command: String, _ value: String = "", in parent: NSMenu? = nil,
      checked: Bool = false, enabled: Bool = true
    ) -> NSMenuItem {
      let item = NSMenuItem(title: title, action: #selector(menuAction(_:)), keyEquivalent: "")
      item.target = self
      item.isEnabled = enabled
      item.representedObject = [command, value]
      item.state = checked ? .on : .off
      (parent ?? menu).addItem(item)
      return item
    }
    func sub(_ title: String) -> NSMenu {
      let m = NSMenu(title: title)
      m.autoenablesItems = false
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = m
      menu.addItem(item)
      return m
    }
    func short(_ s: String) -> String { s.count > 18 ? String(s.prefix(18)) + "…" : s }
    if let key {
      add(key == Board.daily ? "编辑每日清单…" : "编辑阶段目标…", "edit", key)
      add("隐藏这张卡片", "hide", key)
      if key != Board.daily && b.goals.count > 1 { add("移除这个目标", "remove", key) }
    } else {
      if !b.visible.isEmpty { add("临时置顶 6 秒", "reveal") }
      add("编辑每日清单…", "edit", Board.daily)
      for g in b.goals {
        add("编辑" + (g.valid ? "「\(short(g.name))」" : "阶段目标") + "…", "edit", g.key)
      }
    }
    add("添加阶段目标…", "new")
    add("撤销上次修改", "undo", enabled: !history.isEmpty && editor == nil)
    menu.addItem(.separator())
    let visible = sub("显示卡片")
    for id in b.keys {
      add(short(b.title(id)), "hide", id, in: visible, checked: !b.hidden.contains(id))
    }
    if !b.hidden.isEmpty {
      visible.addItem(.separator())
      add("全部显示", "all", in: visible)
    }
    let layout = sub("重新排列")
    add("上下排列", "stack", in: layout)
    add("左右并排", "side", in: layout)
    let theme = sub("外观")
    for (style, title) in [("auto", "跟随系统"), ("dark", "深色"), ("light", "浅色")] {
      add(title, "theme", style, in: theme, checked: b.theme == style)
    }
    theme.addItem(.separator())
    for (style, title) in Palette.names {
      add(title, "color", style, in: theme, checked: b.color == style)
    }
    menu.addItem(.separator())
    let s = SMAppService.mainApp.status
    add(s == .requiresApproval ? "登录时打开（需允许）…" : "登录时打开", "login", checked: s == .enabled)
    add("退出今日进度", "quit")
  }

  @objc func menuAction(_ item: NSMenuItem) {
    guard let parts = item.representedObject as? [String], parts.count == 2 else { return }
    let v = parts[1]
    switch parts[0] {
    case "edit": edit(v)
    case "new": edit(model.board.goals.first(where: { !$0.valid })?.key ?? "new")
    case "undo":
      if let previous = history.last, commit(previous, record: false) { history.removeLast() }
    case "reveal": reveal()
    case "hide":
      editBoard { b in
        if !b.hidden.insert(v).inserted { b.hidden.remove(v) }
      }
    case "all": editBoard { $0.hidden.removeAll() }
    case "remove":
      if model.board.goals.count > 1 {
        editBoard { b in
          b.goals.removeAll(where: { $0.key == v })
          b.positions[v] = nil
          b.hidden.remove(v)
        }
      }
    case "stack": arrange(false)
    case "side": arrange(true)
    case "theme": editBoard { $0.theme = v }
    case "color": editBoard { $0.color = v }
    case "login":
      let service = SMAppService.mainApp
      do {
        if service.status == .enabled {
          try service.unregister()
        } else if service.status == .requiresApproval {
          SMAppService.openSystemSettingsLoginItems()
        } else {
          try service.register()
          if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
      } catch { warn(error) }
    case "quit": NSApp.terminate(nil)
    default: break
    }
  }
}
