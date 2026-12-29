import AppKit
import Darwin
import QuartzCore

/// Banco de scroll dentro de la app real. Sólo existe en el laboratorio aislado (`SIDEB_HOME_LAB=1`) y sólo corre si
/// `SIDEB_SCROLL_LAB` trae páginas separadas por comas: `playlist:VL…`, `album:MPRE…`, `artist:UC…`, `home`, `explore`,
/// `search:texto`. Con `x:` adelante mide la fila horizontal más larga de esa página. Desplaza cada página a velocidades fijas y anota cuadros perdidos y trabajo del hilo principal.
/// No registra títulos, cuentas ni pistas.
@MainActor
enum ScrollLab {
    struct Sample: Codable {
        let page: String
        let pointsPerSecond: Int
        let frames: Int
        let seconds: Double
        let framesPerSecond: Double
        let refreshHz: Double
        /// Tiempo de pantalla repetida por cada segundo de scroll (0 = ningún cuadro perdido).
        let hitchMsPerSecond: Double
        let busyP50: Double
        let busyP95: Double
        let busyMax: Double
        let documentHeight: Int
        let rows: Int
        /// Milisegundos entre frenar y leer todas las canciones a la vista, y hasta que todas son interactivas.
        let readableMs: Double?
        let settleMs: Double?
        let visible: Bool
    }

    private static var environment: [String: String] { ProcessInfo.processInfo.environment }
    private static var started = false
    static var isRequested: Bool { HomeLabConfiguration.enabled && environment["SIDEB_SCROLL_LAB"]?.isEmpty == false }

    static func runIfRequested(router: NavigationRouter) async {
        guard isRequested, !started, let script = environment["SIDEB_SCROLL_LAB"] else { return }
        started = true
        let speeds = (environment["SIDEB_SCROLL_LAB_SPEEDS"] ?? "1500,6000,15000,40000").split(separator: ",").compactMap { Int($0) }
        let seconds = Double(environment["SIDEB_SCROLL_LAB_SECONDS"] ?? "") ?? 2.5
        var samples: [Sample] = []
        try? await Task.sleep(for: .seconds(2.5))
        for page in script.split(separator: ",").map(String.init) {
            router.navigate(to: destination(page))
            guard var scroll = await readyScrollView() else {
                print("[ScrollLab] \(page): sin contenido desplazable"); continue
            }
            let isHorizontal = page.hasPrefix("x:")
            if isHorizontal {
                let rows = allScrollViews(in: scroll).filter { $0 !== scroll && documentWidth($0) > $0.contentView.bounds.width * 1.2 }
                guard let row = rows.max(by: { documentWidth($0) < documentWidth($1) }) else {
                    print("[ScrollLab] \(page): sin filas horizontales"); continue
                }
                scroll = row
            }
            try? await Task.sleep(for: .seconds(1.5))
            // Una ventana tapada recibe menos cuadros: se trae al frente sin robar el foco.
            scroll.window?.orderFrontRegardless()
            for speed in speeds {
                let run = ScrollLabRun(scroll: scroll, isHorizontal: isHorizontal, pointsPerSecond: Double(speed), seconds: seconds)
                let sample = await run.start(page: page)
                samples.append(sample)
                print(String(format: "[ScrollLab] %@ %6d pt/s  %5.1f fps de %.0f  hitch %6.1f ms/s  hilo p50 %5.2f p95 %5.2f max %6.1f ms  alto %d filas %d  datos %@  completa %@  visible %@",
                             page, speed, sample.framesPerSecond, sample.refreshHz, sample.hitchMsPerSecond, sample.busyP50, sample.busyP95,
                             sample.busyMax, sample.documentHeight, sample.rows, sample.readableMs.map { String(format: "%.0f ms", $0) } ?? "-",
                             sample.settleMs.map { String(format: "%.0f ms", $0) } ?? "-", sample.visible ? "sí" : "no"))
                fflush(stdout)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        if let path = environment["SIDEB_SCROLL_LAB_OUT"], let data = try? JSONEncoder().encode(samples) {
            try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
        // Salida directa: el laboratorio no guarda sesión ni cola.
        if environment["SIDEB_SCROLL_LAB_STAY"] != "1" { Darwin.exit(0) }
    }

    private static func destination(_ page: String) -> PageDestination {
        let page = page.hasPrefix("x:") ? String(page.dropFirst(2)) : page
        let parts = page.split(separator: ":", maxSplits: 1).map(String.init)
        let value = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "playlist": return .playlist(browseId: value)
        case "album": return .album(browseId: value)
        case "artist": return .artist(browseId: value)
        case "search": return .search(query: value)
        case "explore": return .explore(.discover)
        default: return .home
        }
    }

    /// El área desplazable visible más grande, cuando su contenido dejó de crecer.
    private static func readyScrollView() async -> NSScrollView? {
        var last: (view: NSScrollView, height: CGFloat)?
        var stable = 0
        for _ in 0..<80 {
            try? await Task.sleep(for: .milliseconds(250))
            let candidates = NSApp.windows.compactMap(\.contentView).flatMap(scrollViews)
                .filter { $0.window?.isVisible == true && !$0.isHiddenOrHasHiddenAncestor && $0.bounds.width > 420 }
            guard let view = candidates.max(by: { documentHeight($0) * $0.bounds.width < documentHeight($1) * $1.bounds.width }),
                  documentHeight(view) > view.contentView.bounds.height * 1.5 else { continue }
            let height = documentHeight(view)
            stable = last?.view === view && last?.height == height ? stable + 1 : 0
            last = (view, height)
            if stable >= 3 { return view }
        }
        return last?.view
    }

    static func documentHeight(_ view: NSScrollView) -> CGFloat { view.documentView?.frame.height ?? 0 }
    static func documentWidth(_ view: NSScrollView) -> CGFloat { view.documentView?.frame.width ?? 0 }
    private static func allScrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { [$0 as? NSScrollView].compactMap { $0 } + allScrollViews(in: $0) }
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
    }
}

/// Una pasada a velocidad constante, ida y vuelta, con el puntero simulado sobre la lista.
@MainActor
private final class ScrollLabRun: NSObject {
    private let scroll: NSScrollView
    private let isHorizontal: Bool
    private let pointsPerSecond: Double
    private let seconds: Double
    private var link: CADisplayLink?
    private var observers: [CFRunLoopObserver] = []
    private var wakeTime: Double?
    private var busy: [Double] = []
    private var busyAccumulated = 0.0
    private var stamps: [Double] = []
    private var origin = 0.0
    private var refresh = 1.0 / 120
    private var begin = 0.0
    private var finish: (() -> Void)?

    init(scroll: NSScrollView, isHorizontal: Bool, pointsPerSecond: Double, seconds: Double) {
        self.scroll = scroll; self.isHorizontal = isHorizontal; self.pointsPerSecond = pointsPerSecond; self.seconds = seconds
    }

    func start(page: String) async -> ScrollLab.Sample {
        origin = isHorizontal ? scroll.contentView.bounds.minX : scroll.contentView.bounds.minY
        // El de cierre va último para incluir la confirmación de CoreAnimation, que ocurre en ese mismo punto.
        observers = [
            CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue, true, CFIndex.min) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.wakeTime = CACurrentMediaTime() }
            },
            CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, CFIndex.max) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self, let wake = self.wakeTime else { return }
                    self.busyAccumulated += (CACurrentMediaTime() - wake) * 1000; self.wakeTime = nil
                }
            }
        ].compactMap { $0 }
        for observer in observers { CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes) }
        await withCheckedContinuation { continuation in
            finish = { continuation.resume() }
            let link = scroll.displayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            self.link = link
            link.add(to: .main, forMode: .common)
        }
        for observer in observers { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        let stopped = CACurrentMediaTime()
        let readable = await time(since: stopped) { $0.visibleRowsAreReadable }
        let settle = await time(since: stopped) { $0.visibleRowsAreComplete }
        let gaps = zip(stamps.dropFirst(), stamps).map { $0 - $1 }
        let elapsed = max(0.001, (stamps.last ?? 0) - (stamps.first ?? 0))
        let hitch = gaps.map { max(0, $0 - refresh * 1.25) }.reduce(0, +) * 1000 / elapsed
        let sorted = busy.sorted()
        func percentile(_ value: Double) -> Double { sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * value))] }
        return ScrollLab.Sample(page: page, pointsPerSecond: Int(pointsPerSecond), frames: stamps.count, seconds: elapsed,
                                framesPerSecond: Double(gaps.count) / elapsed, refreshHz: 1 / refresh, hitchMsPerSecond: hitch,
                                busyP50: percentile(0.5), busyP95: percentile(0.95), busyMax: sorted.last ?? 0,
                                documentHeight: Int(ScrollLab.documentHeight(scroll)),
                                rows: (scroll.documentView as? NSTableView)?.numberOfRows ?? 0, readableMs: readable, settleMs: settle,
                                visible: scroll.window?.occlusionState.contains(.visible) == true)
    }

    @objc private func tick(_ link: CADisplayLink) {
        refresh = max(1.0 / 240, link.duration)
        if stamps.isEmpty { begin = link.timestamp } else { busy.append(busyAccumulated) }
        busyAccumulated = 0
        stamps.append(link.timestamp)
        let elapsed = link.timestamp - begin
        guard elapsed < seconds else {
            link.invalidate(); self.link = nil
            finish?(); finish = nil
            return
        }
        // Onda triangular sobre todo el documento: nunca se queda quieto en un extremo.
        let clip = scroll.contentView
        let limit = max(1, Double(isHorizontal ? ScrollLab.documentWidth(scroll) - clip.bounds.width : ScrollLab.documentHeight(scroll) - clip.bounds.height))
        let travelled = (origin + elapsed * pointsPerSecond).truncatingRemainder(dividingBy: limit * 2)
        let offset = travelled <= limit ? travelled : limit * 2 - travelled
        clip.scroll(to: isHorizontal ? NSPoint(x: offset, y: clip.bounds.minY) : NSPoint(x: clip.bounds.minX, y: offset))
        scroll.reflectScrolledClipView(clip)
        // Lo mismo que avisa AppKit cuando desplaza una persona.
        NotificationCenter.default.post(name: NSScrollView.didLiveScrollNotification, object: scroll)
        if let table = scroll.documentView as? NativeTrackTableViewInternal {
            table.updateHover(at: scroll.convert(NSPoint(x: scroll.bounds.midX, y: scroll.bounds.midY), to: nil))
        }
    }

    private func time(since start: Double, until isDone: (NativeTrackTableViewInternal) -> Bool) async -> Double? {
        guard let table = scroll.documentView as? NativeTrackTableViewInternal else { return nil }
        while CACurrentMediaTime() - start < 12 {
            if isDone(table) { return (CACurrentMediaTime() - start) * 1000 }
            try? await Task.sleep(for: .milliseconds(8))
        }
        return nil
    }
}
