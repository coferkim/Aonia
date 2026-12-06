#pragma once

#include <windows.h>
#include <shellapi.h>

#include <algorithm>

namespace aonia {

// Adjusts a monitor work area when an auto-hide taskbar occupies an edge of the
// same monitor so a maximized frameless window does not block summoning it.
inline RECT AdjustWorkAreaForAutoHideTaskbar(const RECT& monitor_rect,
                                             const RECT& work_rect,
                                             bool auto_hide,
                                             UINT taskbar_edge,
                                             bool taskbar_on_monitor) {
  RECT work = work_rect;
  if (!auto_hide || !taskbar_on_monitor ||
      work.left != monitor_rect.left || work.top != monitor_rect.top ||
      work.right != monitor_rect.right || work.bottom != monitor_rect.bottom) {
    return work;
  }
  switch (taskbar_edge) {
    case ABE_LEFT:
      work.left += 1;
      break;
    case ABE_TOP:
      work.top += 1;
      break;
    case ABE_RIGHT:
      work.right -= 1;
      break;
    case ABE_BOTTOM:
      work.bottom -= 1;
      break;
  }
  return work;
}

inline RECT MaximizedWorkAreaForMonitor(HMONITOR monitor) {
  MONITORINFO mi{sizeof(MONITORINFO)};
  if (!monitor || !GetMonitorInfo(monitor, &mi)) {
    RECT fallback{};
    SystemParametersInfo(SPI_GETWORKAREA, 0, &fallback, 0);
    return fallback;
  }
  bool auto_hide = false;
  UINT edge = ABE_BOTTOM;
  bool taskbar_on_monitor = false;
  if (EqualRect(&mi.rcWork, &mi.rcMonitor)) {
    APPBARDATA state{sizeof(APPBARDATA)};
    auto_hide = (SHAppBarMessage(ABM_GETSTATE, &state) & ABS_AUTOHIDE) != 0;
    if (auto_hide) {
      APPBARDATA pos{sizeof(APPBARDATA)};
      if (SHAppBarMessage(ABM_GETTASKBARPOS, &pos)) {
        edge = pos.uEdge;
        taskbar_on_monitor =
            MonitorFromRect(&pos.rc, MONITOR_DEFAULTTONEAREST) == monitor;
      }
    }
  }
  return AdjustWorkAreaForAutoHideTaskbar(mi.rcMonitor, mi.rcWork, auto_hide,
                                          edge, taskbar_on_monitor);
}

inline RECT MaximizedWorkArea(HWND hwnd) {
  return MaximizedWorkAreaForMonitor(
      MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST));
}

inline RECT MaximizedWorkAreaForRect(const RECT& rect) {
  return MaximizedWorkAreaForMonitor(
      MonitorFromRect(&rect, MONITOR_DEFAULTTONEAREST));
}

inline void ApplyMaximizedMinMaxInfo(MINMAXINFO& info,
                                     const RECT& monitor_rect,
                                     const RECT& work_rect) {
  info.ptMaxPosition.x = work_rect.left - monitor_rect.left;
  info.ptMaxPosition.y = work_rect.top - monitor_rect.top;
  info.ptMaxSize.x = work_rect.right - work_rect.left;
  info.ptMaxSize.y = work_rect.bottom - work_rect.top;
  info.ptMaxTrackSize.x = (std::max)(info.ptMaxTrackSize.x, info.ptMaxSize.x);
  info.ptMaxTrackSize.y = (std::max)(info.ptMaxTrackSize.y, info.ptMaxSize.y);
}

}  // namespace aonia
