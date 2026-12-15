import Cocoa
import SwiftUI

struct EditFooter: View {
  var error: String?
  var cancel: () -> Void
  var save: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      if let error {
        Text(error).foregroundStyle(.red).font(.system(size: 12)).lineLimit(2).fixedSize(
          horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      Button("取消", action: cancel).keyboardShortcut(.cancelAction)
      Button("保存", action: save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
    }.frame(height: 36).controlSize(.large)
  }
}

struct DailyEditor: View {
  @State var items: [TaskItem]
  var first: Int?
  var cancel: () -> Void
  var save: ([TaskItem]) -> Void
  @FocusState private var focus: UUID?
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("每日清单").font(.system(size: 21, weight: .bold))
      Text("每天零点自动取消勾选，保留事项和顺序。").foregroundStyle(.secondary).font(.system(size: 13))
      VStack(spacing: 10) {
        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
          HStack(spacing: 8) {
            Text("\(i+1)").font(.system(size: 13, weight: .medium, design: .rounded))
              .foregroundStyle(.secondary)
              .frame(width: 16)
            TextField(
              "填写一件每天要做的事",
              text: Binding(
                get: {
                  items.first(where: { $0.id == item.id })?.name ?? ""
                },
                set: { text in
                  if let j = items.firstIndex(where: { $0.id == item.id }) { items[j].name = text }
                })
            ).focused($focus, equals: item.id).controlSize(.large)
              .onSubmit {
                if i + 1 < items.count { focus = items[i + 1].id } else { finish() }
              }
            HStack(spacing: 7) {
              arrow("arrow.up", "上移", i > 0) { items.swapAt(i, i - 1) }
              arrow("arrow.down", "下移", i < items.count - 1) { items.swapAt(i, i + 1) }
              arrow("minus.circle", "移除", items.count > 1) { items.remove(at: i) }
            }
          }.frame(height: 34)
        }
        if items.count < 6 {
          Button {
            let t = TaskItem()
            items.append(t)
            DispatchQueue.main.async { focus = t.id }
          } label: {
            Label("添加事项", systemImage: "plus.circle")
          }.buttonStyle(.link)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 28)
        }
      }
      Divider()
      EditFooter(error: nil, cancel: cancel, save: finish)
    }.padding(.horizontal, 24).padding(.vertical, 20).frame(width: 468).fixedSize(
      horizontal: false, vertical: true
    )
    .onAppear {
      let i = first ?? items.firstIndex(where: { $0.name.isEmpty }) ?? 0
      if items.indices.contains(i) {
        let id = items[i].id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { focus = id }
      }
    }
  }
  func finish() {
    let result = items.map { t -> TaskItem in
      var t = t
      t.name = trim(t.name)
      return t
    }
    save(result)
  }
  func arrow(_ symbol: String, _ title: String, _ enabled: Bool, _ action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(
        width: 20, height: 28
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).help(title).accessibilityLabel(title).disabled(!enabled)
  }
}

struct GoalEditor: View {
  let original: Goal
  let first: Int?
  var cancel: () -> Void
  var save: (Goal) -> Void
  @State var title: String
  @State var actual: String
  @State var total: String
  @State var unit: String
  @State var step: String
  @State private var attempted = false
  @FocusState private var focus: Int?
  init(goal: Goal, first: Int?, cancel: @escaping () -> Void, save: @escaping (Goal) -> Void) {
    original = goal
    self.first = first
    self.cancel = cancel
    self.save = save
    _title = State(initialValue: goal.name)
    _actual = State(initialValue: Numeric.string(goal.current))
    _total = State(initialValue: goal.target > 0 ? Numeric.string(goal.target) : "")
    _unit = State(initialValue: goal.unit)
    _step = State(initialValue: Numeric.string(goal.step))
  }
  var issue: (Int, String)? {
    if trim(title).isEmpty { return (0, "请填写目标名称") }
    if Numeric.read(actual) == nil { return (1, "已完成量需为非负数，最多 4 位小数") }
    if (Numeric.read(total) ?? 0) <= 0 { return (2, "目标值需大于 0，最多 4 位小数") }
    if trim(unit).count > 8 { return (3, "请将单位缩短至 8 个字以内") }
    if (Numeric.read(step) ?? 0) <= 0 { return (4, "每次增减量需大于 0，最多 4 位小数") }
    return nil
  }
  func finish() {
    attempted = true
    if let (i, _) = issue {
      focus = i
      return
    }
    guard let a = Numeric.read(actual), let t = Numeric.read(total), let s = Numeric.read(step)
    else { return }
    save(Goal(id: original.id, name: trim(title), current: a, target: t, unit: trim(unit), step: s))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("阶段目标").font(.system(size: 21, weight: .bold))
        Spacer()
        if let value = Numeric.read(actual), let target = Numeric.read(total), target > 0 {
          Text(Goal(name: "预览", current: value, target: target).percent)
            .font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
        }
      }
      field("目标名称", "例如，读完 30 本书", $title, 0)
      HStack(spacing: 14) {
        field("已完成", "0", $actual, 1)
        field("目标值", "30", $total, 2)
      }
      HStack(spacing: 14) {
        field("单位（选填）", "本、公里、元…", $unit, 3)
        field("每次点 ＋ 或 − 的数量", "1", $step, 4)
      }
      Divider()
      EditFooter(error: attempted ? issue?.1 : nil, cancel: cancel, save: finish)
    }.padding(.horizontal, 24).padding(.vertical, 20).frame(width: 440).fixedSize(
      horizontal: false, vertical: true
    )
    .onAppear {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
        focus = first ?? (original.valid ? 1 : 0)
      }
    }
  }
  func field(_ label: String, _ placeholder: String, _ bind: Binding<String>, _ order: Int)
    -> some View
  {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
      TextField(placeholder, text: bind).controlSize(.large).focused($focus, equals: order)
        .accessibilityLabel(label)
        .onSubmit {
          if original.valid || order == 4 { finish() } else { focus = order + 1 }
        }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

@MainActor
func showForm<Content: View>(_ view: Content, title: String) -> NSWindow {
  let window = NSWindow(
    contentRect: .init(x: 0, y: 0, width: 468, height: 340),
    styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
  window.title = title
  window.titleVisibility = .hidden
  window.titlebarAppearsTransparent = true
  window.isReleasedWhenClosed = false
  window.isMovableByWindowBackground = true
  window.isRestorable = false
  let host = NSHostingView(
    rootView: view.ignoresSafeArea(.container, edges: .top).padding(.top, 10))
  host.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
  window.contentView = host
  window.setContentSize(host.fittingSize)
  window.center()
  window.collectionBehavior = [.moveToActiveSpace]
  NSApp.activate(ignoringOtherApps: true)
  window.makeKeyAndOrderFront(nil)
  return window
}
