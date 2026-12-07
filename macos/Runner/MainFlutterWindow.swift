import Carbon
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var desktop: FlutterMethodChannel?
  private var tray: NSStatusItem?
  private var keyboardHandler: EventHandlerRef?
  private var shortcuts: [UInt32: (ref: EventHotKeyRef, id: String)] = [:]
  private var pressed: Set<UInt32> = []
  private var nextKeyId: UInt32 = 0
  private var keepRunning = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    let channel = FlutterMethodChannel(
      name: "pepeunit/desktop",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    desktop = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }

    super.awakeFromNib()
    delegate = self
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if !keepRunning { return true }
    sender.orderOut(nil)
    return false
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "setup":
      keepRunning = true
      installStatusItem()
      installKeyboardHandler()
      result("native")
    case "bindings":
      guard let bindings = call.arguments as? [String: String] else {
        result(FlutterError(code: "bindings", message: "Expected a shortcut map", details: nil))
        return
      }
      result(register(bindings))
    case "show":
      NSApp.activate(ignoringOtherApps: true)
      if isMiniaturized { deminiaturize(nil) }
      makeKeyAndOrderFront(nil)
      result(nil)
    case "quit":
      keepRunning = false
      result(nil)
      DispatchQueue.main.async { NSApp.terminate(nil) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func installStatusItem() {
    guard tray == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let button = item.button {
      let icon = NSApp.applicationIconImage.copy() as? NSImage
      icon?.size = NSSize(width: 18, height: 18)
      button.image = icon
      button.toolTip = "Pepeunit"
      button.setAccessibilityLabel("Pepeunit")
      button.target = self
      button.action = #selector(openControl)
    }
    tray = item
  }

  @objc private func openControl() {
    desktop?.invokeMethod("open", arguments: nil)
  }

  private func installKeyboardHandler() {
    guard keyboardHandler == nil else { return }
    let events = [
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
    ]
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context -> OSStatus in
        guard let event = event, let context = context else { return OSStatus(eventNotHandledErr) }
        let window = Unmanaged<MainFlutterWindow>.fromOpaque(context).takeUnretainedValue()
        return window.handleShortcut(event)
      },
      UInt32(events.count),
      events,
      Unmanaged.passUnretained(self).toOpaque(),
      &keyboardHandler
    )
  }

  private func handleShortcut(_ event: EventRef) -> OSStatus {
    var key = EventHotKeyID()
    let status = GetEventParameter(
      event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
      nil, UInt32(MemoryLayout<EventHotKeyID>.size), nil, &key
    )
    guard status == noErr, key.signature == Self.shortcutSignature,
          let shortcut = shortcuts[key.id] else { return OSStatus(eventNotHandledErr) }
    if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
      pressed.remove(key.id)
    } else if pressed.insert(key.id).inserted {
      desktop?.invokeMethod("shortcut", arguments: shortcut.id)
    }
    return noErr
  }

  private func register(_ bindings: [String: String]) -> [String] {
    clearShortcuts()
    guard keyboardHandler != nil else { return Array(bindings.keys) }
    return bindings.compactMap { id, chord in
      var components = chord.split(separator: "+").map(String.init)
      guard let name = components.popLast(), let key = Self.keyCodes[name] else { return id }
      var modifiers: UInt32 = 0
      for part in components {
        switch part {
        case "Ctrl": modifiers |= UInt32(controlKey)
        case "Alt": modifiers |= UInt32(optionKey)
        case "Shift": modifiers |= UInt32(shiftKey)
        case "Meta": modifiers |= UInt32(cmdKey)
        default: return id
        }
      }
      guard modifiers != 0 else { return id }
      nextKeyId &+= 1
      let keyId = EventHotKeyID(signature: Self.shortcutSignature, id: nextKeyId)
      var reference: EventHotKeyRef?
      let status = RegisterEventHotKey(
        UInt32(key), modifiers, keyId, GetApplicationEventTarget(), 0, &reference
      )
      guard status == noErr, let reference = reference else { return id }
      shortcuts[nextKeyId] = (reference, id)
      return nil
    }
  }

  private func clearShortcuts() {
    for shortcut in shortcuts.values { UnregisterEventHotKey(shortcut.ref) }
    shortcuts.removeAll()
    pressed.removeAll()
  }

  deinit {
    clearShortcuts()
    if let keyboardHandler = keyboardHandler { RemoveEventHandler(keyboardHandler) }
    if let tray = tray { NSStatusBar.system.removeStatusItem(tray) }
  }

  private static let shortcutSignature: OSType = 0x50655065

  private static let keyCodes = [
    "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D,
    "E": kVK_ANSI_E, "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H,
    "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
    "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P,
    "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
    "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
    "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z,
    "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
    "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
    "SPACE": kVK_Space, "TAB": kVK_Tab, "ESC": kVK_Escape, "ENTER": kVK_Return,
    "DELETE": kVK_ForwardDelete, "LEFT": kVK_LeftArrow, "RIGHT": kVK_RightArrow,
    "UP": kVK_UpArrow, "DOWN": kVK_DownArrow,
    "F1": kVK_F1, "F2": kVK_F2, "F3": kVK_F3, "F4": kVK_F4, "F5": kVK_F5,
    "F6": kVK_F6, "F7": kVK_F7, "F8": kVK_F8, "F9": kVK_F9, "F10": kVK_F10,
    "F11": kVK_F11, "F12": kVK_F12,
  ]
}
