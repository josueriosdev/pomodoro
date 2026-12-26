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
let deep = Template(name: "Deep", focus: 50, short: 10, long: 30, rounds: 3)

func phases(_ events: [TimerEvent]) -> [Phase] {
    events.compactMap { if case let .phaseEnded(_, next, _) = $0 { return next } else { return nil } }
}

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
        let ev = e.tick(at: now, auto: manual)
        expect(ev.count >= 1, "phase ended")
        order.append(e.phase)
    }
    expect(order == [.focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak, .focus, .shortBreak], "order was \(order)")
}

test("round text counts within cycle") {
    var e = TimerEngine(template: deep)
    expect(e.roundText == "round 1 of 3", e.roundText)
    _ = e.skip(at: t0, auto: manual)
    expect(e.roundText == "round 1 of 3", "break keeps round: \(e.roundText)")
    _ = e.skip(at: t0, auto: manual)
    expect(e.roundText == "round 2 of 3", e.roundText)
}

test("no long break when rounds is 0") {
    var e = TimerEngine(template: Template(name: "Long", focus: 90, short: 20, long: 0, rounds: 0))
    var seen: [Phase] = []
    for _ in 0..<10 { _ = e.skip(at: t0, auto: manual); seen.append(e.phase) }
    expect(!seen.contains(.longBreak), "never long break")
    expect(e.roundText == "round 6", e.roundText)
}

test("long break minutes 0 falls back to short break") {
    var e = TimerEngine(template: Template(name: "x", focus: 25, short: 5, long: 0, rounds: 2))
    _ = e.skip(at: t0, auto: manual); _ = e.skip(at: t0, auto: manual); _ = e.skip(at: t0, auto: manual)
    expect(e.phase == .shortBreak, "short break, got \(e.phase)")
    _ = e.skip(at: t0, auto: manual)
    expect(e.roundText == "round 1 of 2", "cycle restarted: \(e.roundText)")
}

test("start, pause, resume keeps remaining time") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    expect(e.isRunning, "running")
    e.pause(at: t0.addingTimeInterval(600))
    expect(e.remaining(at: t0.addingTimeInterval(5000)) == 2400, "paused remaining frozen")
    e.start(at: t0.addingTimeInterval(9000))
    expect(e.remaining(at: t0.addingTimeInterval(9060)) == 2340, "resumed")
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

test("skip with auto-start starts next phase now") {
    var e = TimerEngine(template: deep)
    let ev = e.skip(at: t0, auto: autoAll)
    expect(logs(ev).isEmpty, "unstarted focus not logged")
    expect(e.isRunning && e.remaining(at: t0.addingTimeInterval(60)) == 540, "break running")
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

test("natural completion logs completed session") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let ev = e.tick(at: t0.addingTimeInterval(3000), auto: manual)
    expect(logs(ev).count == 1 && logs(ev)[0].completed && logs(ev)[0].seconds == 3000, "completed 50")
    expect(e.tick(at: t0.addingTimeInterval(2999), auto: manual).isEmpty, "no double tick")
}

test("sleep catch-up with auto-start chains phases from end times") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let wake = t0.addingTimeInterval(3000 + 600 + 3000 + 100)
    let ev = e.tick(at: wake, auto: autoAll)
    expect(logs(ev).count == 2 && logs(ev).allSatisfy { $0.completed }, "two focus sessions logged")
    expect(phases(ev) == [.shortBreak, .focus, .shortBreak], "phases \(phases(ev))")
    expect(e.phase == .shortBreak && e.remaining(at: wake) == 500, "500s left in break: \(e.remaining(at: wake))")
    if case let .focusEnded(_, end, _, _) = ev[0] { expect(end == t0.addingTimeInterval(3000), "end stamped at real end") }
}

test("sleep catch-up without auto-start stops at next phase") {
    var e = TimerEngine(template: deep)
    e.start(at: t0)
    let ev = e.tick(at: t0.addingTimeInterval(20_000), auto: manual)
    expect(logs(ev).count == 1, "one session")
    expect(e.phase == .shortBreak && !e.isRunning && e.remaining(at: t0) == 600, "waiting for break")
}

test("template change keeps running phase, refreshes idle one") {
    var e = TimerEngine(template: deep)
    e.setTemplate(Template(name: "c", focus: 25, short: 5, long: 15, rounds: 4))
    expect(e.remaining(at: t0) == 1500 && e.roundText == "round 1 of 4", "idle refresh")
    e.start(at: t0)
    e.setTemplate(deep)
    expect(e.remaining(at: t0) == 1500, "running phase unchanged")
}

let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; c.firstWeekday = 2; return c }()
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
}

test("recent labels and grouping") {
    let s = Stats(sessions: [session(day(0, 9), 50, label: "Algorithms"), session(day(0, 10), 50, label: "algorithms"), session(day(1), 25, label: "OS"), session(day(1, 13), 5)], calendar: cal)
    expect(s.recentLabels() == ["OS", "algorithms"], "\(s.recentLabels())")
    expect(s.groupedByDay().map { $0.sessions.count } == [2, 2], "grouped")
}

test("csv export escapes fields") {
    let csv = CSV.export([session(day(0), 50, label: "Graphs, \"BFS\"")])
    let lines = csv.split(separator: "\n")
    expect(lines.count == 2 && lines[0] == "start,end,minutes,template,label,status", "header")
    expect(lines[1].hasSuffix(",50.0,Deep,\"Graphs, \"\"BFS\"\"\",completed"), String(lines[1]))
}

func tempStore() -> DataStore {
    DataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pomodoro-tests-\(UUID().uuidString)"))
}

test("missing files load defaults") {
    let store = tempStore()
    expect(store.loadTemplates().templates.map(\.name) == ["Deep study", "Classic", "Long block"], "starters")
    expect(store.loadTemplates().defaultTemplate.focusMinutes == 50, "deep default")
    expect(store.loadSettings() == Settings(), "default settings")
    expect(store.loadHistory().sessions.isEmpty && store.warnings.isEmpty, "empty history, no warnings")
}

test("corrupt history falls back without losing the file") {
    let store = tempStore()
    let garbage = Data("{ not json".utf8)
    try garbage.write(to: store.historyURL)
    let h = store.loadHistory()
    expect(h.sessions.isEmpty, "defaults")
    expect(store.warnings.count == 1, "warned")
    let files = try FileManager.default.contentsOfDirectory(atPath: store.directory.path)
    let backup = files.first { $0.hasPrefix("history.corrupt-") }
    expect(backup != nil, "backup kept: \(files)")
    if let backup { expect((try? Data(contentsOf: store.directory.appendingPathComponent(backup))) == garbage, "backup intact") }
}

test("partial settings keep known values") {
    let store = tempStore()
    try Data(#"{"dailyGoalMinutes": 240, "sound": null, "menuBarStyle": "bogus"}"#.utf8).write(to: store.settingsURL)
    let s = store.loadSettings()
    expect(s.dailyGoalMinutes == 240 && s.sound == nil && s.menuBarStyle == .iconAndTime && s.autoStartBreaks, "merged")
}

test("round trip save and load") {
    let store = tempStore()
    var lib = TemplateLibrary.starter
    lib.templates[1].focusMinutes = 30
    lib.defaultID = lib.templates[1].id
    store.save(lib)
    store.save(History(sessions: [session(day(0), 50, label: "OS")]))
    expect(store.loadTemplates() == lib, "templates")
    expect(store.loadHistory().sessions.first?.label == "OS", "history")
    let bundle = store.exportAll(templates: lib, settings: Settings(), history: store.loadHistory())!
    expect(store.decodeBundle(bundle)?.history.sessions.count == 1, "export bundle")
}

print(failures == 0 ? "All \(passes) checks passed." : "\(failures) failed, \(passes) passed.")
exit(failures == 0 ? 0 : 1)
