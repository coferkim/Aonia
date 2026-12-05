#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"
#include "taskbar_player.h"
#include "tray_icon.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project, DWORD player_parent = 0);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void UpdatePlayerRegion(HWND window);
  void PaintPlayerOverlay(HWND window);
  void TrackPlayerOverlay(HWND window);
  void ApplyPlayerBackdrop(HWND window);
  void NotifyDisplayRefresh(HWND window);

  // The project to run.
  flutter::DartProject project_;
  const DWORD player_parent_;
  int player_corner_dip_ = 0;
  SIZE region_size_{};
  int region_radius_ = -1;

  // Anti-aliased corner overlay: a layered, click-through window that hovers
  // over the player and paints the outer ~1px of the rounded-corner edge with
  // per-pixel alpha. SetWindowRgn (inset by 1px) provides the hard shape; this
  // overlay supplies the smooth edge the 1-bit region cannot produce.
  HWND overlay_ = nullptr;
  SIZE overlay_size_{};
  int overlay_radius_ = -1;
  uint32_t overlay_tl_ = 0x72ffffff, overlay_br_ = 0x38ffffff;
  bool overlay_colors_dirty_ = false;
  bool player_dark_ = false;
  bool player_moving_ = false;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> account_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> recognition_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> network_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> display_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;
  std::unique_ptr<TaskbarPlayer> taskbar_player_;
  std::unique_ptr<TrayIcon> tray_;
  WINDOWPLACEMENT placement_{sizeof(WINDOWPLACEMENT)};
  HMONITOR last_monitor_ = nullptr;
  bool fullscreen_ = false;
  LONG_PTR stored_style_ = 0;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
