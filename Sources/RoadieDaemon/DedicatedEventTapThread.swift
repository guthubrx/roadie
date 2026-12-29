import CoreFoundation
import Foundation
import os

/// Boîte `@unchecked Sendable` pour transférer les références CoreFoundation immuables
/// (`CFMachPort`, `CFRunLoop`, `CFRunLoopSource`) sous verrou en mode Swift 6 strict.
struct SendableCFRef<Value>: @unchecked Sendable {
    let value: Value
}

/// Fil d'exécution dédié haute priorité (`.userInteractive`) hébergeant les sources `CGEventTap`
/// de Roadie (Palier 2, Spec 177).
///
/// Isoler les `CGEventTap` hors de `CFRunLoopGetMain()` garantit qu'un ralentissement transitoire
/// sur `@MainActor` (placement AX, dessin AppKit, charge système) ne fige jamais le clavier ni
/// la souris du Mac et ne déclenche plus de désactivation macOS (`tapDisabledByTimeout`).
public final class DedicatedEventTapThread: @unchecked Sendable {
    public static let shared = DedicatedEventTapThread()

    private struct State: @unchecked Sendable {
        var thread: Thread?
        var runLoop: CFRunLoop?
        var keepAliveSource: CFRunLoopSource?
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())

    private init() {}

    /// Ajoute une source `CFRunLoopSource` (ex. `CFMachPortCreateRunLoopSource`) sur le fil dédié.
    @discardableResult
    func addSource(_ source: CFRunLoopSource) -> Bool {
        guard let runLoop = ensureRunLoop() else { return false }
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CFRunLoopWakeUp(runLoop)
        return true
    }

    /// Retire proprement une source du fil dédié.
    func removeSource(_ source: CFRunLoopSource) {
        let runLoop = lock.withLock { $0.runLoop.map(SendableCFRef.init) }?.value
        guard let runLoop else { return }
        CFRunLoopRemoveSource(runLoop, source, .commonModes)
        CFRunLoopWakeUp(runLoop)
    }

    /// Arrête proprement le fil dédié à l'extinction du daemon.
    public func stop() {
        let stopped: SendableCFRef<(CFRunLoop?, CFRunLoopSource?)> = lock.withLock { s in
            let pair = (s.runLoop, s.keepAliveSource)
            s.runLoop = nil
            s.keepAliveSource = nil
            s.thread = nil
            return SendableCFRef(value: pair)
        }
        if let runLoop = stopped.value.0, let keepAlive = stopped.value.1 {
            CFRunLoopRemoveSource(runLoop, keepAlive, .commonModes)
            CFRunLoopSourceInvalidate(keepAlive)
            CFRunLoopStop(runLoop)
        }
    }

    public var isRunning: Bool {
        lock.withLock { $0.runLoop != nil }
    }

    private func ensureRunLoop() -> CFRunLoop? {
        if let existing = lock.withLock({ $0.runLoop.map(SendableCFRef.init) })?.value {
            return existing
        }
        let ready = DispatchSemaphore(value: 0)
        let started: Bool = lock.withLock { s in
            guard s.thread == nil else { return false }
            let thread = Thread { [weak self] in
                let rl = CFRunLoopGetCurrent()!
                var context = CFRunLoopSourceContext()
                let keepAlive = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context)!
                CFRunLoopAddSource(rl, keepAlive, .commonModes)
                let boxedRL = SendableCFRef(value: rl)
                let boxedKA = SendableCFRef(value: keepAlive)
                self?.lock.withLock { state in
                    state.runLoop = boxedRL.value
                    state.keepAliveSource = boxedKA.value
                }
                ready.signal()
                CFRunLoopRun()
            }
            thread.name = "com.roadie.event-tap"
            thread.qualityOfService = .userInteractive
            s.thread = thread
            thread.start()
            return true
        }
        if started {
            _ = ready.wait(timeout: .now() + 2.0)
        } else {
            let deadline = CFAbsoluteTimeGetCurrent() + 2.0
            while lock.withLock({ $0.runLoop == nil }) && CFAbsoluteTimeGetCurrent() < deadline {
                usleep(1_000)
            }
        }
        return lock.withLock { $0.runLoop.map(SendableCFRef.init) }?.value
    }
}
