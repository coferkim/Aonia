#pragma once

#include <windows.h>
#include <shellapi.h>
#include <string>

class TrayIcon {
 public:
  explicit TrayIcon(HWND window);
  ~TrayIcon();
  bool Handle(UINT message, WPARAM wparam, LPARAM lparam);
  void Restore();
  void Quit();
  void Notify(const std::wstring& title, const std::wstring& body);

 private:
  bool Add();
  void Menu(POINT position);
  NOTIFYICONDATAW icon_{};
  UINT explorer_created_ = 0;
  bool installed_ = false, hiding_ = false, quitting_ = false;
};
