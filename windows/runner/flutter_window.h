#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"
#include "window_maximize.h"
#include "taskbar_player.h"
#include "tray_icon.h"

// Match DynamicIslandSurface's fixed layout and transparent top gutter.
namespace aonia {
inline constexpr int kIslandWidth = 400;
inline constexpr int kIslandGap = 12;
inline constexpr int kIslandHeight = 194 + kIslandGap;
enum class IslandRegion { compact, moving, expanded };
}  // namespace aonia

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project,
                         DWORD player_parent = 0,
                         bool dynamic_island = false);
  virtual ~FlutterWindow();
  bool HandleWorkspaceShortcut(const MSG& message);

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void ApplyPlayerBackdrop(HWND window);
  void StartPlayerResize(HWND window, LRESULT edge);
  void UpdatePlayerResize(HWND window);
  void EndPlayerResize(HWND window, bool restore);
  void NotifyDisplayRefresh(HWND window);

  // The project to run.
  flutter::DartProject project_;
  const DWORD player_parent_;
  const bool dynamic_island_;
  aonia::IslandRegion island_region_ = aonia::IslandRegion::moving;
  bool player_dark_ = false;
  bool player_moving_ = false;
  bool player_resizing_ = false;
  LRESULT player_resize_edge_ = HTNOWHERE;
  POINT player_resize_origin_{};
  RECT player_resize_start_{};
  bool player_native_backdrop_ = false;
  int player_native_corner_dip_ = 44;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> account_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> recognition_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> mv_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> verify_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> network_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> notification_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> display_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;
  std::unique_ptr<TaskbarPlayer> taskbar_player_;
  std::unique_ptr<TrayIcon> tray_;
  aonia::FullscreenFrame player_frame_;
  HMONITOR last_monitor_ = nullptr;
  bool fullscreen_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
