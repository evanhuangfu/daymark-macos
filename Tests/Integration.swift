#if INTEGRATION
  import Cocoa

  extension DaymarkApp {
    @objc func testSession() {
      let base = disk.path.deletingLastPathComponent()
      func wait(_ delay: Double = 0.16) {
        let end = Date(timeIntervalSinceNow: delay)
        while let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
          NSApp.sendEvent(e)
          if Date() > end { break }
        }
      }
      func click(_ p: NSWindow, _ x: CGFloat, _ y: CGFloat) {
        let point = NSPoint(x: x, y: p.frame.height - y)
        guard
          let d = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: p.windowNumber,
            context: nil, eventNumber: 12, clickCount: 1, pressure: 1),
          let u = NSEvent.mouseEvent(
            with: .leftMouseUp, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime + 0.04, windowNumber: p.windowNumber,
            context: nil, eventNumber: 13, clickCount: 1, pressure: 0)
        else { fatalError() }
        NSApp.postEvent(u, atStart: true)
        NSApp.postEvent(d, atStart: true)
        wait(0.24)
      }
      func snap(_ w: NSWindow, _ name: String) {
        let host = w.contentView!
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: base.appendingPathComponent(name + ".png"))
        print(name, host.bounds, w.frame)
      }
      func test(_ flag: Bool, _ desc: String) {
        print(flag ? "PASS" : "FAIL", desc)
        fflush(stdout)
        if !flag { exit(3) }
      }
      if model.board.goals[0].valid {
        test(
          model.board.goals[0].current == 18 && model.board.complete(model.day) == 1,
          "relaunch saved progress and ticks")
        test(panels[Board.daily]!.frame.minX == 101, "relaunch saved placement")
        exit(0)
      }
      test(
        panels.count == 2 && panels.values.allSatisfy { $0.isVisible && $0.level.rawValue < 0 },
        "two desktop panels")
      let daily = panels[Board.daily]!
      let key = model.board.goals[0].key
      let goal = panels[key]!
      test(
        !systemWidgets().contains { $0.intersects(daily.frame) || $0.intersects(goal.frame) },
        "no overlap with system widgets")
      click(daily, 68, 66)
      test(editor != nil, "open first empty row")
      snap(editor!, "real-daily-editor")
      if let input = editor?.firstResponder as? NSTextView {
        input.selectAll(nil)
        input.insertText("阅读", replacementRange: input.selectedRange())
        wait()
        let form = editor!
        click(form, form.frame.width - 55, form.frame.height - 36)
        test(model.board.tasks[0].name == "阅读" && editor == nil, "save typed item via button")
      } else {
        test(false, "missing text field focus")
        editor?.close()
      }
      var b = model.board
      b.tasks = ["阅读 30 分钟", "写一篇文章", "跑步 5 公里"].map { TaskItem(name: $0) }
      b.goals[0] = Goal(id: b.goals[0].id, name: "本季度写作", current: 18, target: 30, unit: "篇")
      commit(b)
      wait()
      click(daily, 30, 64)
      test(model.board.complete(model.day) == 1, "check by clicking")
      click(daily, 30, 64)
      test(model.board.complete(model.day) == 0, "uncheck by clicking")
      click(daily, 30, 64)
      click(goal, 306, 133)
      test(model.board.goals[0].current == 19, "plus via button")
      click(goal, 269, 133)
      test(model.board.goals[0].current == 18, "minus via button")
      snap(daily, "real-list")
      snap(goal, "real-goal")
      click(goal, 92, 68)
      test(editor != nil, "tap number opens goal editor")
      snap(editor!, "real-goal-editor")
      test((editor?.firstResponder as? NSTextView)?.string == "18", "current value selected")
      if let field = editor?.firstResponder as? NSTextView, field.string == "18" {
        field.selectAll(nil)
        field.insertText("21.5", replacementRange: field.selectedRange())
        wait()
        let w = editor!
        click(w, w.frame.width - 55, w.frame.height - 36)
        test(model.board.goals[0].current == 21.5, "edit goal manually and persist")
        if let prev = history.popLast() { commit(prev, record: false) }
        wait()
      }
      editor?.close()
      click(daily, 315, 26)
      test(editor != nil, "pencil opens daily editor")
      let form = editor!
      let initialHeight = form.frame.height
      click(form, 60, form.frame.height - 98)
      print("form height before/after", initialHeight, form.frame.height)
      snap(form, "real-add-row")
      test(form.frame.height > initialHeight, "adding an item resizes editor")
      click(form, form.frame.width - 55, form.frame.height - 36)
      test(
        model.board.tasks.count == 4 && daily.frame.height == 198
          && !daily.frame.intersects(goal.frame), "add row saves without overlap")
      if let prev = history.popLast() { commit(prev, record: false) }
      wait()
      form.close()
      arrange(true)
      test(
        daily.frame.minY == goal.frame.minY && goal.frame.minX == daily.frame.maxX + 16,
        "horizontal layout")
      arrange(false)
      test(
        daily.frame.minX == goal.frame.minX && goal.frame.maxY == daily.frame.minY - 16,
        "vertical layout")
      daily.setFrameOrigin(.init(x: 101, y: 232))
      moved(Board.daily)
      wait()
      test(daily.frame.minX == 101, "move and store custom position")
      let menu = NSMenu()
      fill(menu, key: nil)
      print(menu.items.map(\.title))
      test(
        menu.items.contains(where: { $0.title == "重新排列" })
          && menu.items.contains(where: { $0.title == "显示卡片" }), "menu controls")
      test((try? disk.load()) == model.board, "read back disk")
      exit(0)
    }
  }
#endif
