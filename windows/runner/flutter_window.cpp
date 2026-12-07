#include "flutter_window.h"

#include <optional>
#include <sstream>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

constexpr UINT kTrayEvent = WM_APP + 1;

UINT VirtualKey(const std::string& value) {
  if (value.size() == 1) {
    char key = value.front();
    return (key >= 'A' && key <= 'Z') || (key >= '0' && key <= '9') ? key : 0;
  }
  static const std::map<std::string, UINT> keys = {
      {"SPACE", VK_SPACE}, {"TAB", VK_TAB}, {"ESC", VK_ESCAPE},
      {"ENTER", VK_RETURN}, {"DELETE", VK_DELETE}, {"LEFT", VK_LEFT},
      {"RIGHT", VK_RIGHT}, {"UP", VK_UP}, {"DOWN", VK_DOWN},
      {"F1", VK_F1}, {"F2", VK_F2}, {"F3", VK_F3}, {"F4", VK_F4},
      {"F5", VK_F5}, {"F6", VK_F6}, {"F7", VK_F7}, {"F8", VK_F8},
      {"F9", VK_F9}, {"F10", VK_F10}, {"F11", VK_F11}, {"F12", VK_F12}};
  const auto found = keys.find(value);
  return found == keys.end() ? 0 : found->second;
}

bool ParseShortcut(const std::string& value, UINT& modifiers, UINT& key) {
  std::istringstream input(value);
  std::string part;
  modifiers = MOD_NOREPEAT;
  while (std::getline(input, part, '+')) {
    if (part == "Ctrl") {
      modifiers |= MOD_CONTROL;
    } else if (part == "Alt") {
      modifiers |= MOD_ALT;
    } else if (part == "Shift") {
      modifiers |= MOD_SHIFT;
    } else if (part == "Meta") {
      modifiers |= MOD_WIN;
    } else {
      if (key != 0) return false;
      key = VirtualKey(part);
      if (key == 0) return false;
    }
  }
  return modifiers != MOD_NOREPEAT && key != 0;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  HWND window = GetHandle();
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  desktop_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "pepeunit/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  desktop_->SetMethodCallHandler([this, window](const auto& call, auto result) {
    if (call.method_name() == "setup") {
      desktop_ready_ = true;
      AddTrayIcon(window);
      result->Success(flutter::EncodableValue("native"));
    } else if (call.method_name() == "bindings") {
      const auto* bindings = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!bindings) {
        result->Error("bindings", "Expected a shortcut map");
        return;
      }
      result->Success(flutter::EncodableValue(RegisterShortcuts(window, *bindings)));
    } else if (call.method_name() == "show") {
      ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
      SetForegroundWindow(window);
      result->Success();
    } else if (call.method_name() == "quit") {
      desktop_ready_ = false;
      result->Success();
      PostMessageW(window, WM_CLOSE, 0, 0);
    } else {
      result->NotImplemented();
    }
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  ClearShortcuts(tray_.hWnd);
  if (tray_ready_) Shell_NotifyIconW(NIM_DELETE, &tray_);
  tray_ready_ = false;
  desktop_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (desktop_ready_ && desktop_) {
    if (message == WM_CLOSE) {
      ShowWindow(hwnd, tray_ready_ ? SW_HIDE : SW_MINIMIZE);
      return 0;
    }
    if (message == taskbar_created_ && taskbar_created_ != 0) {
      AddTrayIcon(hwnd);
      return 0;
    }
    if (message == kTrayEvent && lparam == WM_LBUTTONUP) {
      desktop_->InvokeMethod("open", nullptr);
      return 0;
    }
    if (message == WM_HOTKEY) {
      const auto shortcut = shortcuts_.find(static_cast<int>(wparam));
      if (shortcut != shortcuts_.end()) {
        desktop_->InvokeMethod(
            "shortcut", std::make_unique<flutter::EncodableValue>(shortcut->second));
        return 0;
      }
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::AddTrayIcon(HWND window) {
  tray_.cbSize = sizeof(tray_);
  tray_.hWnd = window;
  tray_.uID = 1;
  tray_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  tray_.uCallbackMessage = kTrayEvent;
  tray_.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(tray_.szTip, L"Pepeunit");
  tray_ready_ = Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
}

void FlutterWindow::ClearShortcuts(HWND window) {
  for (const auto& shortcut : shortcuts_) UnregisterHotKey(window, shortcut.first);
  shortcuts_.clear();
}

flutter::EncodableList FlutterWindow::RegisterShortcuts(
    HWND window, const flutter::EncodableMap& bindings) {
  ClearShortcuts(window);
  flutter::EncodableList failures;
  for (const auto& binding : bindings) {
    const auto* id = std::get_if<std::string>(&binding.first);
    const auto* value = std::get_if<std::string>(&binding.second);
    if (!id || !value) continue;
    UINT modifiers = 0;
    UINT key = 0;
    next_shortcut_ = next_shortcut_ % 0xbfff + 1;
    if (!ParseShortcut(*value, modifiers, key) ||
        !RegisterHotKey(window, next_shortcut_, modifiers, key)) {
      failures.emplace_back(*id);
      continue;
    }
    shortcuts_.emplace(next_shortcut_, *id);
  }
  return failures;
}
