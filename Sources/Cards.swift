import Cocoa
import SwiftUI

final class BoardState: ObservableObject {
  @Published var board: Board
  @Published var day: String
  @Published var today: String
  var act: (Action) -> Void = { _ in }
  init(_ board: Board) {
    self.board = board
    self.day = localDay()
    self.today = Self.dateString()
  }
  static func dateString(_ now: Date = Date()) -> String {
    let df = DateFormatter()
    df.locale = Locale(identifier: "zh_CN")
    df.calendar = Calendar(identifier: .gregorian)
    df.dateFormat = "M月d日  EEE"
    return df.string(from: now)
  }
  func tick(_ date: Date = Date()) {
    let key = localDay(date)
    if key != day {
      day = key
      today = Self.dateString(date)
    }
  }
}
enum Action {
  case tick(UUID)
  case edit(String, Int?)
  case step(String, Bool)
  case menu(String)
}

final class GlassPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  var dragged: (() -> Void)?
  var context: (() -> Void)?
  func trackDrag(_ event: NSEvent) {
    NSCursor.closedHand.push()
    performDrag(with: event)
    let check = Timer(
      timeInterval: 0.08, target: self, selector: #selector(didRelease(_:)), userInfo: nil,
      repeats: true)
    RunLoop.main.add(check, forMode: .common)
  }
  @objc private func didRelease(_ timer: Timer) {
    guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
    timer.invalidate()
    NSCursor.pop()
    dragged?()
  }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .rightMouseDown
      || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
    {
      context?()
      return
    }
    super.sendEvent(event)
  }
}
final class FrontView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
}

struct DragZone: NSViewRepresentable {
  final class Handle: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
      guard let panel = window as? GlassPanel else { return }
      panel.trackDrag(event)
    }
  }
  func makeNSView(context: Context) -> Handle {
    let h = Handle()
    h.toolTip = "拖动标题移动卡片，右键查看更多选项"
    return h
  }
  func updateNSView(_ nsView: Handle, context: Context) {}
}

extension Color {
  init(_ rgb: Int) {
    self.init(
      .sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
      blue: Double(rgb & 255) / 255, opacity: 1)
  }
}
enum Palette {
  static let names = [("mint", "薄荷绿"), ("blue", "晴空蓝"), ("lilac", "丁香紫"), ("orange", "杏橙")]
  static func tint(_ name: String, dark: Bool) -> Color {
    switch name {
    case "blue": return Color(dark ? 0x89c4ff : 0x1663c7)
    case "lilac": return Color(dark ? 0xc4acff : 0x7641bd)
    case "orange": return Color(dark ? 0xffb677 : 0xb54d05)
    default: return Color(dark ? 0x72e3bd : 0x007a5e)
    }
  }
}

struct TapStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.60 : 1)
      .contentShape(Rectangle())
  }
}
struct IconTap: View {
  var name: String
  var hint: String
  var color: Color
  var size = 13.0
  var width = 28.0
  var action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      Image(systemName: name).font(.system(size: size, weight: .semibold)).foregroundStyle(color)
        .frame(width: width, height: 28)
        .background(Capsule().fill(color.opacity(hover ? 0.15 : 0)))
    }.buttonStyle(TapStyle()).onHover { hover = $0 }.help(hint).accessibilityLabel(hint)
  }
}

struct DailyRow: View {
  var text: String
  var done: Bool
  var accent: Color
  var ink: Color
  var subtle: Color
  var empty: Bool
  var tap: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: tap) {
      HStack(spacing: 11) {
        ZStack {
          Circle().strokeBorder(
            done ? .clear : (hover ? accent : subtle.opacity(0.66)), lineWidth: 1.45)
          if done {
            Circle().fill(accent)
            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(
              ink == Color(0xf5f7fa) ? Color(0x112920) : Color.white)
          } else if empty {
            Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(
              hover ? accent : subtle)
          }
        }.frame(width: 19, height: 19)
        Text(text)
          .font(.system(size: 15, weight: .medium))
          .foregroundStyle(empty && hover ? accent : ((done || empty) ? subtle : ink))
          .strikethrough(done, color: subtle.opacity(0.8))
          .lineLimit(1).truncationMode(.tail)
        Spacer(minLength: 0)
      }
      .frame(height: 34).contentShape(Rectangle())
    }
    .buttonStyle(TapStyle())
    .onHover { hover = $0 }
    .help(empty ? "点击填写每日事项" : text + (done ? " · 点击取消完成" : " · 点击完成"))
    .accessibilityLabel(text).accessibilityValue(empty ? "待填写" : (done ? "已完成" : "未完成"))
  }
}

struct CardView: View {
  @ObservedObject var model: BoardState
  let key: String
  @Environment(\.colorScheme) var system
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  private var board: Board { model.board }
  private var dark: Bool { board.theme == "auto" ? system == .dark : board.theme == "dark" }
  private var accent: Color { Palette.tint(board.color, dark: dark) }
  private var ink: Color { Color(dark ? 0xf5f7fa : 0x182128) }
  private var muted: Color { Color(dark ? 0xaeb8c4 : 0x5a6673) }
  private var track: Color { ink.opacity(dark ? 0.13 : 0.105) }
  private var motion: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }
  private let ordinals = ["一", "二", "三", "四", "五", "六"]
  var body: some View {
    let size = board.size(key)
    ZStack {
      let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
      shape.fill(
        LinearGradient(
          colors: dark ? [Color(0x242c34), Color(0x181e26)] : [Color(0xffffff), Color(0xf1f5f8)],
          startPoint: .topLeading, endPoint: .bottomTrailing))
      shape.fill(
        LinearGradient(
          colors: [accent.opacity(dark ? 0.085 : 0.052), .clear, .clear],
          startPoint: .topLeading, endPoint: .bottomTrailing))
      shape.strokeBorder(Color.white.opacity(dark ? 0.16 : 0.84), lineWidth: 0.8)
      VStack(alignment: .leading, spacing: 0) {
        heading
        if key == Board.daily {
          Spacer().frame(height: 5)
          ForEach(Array(board.tasks.enumerated()), id: \.element.id) { i, item in
            DailyRow(
              text: item.name.isEmpty ? "添加第\(ordinals[i])件事" : item.name,
              done: item.doneOn == model.day && !item.name.isEmpty, accent: accent, ink: ink,
              subtle: muted, empty: item.name.isEmpty
            ) {
              if item.name.isEmpty { model.act(.edit(key, i)) } else { model.act(.tick(item.id)) }
            }
          }
        } else if let goal = board.goals.first(where: { $0.key == key }) {
          goalContent(goal)
        }
        Spacer(minLength: 0)
      }.padding(.horizontal, 19).padding(.top, 12)
    }.frame(width: size.width, height: size.height)
  }

  var heading: some View {
    HStack(spacing: 6) {
      HStack(spacing: 8) {
        if key != Board.daily {
          Image(systemName: "flag.fill").font(.system(size: 14, weight: .medium)).foregroundStyle(
            accent)
        }
        Text(board.title(key)).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
          .lineLimit(1).truncationMode(.tail).layoutPriority(1)
        if key == Board.daily {
          Text(model.today).font(.system(size: 11.5, weight: .medium)).foregroundStyle(muted)
            .lineLimit(1)
        }
        Spacer(minLength: 1)
        if key == Board.daily {
          Text("\(board.complete(model.day)) / \(board.tasks.count)")
            .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundStyle(accent)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading).frame(height: 31)
      .overlay(DragZone())
      IconTap(
        name: "pencil", hint: key == Board.daily ? "编辑每日清单" : "编辑阶段目标", color: muted, size: 14
      ) {
        model.act(.edit(key, nil))
      }.padding(.trailing, -5)
    }.frame(height: 31)
  }

  @ViewBuilder func goalContent(_ goal: Goal) -> some View {
    if goal.valid {
      Button {
        model.act(.edit(key, 1))
      } label: {
        VStack(spacing: 9) {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
              Text(Numeric.shown(goal.current)).font(
                .system(size: 32, weight: .bold, design: .rounded)
              ).foregroundStyle(ink)
              Text("/ " + Numeric.shown(goal.target) + (goal.unit.isEmpty ? "" : " " + goal.unit))
                .font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(muted)
            }.lineLimit(1).minimumScaleFactor(0.42)
            Spacer(minLength: 0)
            Text(goal.percent).font(.system(size: 21, weight: .bold, design: .rounded))
              .foregroundStyle(accent)
              .lineLimit(1).minimumScaleFactor(0.58).frame(maxWidth: 98, alignment: .trailing)
          }.frame(height: 40)
          GeometryReader { geo in
            ZStack(alignment: .leading) {
              Capsule().fill(track)
              Capsule().fill(
                LinearGradient(
                  colors: [accent.opacity(0.73), accent], startPoint: .leading, endPoint: .trailing)
              )
              .frame(width: geo.size.width * goal.fraction)
              .animation(motion, value: goal.fraction)
            }
          }.frame(height: 10)
        }.contentShape(Rectangle())
      }.buttonStyle(TapStyle()).padding(.top, 5)
        .help(
          "\(goal.name) · 已完成 \(Numeric.shown(goal.current)) / \(Numeric.shown(goal.target)) \(goal.unit)，点击修改进度"
        )
      HStack(spacing: 6) {
        if goal.reached {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
        }
        Text(remaining(goal))
          .foregroundStyle(goal.reached ? accent : muted).lineLimit(1).minimumScaleFactor(0.68)
        Spacer(minLength: 0)
        HStack(spacing: 0) {
          IconTap(
            name: "minus", hint: "减去 \(Numeric.shown(goal.step)) \(goal.unit)", color: ink,
            width: 36
          ) {
            model.act(.step(key, false))
          }.disabled(goal.current <= 0).opacity(goal.current <= 0 ? 0.35 : 1)
          Rectangle().fill(ink.opacity(0.16)).frame(width: 1, height: 13)
          IconTap(
            name: "plus", hint: "增加 \(Numeric.shown(goal.step)) \(goal.unit)", color: ink, width: 36
          ) {
            model.act(.step(key, true))
          }.disabled(goal.current >= Numeric.limit).opacity(
            goal.current >= Numeric.limit ? 0.35 : 1)
        }.background(Capsule().fill(ink.opacity(0.09)))
      }.font(.system(size: 13, weight: .medium)).padding(.top, 13)
    } else {
      Button {
        model.act(.edit(key, nil))
      } label: {
        VStack(alignment: .leading, spacing: 11) {
          HStack(alignment: .firstTextBaseline) {
            Text("设置目标").font(.system(size: 22, weight: .semibold)).foregroundStyle(ink)
            Spacer()
            Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .semibold))
              .foregroundStyle(accent)
          }.frame(height: 37)
          Capsule().fill(track).frame(height: 10)
          Text("填入已完成量和目标值，自动计算百分比").font(.system(size: 13)).foregroundStyle(muted)
            .padding(.top, 5)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(TapStyle()).padding(.top, 6)
    }
  }
  func remaining(_ goal: Goal) -> String {
    if goal.current == goal.target { return "目标达成" }
    return (goal.reached ? "已超出 " : "还差 ") + Numeric.shown(abs(goal.target - goal.current))
      + (goal.unit.isEmpty ? "" : " " + goal.unit)
  }
}
