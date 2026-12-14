import Carbon.HIToolbox
import Cocoa
import Foundation

/// Manages global hotkeys via CGEvent tap (FN hold for dictation, Control+FN hold for notes, Option+Space)
///
/// The tap runs on its own thread, never the main thread. A session tap sits in
/// front of every keystroke on the Mac: while its callback is blocked the whole
/// system's keyboard waits, and macOS eventually disables the tap (FN then does
/// nothing until the watchdog re-enables it). Voicr's main thread can be busy
/// for seconds, so the tap must not depend on it. FN state is confined to the
/// tap thread; every callback is delivered on the main thread.
class HotKeyManager {
    static let shared = HotKeyManager()

    private(set) var isSetup = false

    // Event tap for FN key + Option+Space
    private let tapThread = EventTapThread()
    private lazy var tapRunLoop: CFRunLoop = tapThread.startAndWait()
    /// Set on the main thread, read on the tap thread to re-enable the tap.
    private let tapLock = NSLock()
    private var lockedEventTap: CFMachPort?
    private var eventTap: CFMachPort? {
        get { tapLock.lock(); defer { tapLock.unlock() }; return lockedEventTap }
        set { tapLock.lock(); defer { tapLock.unlock() }; lockedEventTap = newValue }
    }
    private var runLoopSource: CFRunLoopSource?
    private var tapWatchdogTimer: Timer?

    // FN key state (tap thread only)
    private var fnKeyPressed = false
    private var fnHoldTimer: CFRunLoopTimer?
    private var fnHoldConfirmed = false

    // Debouncing
    private var lastFnKeyDownTime: Date?
    private var lastFnKeyUpTime: Date?
    private let debounceInterval: TimeInterval = 0.1 // 100ms

    // Hold detection
    private let holdThreshold: TimeInterval = 0.3 // 300ms to confirm hold

    // Control+FN for note mode
    private var controlHeld = false
    private var isNoteMode = false

    // Callbacks (always invoked on the main thread)
    var onOptionSpace: (() -> Void)?
    var onFnKeyDown: (() -> Void)?
    var onFnKeyUp: (() -> Void)?
    var onNoteModeDown: (() -> Void)?
    var onNoteModeUp: (() -> Void)?
    /// Fires for every unmodified printable keystroke (including space, tab, return).
    /// The argument is the Unicode string the key produced (typically one grapheme).
    var onCharacterTyped: ((String) -> Void)?
    /// Fires when a non-character keystroke is seen — modifier shortcuts (Cmd/Control/Opt/FN
    /// combos) or control keys (arrows, escape, delete). Consumers tracking a text
    /// buffer should reset on this signal.
    var onTextInputReset: (() -> Void)?

    private init() {}

    func setup() {
        guard !isSetup else { return }
        isSetup = true
        setupEventTap()
        startTapWatchdog()
        Log.hotkey.info("HotKeyManager setup complete")
    }

    deinit {
        cleanup()
    }

    // MARK: - Event Tap (FN key + Option+Space)

    private func setupEventTap() {
        guard AXIsProcessTrusted() else {
            Log.hotkey.info("HotKeyManager: Accessibility not granted, skipping FN key event tap")
            return
        }

        let eventMask = (1 << CGEventType.flagsChanged.rawValue)
                      | (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { proxy, type, event, refcon in
                guard let refcon = refcon else { return Unmanaged.passRetained(event) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Log.hotkey.error("HotKeyManager: Failed to create event tap")
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        if let source = runLoopSource {
            CFRunLoopAddSource(tapRunLoop, source, .commonModes)
            CFRunLoopWakeUp(tapRunLoop)
            CGEvent.tapEnable(tap: tap, enable: true)
            Log.hotkey.info("HotKeyManager: FN key event tap active")
        }
    }

    /// Try to set up the event tap (call after Accessibility permission is granted)
    func setupEventTapIfNeeded() {
        guard eventTap == nil, AXIsProcessTrusted() else { return }
        setupEventTap()
        // Make sure the watchdog is running — cleanup() may have stopped it.
        if tapWatchdogTimer == nil {
            startTapWatchdog()
        }
        isSetup = true
    }

    // MARK: - FN Key Event Handling (tap thread)

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        // Re-enable the tap if macOS disabled it (callback too slow, or system decision).
        // Without this, the FN key silently stops working after the first timeout.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.hotkey.warning("Event tap disabled by system (\(type == .tapDisabledByTimeout ? "timeout" : "user input")) — re-enabling")
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return nil
        }

        // keyDown detection
        if type == .keyDown {
            // If FN is held and hold timer hasn't fired yet, a key was pressed
            // while using FN as a modifier (e.g. FN+F1) — cancel Voicr trigger
            if fnKeyPressed && !fnHoldConfirmed {
                cancelHoldTimer()
            }

            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            let isOptionOnly = flags.contains(.maskAlternate)
                && !flags.contains(.maskCommand)
                && !flags.contains(.maskControl)
                && !flags.contains(.maskShift)

            if keyCode == Int64(kVK_Space) && isOptionOnly {
                DispatchQueue.main.async { [weak self] in
                    self?.onOptionSpace?()
                }
                return nil // consume the event
            }

            // Snippet engine support: forward character events for text expansion.
            // Modifier-bearing keystrokes (Cmd/Control/Opt/FN) and control keys
            // (arrows, escape, etc.) signal a text-buffer reset rather than
            // a typed character.
            let hasCommand = flags.contains(.maskCommand)
            let hasControl = flags.contains(.maskControl)
            let hasOption = flags.contains(.maskAlternate)
            let hasFn = flags.contains(.maskSecondaryFn)

            if hasCommand || hasControl || hasOption || hasFn {
                DispatchQueue.main.async { [weak self] in
                    self?.onTextInputReset?()
                }
                return Unmanaged.passRetained(event)
            }

            var length = 0
            var chars = [UniChar](repeating: 0, count: 8)
            event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &chars)

            if length > 0 {
                let string = String(utf16CodeUnits: chars, count: length)
                let allPrintable = string.unicodeScalars.allSatisfy { scalar in
                    scalar.value >= 0x20
                        || scalar.value == 0x09
                        || scalar.value == 0x0A
                        || scalar.value == 0x0D
                }
                if allPrintable {
                    DispatchQueue.main.async { [weak self] in
                        self?.onCharacterTyped?(string)
                    }
                    return Unmanaged.passRetained(event)
                }
            }

            DispatchQueue.main.async { [weak self] in
                self?.onTextInputReset?()
            }
            return Unmanaged.passRetained(event)
        }

        guard type == .flagsChanged else {
            return Unmanaged.passRetained(event)
        }

        let flags = event.flags
        let fnPressed = flags.contains(.maskSecondaryFn)
        let now = Date()

        // Track Control key state
        controlHeld = flags.contains(.maskControl)

        if fnPressed && !fnKeyPressed {
            // FN key just pressed — check debounce
            if let lastDown = lastFnKeyDownTime,
               now.timeIntervalSince(lastDown) < debounceInterval {
                return Unmanaged.passRetained(event)
            }
            fnKeyPressed = true
            fnHoldConfirmed = false
            lastFnKeyDownTime = now

            // Start hold timer — check Control at fire time to decide mode.
            // It runs on this thread's run loop, so FN state stays confined here.
            cancelHoldTimer()
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + holdThreshold,
                0, 0, 0
            ) { [weak self] _ in
                self?.holdThresholdReached()
            }
            fnHoldTimer = timer
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)

        } else if !fnPressed && fnKeyPressed {
            // FN key just released — check debounce
            if let lastUp = lastFnKeyUpTime,
               now.timeIntervalSince(lastUp) < debounceInterval {
                return Unmanaged.passRetained(event)
            }
            fnKeyPressed = false
            lastFnKeyUpTime = now

            // Cancel hold timer if it hasn't fired yet (quick tap)
            cancelHoldTimer()

            if fnHoldConfirmed {
                // Recording was started — fire the appropriate up callback
                fnHoldConfirmed = false
                let noteMode = isNoteMode
                isNoteMode = false
                DispatchQueue.main.async { [weak self] in
                    if noteMode {
                        self?.onNoteModeUp?()
                    } else {
                        self?.onFnKeyUp?()
                    }
                }
            }
            isNoteMode = false
        }

        return Unmanaged.passRetained(event)
    }

    /// FN has been held past the threshold (tap thread).
    private func holdThresholdReached() {
        fnHoldTimer = nil
        guard fnKeyPressed else { return }
        fnHoldConfirmed = true
        isNoteMode = controlHeld
        let noteMode = isNoteMode
        DispatchQueue.main.async { [weak self] in
            if noteMode {
                self?.onNoteModeDown?()
            } else {
                self?.onFnKeyDown?()
            }
        }
    }

    private func cancelHoldTimer() {
        if let timer = fnHoldTimer {
            CFRunLoopTimerInvalidate(timer)
        }
        fnHoldTimer = nil
    }

    // MARK: - Tap Watchdog

    /// Defensive safety net: every 30s, ensure the tap is enabled. This is a no-op if
    /// the tap is already healthy, but recovers from any state where we missed a
    /// tap-disabled event.
    private func startTapWatchdog() {
        tapWatchdogTimer?.invalidate()
        tapWatchdogTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            guard let self = self, let tap = self.eventTap else { return }
            if !CGEvent.tapIsEnabled(tap: tap) {
                Log.hotkey.warning("Watchdog: event tap was disabled — re-enabling")
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        }
    }

    // MARK: - Permission Check

    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options: NSDictionary = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ]
        AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Cleanup

    func cleanup() {
        tapWatchdogTimer?.invalidate()
        tapWatchdogTimer = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(tapRunLoop, source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isSetup = false
    }
}

/// Hosts the event tap's run loop, so keystrokes are handled even while the
/// main thread is busy.
private final class EventTapThread: Thread {
    private let ready = DispatchSemaphore(value: 0)
    private var runLoop: CFRunLoop?

    override init() {
        super.init()
        name = "pro.voicr.desktop.hotkeys"
        qualityOfService = .userInteractive
    }

    override func main() {
        runLoop = CFRunLoopGetCurrent()
        // A run loop with no sources returns immediately; the port keeps it
        // alive while the tap source is added and removed.
        RunLoop.current.add(NSMachPort(), forMode: .default)
        ready.signal()
        while true {
            RunLoop.current.run(mode: .default, before: .distantFuture)
        }
    }

    /// Starts the thread and returns its run loop once it is running.
    func startAndWait() -> CFRunLoop {
        start()
        ready.wait()
        return runLoop!
    }
}
