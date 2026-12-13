#include "tray_icon.h"

#include <windowsx.h>
#include "resource.h"

namespace {
constexpr UINT kTray = WM_APP + 73;
constexpr UINT kShow = 1, kQuit = 2;
}

TrayIcon::TrayIcon(HWND window) {
  icon_.cbSize = sizeof(icon_);
  icon_.hWnd = window;
  icon_.uID = 1;
  icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  icon_.uCallbackMessage = kTray;
  icon_.hIcon = LoadIconW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon_.szTip, L"Aonia");
  explorer_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  Add();
}

bool TrayIcon::Add() {
  if (installed_) return true;
  if (!Shell_NotifyIconW(NIM_ADD, &icon_)) return false;
  icon_.uVersion = NOTIFYICON_VERSION_4;
  installed_ = Shell_NotifyIconW(NIM_SETVERSION, &icon_) != FALSE;
  if (!installed_) Shell_NotifyIconW(NIM_DELETE, &icon_);
  return installed_;
}

TrayIcon::~TrayIcon() {
  if (installed_) Shell_NotifyIconW(NIM_DELETE, &icon_);
}

void TrayIcon::Restore() {
  hiding_ = false;
  ShowWindow(icon_.hWnd, IsIconic(icon_.hWnd) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(icon_.hWnd);
}

void TrayIcon::Quit() {
  quitting_ = true;
  PostMessageW(icon_.hWnd, WM_CLOSE, 0, 0);
}

void TrayIcon::Notify(const std::wstring& title, const std::wstring& body) {
  if (!Add()) return;
  NOTIFYICONDATAW info = icon_;
  info.uFlags = NIF_INFO | NIF_REALTIME;
  info.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON | NIIF_RESPECT_QUIET_TIME;
  info.hBalloonIcon = icon_.hIcon;
  wcsncpy_s(info.szInfoTitle, title.c_str(), _TRUNCATE);
  wcsncpy_s(info.szInfo, body.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &info);
}

void TrayIcon::Menu(POINT position) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kShow, L"打开 Aonia");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, L"退出 Aonia");
  SetMenuDefaultItem(menu, kShow, FALSE);
  SetForegroundWindow(icon_.hWnd);
  const UINT command = TrackPopupMenuEx(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
      position.x, position.y, icon_.hWnd, nullptr);
  DestroyMenu(menu);
  PostMessageW(icon_.hWnd, WM_NULL, 0, 0);
  if (command == kShow) Restore();
  if (command == kQuit) Quit();
}

bool TrayIcon::Handle(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == explorer_created_ && explorer_created_) {
    installed_ = false;
    if (!Add() && hiding_) Restore();
    return false;
  }
  if (message == WM_CLOSE && !quitting_ && Add()) {
    hiding_ = true;
    ShowWindow(icon_.hWnd, SW_HIDE);
    return true;
  }
  if (message != kTray || HIWORD(lparam) != icon_.uID) return false;
  switch (LOWORD(lparam)) {
    case NIN_SELECT:
    case NIN_KEYSELECT:
    case NIN_BALLOONUSERCLICK:
      Restore();
      break;
    case WM_CONTEXTMENU: {
      POINT position{GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam)};
      if (position.x == -1 && position.y == -1) GetCursorPos(&position);
      Menu(position);
      break;
    }
  }
  return true;
}
