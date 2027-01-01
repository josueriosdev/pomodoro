import Foundation

var failures = 0
var passes = 0
var currentTest = ""

func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    if condition() { passes += 1 } else { failures += 1; print("  FAIL [\(currentTest)] line \(line): \(message)") }
}

func test(_ name: String, _ body: () throws -> Void) {
    currentTest = name
    do { try body() } catch { failures += 1; print("  FAIL [\(name)] threw \(error)") }
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let manual = AutoStart(breaks: false, focus: false)
let autoAll = AutoStart(breaks: true, focus: true)
let deep = TemplateLibrary.starter.defaultTemplate

func logs(_ events: [TimerEvent]) -> [(seconds: Double, completed: Bool)] {
    events.compactMap { if case let .focusEnded(_, _, s, c) = $0 { return (s, c) } else { return nil } }
}

test("phase order and long break after 3 rounds") {
    var e = TimerEngine(template: deep)
    var order: [Phase] = [e.phase]
    var now = t0
    for _ in 0..<7 {
        e.start(at: now)
        now = now.addingTimeInterval(e.currentDuration)
        _ = e.tick(at: now, auto: manual)
        order.append(e.phase)
    }
    expect(order == [.focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak, .focus, .shortBreak], "order was \(order)")
}

test("no long break when rounds is 0") {
    var e = TimerEngine(template: Template(name: "Long", focus: 90, short: 20, long: 0, rounds: 0))
    var seen: [Phase] = []
    for _ in 0..<10 { _ = e.skip(at: t0, auto: manual); seen.append(e.phase) }
    expect(!seen.contains(.longBreak), "never long break")
    expect(e.roundText == "round 6", e.roundText)
}

test("skip mid-focus logs stopped session and moves to break") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let ev = e.skip(at: t0.addingTimeInterval(1200), auto: manual)
    let l = logs(ev)
    expect(l.count == 1 && l[0].seconds == 1200 && !l[0].completed, "logged 20 min stopped: \(l)")
    expect(e.phase == .shortBreak && !e.isRunning, "short break, waiting")
    expect(e.remaining(at: t0) == 600, "full break")
}

test("short focus under a minute is not logged") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    expect(logs(e.reset(at: t0.addingTimeInterval(30))).isEmpty, "no log")
}

test("reset returns to round 1 focus and logs stopped") {
    var e = TimerEngine(template: deep)
    _ = e.skip(at: t0, auto: manual); _ = e.skip(at: t0, auto: manual)
    e.start(at: t0)
    let ev = e.reset(at: t0.addingTimeInterval(300))
    expect(logs(ev).count == 1 && logs(ev)[0].completed == false, "logged stopped")
    expect(e.phase == .focus && e.roundText == "round 1 of 3" && !e.isRunning, "back to start")
    expect(e.remaining(at: t0) == 3000 && !e.hasStarted, "full focus")
}

test("sleep catch-up with auto-start chains phases from end times") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let wake = t0.addingTimeInterval(3000 + 600 + 3000 + 100)
    let ev = e.tick(at: wake, auto: autoAll)
    expect(logs(ev).count == 2 && logs(ev).allSatisfy { $0.completed }, "two focus sessions logged")
    expect(e.phase == .shortBreak && e.remaining(at: wake) == 500, "500s left in break: \(e.remaining(at: wake))")
    // Sleeping through a deadline must not move the entry to the wake date.
    guard case let .focusEnded(_, end, _, _) = ev.first else { return expect(false, "first event is the focus log") }
    expect(end == t0.addingTimeInterval(3000), "end stamped at real end")
}

test("sleep catch-up without auto-start stops at next phase") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let ev = e.tick(at: t0.addingTimeInterval(20_000), auto: manual)
    expect(logs(ev).count == 1, "one session")
    expect(e.phase == .shortBreak && !e.isRunning && e.remaining(at: t0) == 600, "waiting for break")
}

test("editing a paused focus keeps its duration") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    e.pause(at: t0.addingTimeInterval(600))
    e.setTemplate(Template.starters[1])
    // Neither paused time nor the new template should change the minutes logged.
    e.start(at: t0.addingTimeInterval(900))
    let events = e.tick(at: t0.addingTimeInterval(3300), auto: manual)
    expect(logs(events).first?.seconds == 3000, "original focus duration")
    expect(e.remaining(at: t0) == 300, "new break duration")
}

test("needsTick only triggers at or after phase end") {
    var e = TimerEngine(template: deep)
    expect(!e.needsTick(at: t0), "paused engine does not need tick")
    e.start(at: t0)
    expect(!e.needsTick(at: t0.addingTimeInterval(2999)), "before phase end")
    expect(e.needsTick(at: t0.addingTimeInterval(3000)), "at phase end")
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = .gmt
cal.firstWeekday = 2
let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
func day(_ offset: Int, _ hour: Int = 12) -> Date { cal.date(byAdding: .hour, value: offset * 24 + hour - 12, to: monday)! }
func session(_ d: Date, _ minutes: Double, label: String = "") -> Session {
    Session(start: d, end: d.addingTimeInterval(minutes * 60), minutes: minutes, template: "Deep", label: label, completed: true)
}

test("daily and weekly totals") {
    let s = Stats(sessions: [session(day(0, 9), 50), session(day(0, 15), 25), session(day(2), 50), session(day(-1), 90), session(day(7), 10)], calendar: cal)
    expect(s.minutes(on: day(0)) == 75, "monday 75")
    expect(s.weekTotal(containing: day(3)) == 125, "week 125 got \(s.weekTotal(containing: day(3)))")
    let week = s.week(containing: day(3))
    expect(week.count == 7 && week[0].minutes == 75 && week[2].minutes == 50 && week[6].minutes == 0, "bars")
}

test("streak counts consecutive goal days, today pending allowed") {
    let s = Stats(sessions: [session(day(-3), 100), session(day(-2), 120), session(day(-1), 60), session(day(-1, 18), 60), session(day(0), 30)], calendar: cal)
    expect(s.streak(asOf: day(0), goal: 100) == 3, "3 day streak got \(s.streak(asOf: day(0), goal: 100))")
    expect(s.streak(asOf: day(0), goal: 30) == 4, "today counts when hit")
    expect(s.streak(asOf: day(2), goal: 100) == 0, "broken by gap")
    expect(Stats(sessions: [], calendar: cal).streak(asOf: day(0), goal: 100) == 0, "empty")
    // 1.2 + 7.1 + 1.7 adds up to 9.999... in floating point but must still meet a 10-minute goal.
    let tenths = Stats(sessions: [session(day(0, 9), 1.2), session(day(0, 10), 7.1), session(day(0, 11), 1.7)], calendar: cal)
    expect(tenths.streak(asOf: day(0), goal: 10) == 1, "rounding does not break the streak")
}

test("csv export escapes fields") {
    let csv = CSV.export([session(day(0), 50, label: "Graphs, \"BFS\"")])
    let lines = csv.split(separator: "\n")
    expect(lines.count == 2 && lines[0] == "start,end,minutes,template,label,status", "header")
    expect(lines[1].hasSuffix(",50.0,Deep,\"Graphs, \"\"BFS\"\"\",completed"), String(lines[1]))
}

test("corrupt history recovery and partial settings round trip") {
    let directory = URL(filePath: "build/tests-\(UUID())", directoryHint: .isDirectory)
    let store = DataStore(directory: directory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let garbage = Data("{ not json".utf8)
    try garbage.write(to: store.historyURL)
    expect(store.loadHistory().sessions.isEmpty, "defaults")
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    let backup = files.first { $0.lastPathComponent.hasPrefix("history.corrupt-") }
    expect(backup.flatMap { try? Data(contentsOf: $0) } == garbage, "backup intact")

    // A missing sound uses Glass, but explicit null must stay silent through export.
    try Data(#"{"dailyGoalMinutes": 240, "sound": null, "menuBarStyle": "bogus"}"#.utf8).write(to: store.settingsURL)
    let s = store.loadSettings()
    let data = try store.exportAll(templates: .starter, settings: s, history: History())
    expect(s.dailyGoalMinutes == 240 && s.menuBarStyle == .iconAndTime, "partial settings")
    expect(store.decodeBundle(data)?.settings == s && s.sound == nil, "sound stays off")
}

print(failures == 0 ? "All \(passes) checks passed." : "\(failures) failed, \(passes) passed.")
exit(failures == 0 ? 0 : 1)
