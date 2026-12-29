import AppKit
import QuartzCore

/// Dice si una lista se está moviendo y a qué velocidad, y avisa mientras quede algo por completar.
///
/// - Rápido: la fila es un lugar reservado; no se escribe ni se pide nada que vaya a pasar de largo.
/// - Lento: se lee, así que muestra los datos en una fila liviana.
/// - Quieta: se completan las filas a la vista, de a poco, para que volver a desplazar responda enseguida.
@MainActor
final class ScrollMotion {
    static let restDelay: CFTimeInterval = 0.08
    /// Puntos por segundo. Alrededor de 50 filas: más rápido que eso no se llega a leer un título.
    static let fastSpeed: CGFloat = 3_000
    static let readableSpeed: CGFloat = 2_000

    private(set) var isMoving = false { didSet { if oldValue, !isMoving { onRest?() } } }
    private(set) var isFast = false { didSet { if oldValue != isFast { onFastChange?(isFast) } } }
    private(set) var speed: CGFloat = 0
    /// Se llama unas 60 veces por segundo; devuelve si queda trabajo para cuando la lista está quieta.
    var onStep: (() -> Bool)?
    var onFastChange: ((Bool) -> Void)?
    var onRest: (() -> Void)?

    /// Última posición de cada área desplazable: una fila horizontal dentro de una página se mide por separado.
    private struct Source { var offset: CGPoint; var time: CFTimeInterval }
    private var sources: [ObjectIdentifier?: Source] = [:]
    private var lastChange: CFTimeInterval = 0
    private var timer: Timer?

    /// Un salto suelto (volver a una página, una tecla) no es desplazar: la lista se completa como siempre, salvo que
    /// sea de más de una pantalla, donde completar todas las filas a la vez trabaría la app.
    func moved(to offset: CGPoint, viewport: CGSize, source: ObjectIdentifier? = nil, now: CFTimeInterval = CACurrentMediaTime()) {
        guard let previous = sources[source] else { sources[source] = Source(offset: offset, time: now); return }
        let x = abs(offset.x - previous.offset.x), y = abs(offset.y - previous.offset.y)
        let distance = max(x, y)
        guard distance >= 0.5 else { return }
        let elapsed = now - previous.time
        sources[source] = Source(offset: offset, time: now)
        let continues = elapsed < Self.restDelay
        guard continues || x > viewport.width || y > viewport.height else { return }
        lastChange = now
        if continues {
            let current = distance / max(elapsed, 1 / 240)
            speed = isMoving ? speed * 0.7 + current * 0.3 : current * 0.3
            isFast = speed > (isFast ? Self.readableSpeed : Self.fastSpeed)
        }
        isMoving = true
        schedule()
    }

    func moved(to offset: CGFloat, viewport: CGFloat, now: CFTimeInterval = CACurrentMediaTime()) {
        moved(to: CGPoint(x: 0, y: offset), viewport: CGSize(width: .infinity, height: viewport), now: now)
    }

    /// Completa lo que quedó liviano aunque nadie haya desplazado (por ejemplo, cuando llega una página).
    func schedule() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func step(now: CFTimeInterval = CACurrentMediaTime()) {
        if isMoving, now - lastChange >= Self.restDelay {
            isFast = false
            speed = 0
            isMoving = false
            if sources.count > 24 { sources.removeAll() }
        }
        let pending = onStep?() ?? false
        if !isMoving, !pending { stop() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isFast = false
        speed = 0
        isMoving = false
    }
}
