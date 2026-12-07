#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <map>
#include <memory>
#include <string>

#include "win32_window.h"
#include <shellapi.h>

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void AddTrayIcon(HWND window);
  void ClearShortcuts(HWND window);
  flutter::EncodableList RegisterShortcuts(HWND window,
                                          const flutter::EncodableMap& bindings);

  bool desktop_ready_ = false;
  bool tray_ready_ = false;
  NOTIFYICONDATAW tray_{};
  UINT taskbar_created_ = 0;
  int next_shortcut_ = 0;
  std::map<int, std::string> shortcuts_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> desktop_;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
