#include "flutter_window.h"

#include <windowsx.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

constexpr const char kDesktopChannelUtf8[] = "tetrasync/desktop_window";
constexpr const wchar_t kPortalAuraClassName[] = L"TETRASYNC_PORTAL_AURA";
constexpr UINT_PTR kCapsuleHoverTimerId = 1001U;
constexpr UINT kCapsuleHoverPollMs = 50U;
constexpr UINT_PTR kCapsuleAnimTimerId = 1002U;
constexpr UINT kCapsuleAnimTickMs = 16U;

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif
#ifndef DWMWCP_DEFAULT
#define DWMWCP_DEFAULT 0
#endif

double GetDpiScaleForWindow(HWND hwnd) {
  HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  return dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
}

const flutter::EncodableValue* FindMapValue(const flutter::EncodableMap& map,
                                            const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return nullptr;
  }
  return &(it->second);
}

int ClampSafe(int value, int low, int high) {
  return low <= high ? std::clamp(value, low, high) : low;
}

bool TryGetIntArg(const flutter::EncodableMap& map, const char* key, int* out) {
  const flutter::EncodableValue* val = FindMapValue(map, key);
  if (!val) {
    return false;
  }
  if (const auto* i32 = std::get_if<int32_t>(val)) {
    *out = static_cast<int>(*i32);
    return true;
  }
  if (const auto* i64 = std::get_if<int64_t>(val)) {
    *out = static_cast<int>(*i64);
    return true;
  }
  if (const auto* dbl = std::get_if<double>(val)) {
    *out = static_cast<int>(*dbl);
    return true;
  }
  return false;
}

bool TryGetBoolArg(const flutter::EncodableMap& map, const char* key, bool* out) {
  const flutter::EncodableValue* val = FindMapValue(map, key);
  if (!val) {
    return false;
  }
  if (const auto* b = std::get_if<bool>(val)) {
    *out = *b;
    return true;
  }
  return false;
}

bool TryGetStringArg(const flutter::EncodableMap& map, const char* key,
                     std::string* out) {
  const flutter::EncodableValue* val = FindMapValue(map, key);
  if (!val) {
    return false;
  }
  if (const auto* s = std::get_if<std::string>(val)) {
    *out = *s;
    return true;
  }
  return false;
}

void ApplyRoundedCorners(HWND hwnd, bool round_enabled) {
  DWORD pref = round_enabled ? DWMWCP_ROUND : DWMWCP_DEFAULT;
  DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, &pref, sizeof(pref));
}

void SnapRectToWorkArea(HWND hwnd, int /*snap_threshold_px*/) {
  RECT rect{};
  if (!::GetWindowRect(hwnd, &rect)) {
    return;
  }
  HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(mon, &mi)) {
    return;
  }
  int w = rect.right - rect.left;
  int h = rect.bottom - rect.top;
  int x = rect.left;
  int y = rect.top;

  // Always snap capsule to the nearest screen edge (left / right / top / bottom)
  // so the micro-glow strip stays cleanly anchored on an edge.
  int dist_left = std::abs(rect.left - mi.rcWork.left);
  int dist_right = std::abs(mi.rcWork.right - rect.right);
  int dist_top = std::abs(rect.top - mi.rcWork.top);
  int dist_bottom = std::abs(mi.rcWork.bottom - rect.bottom);

  int min_dist = std::min(std::min(dist_left, dist_right),
                          std::min(dist_top, dist_bottom));
  if (min_dist == dist_right) {
    x = mi.rcWork.right - w;
  } else if (min_dist == dist_left) {
    x = mi.rcWork.left;
  } else if (min_dist == dist_top) {
    y = mi.rcWork.top;
  } else {
    y = mi.rcWork.bottom - h;
  }

  x = ClampSafe(x, static_cast<int>(mi.rcWork.left),
                static_cast<int>(mi.rcWork.right - w));
  y = ClampSafe(y, static_cast<int>(mi.rcWork.top),
                static_cast<int>(mi.rcWork.bottom - h));
  if (x != rect.left || y != rect.top) {
    ::SetWindowPos(hwnd, nullptr, x, y, 0, 0,
                   SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  }
}

flutter::EncodableValue ReadClipboardAttachmentsNative(HWND hwnd) {
  bool opened = false;
  for (int i = 0; i < 4; ++i) {
    if (::OpenClipboard(hwnd)) {
      opened = true;
      break;
    }
    ::Sleep(8);
  }
  if (!opened && ::OpenClipboard(nullptr)) {
    opened = true;
  }
  if (!opened) {
    return flutter::EncodableValue();
  }

  flutter::EncodableValue result;
  if (::IsClipboardFormatAvailable(CF_HDROP)) {
    HANDLE hdrop_handle = ::GetClipboardData(CF_HDROP);
    if (hdrop_handle) {
      HDROP hdrop = static_cast<HDROP>(::GlobalLock(hdrop_handle));
      if (hdrop) {
        UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
        flutter::EncodableList paths;
        for (UINT i = 0; i < count; ++i) {
          UINT char_count = ::DragQueryFileW(hdrop, i, nullptr, 0);
          if (char_count == 0) {
            continue;
          }
          std::wstring wide_path(static_cast<size_t>(char_count) + 1, L'\0');
          if (::DragQueryFileW(hdrop, i, wide_path.data(), char_count + 1) > 0) {
            std::string utf8 = Utf8FromUtf16(wide_path.c_str());
            if (!utf8.empty()) {
              paths.push_back(flutter::EncodableValue(utf8));
            }
          }
        }
        ::GlobalUnlock(hdrop_handle);
        if (!paths.empty()) {
          flutter::EncodableMap payload;
          payload[flutter::EncodableValue("kind")] =
              flutter::EncodableValue("files");
          payload[flutter::EncodableValue("paths")] =
              flutter::EncodableValue(paths);
          result = flutter::EncodableValue(payload);
        }
      }
    }
  }

  if (result.IsNull()) {
    const wchar_t* png_names[] = {L"PNG", L"image/png"};
    for (const wchar_t* fmt_name : png_names) {
      UINT png_fmt = ::RegisterClipboardFormatW(fmt_name);
      if (png_fmt == 0 || !::IsClipboardFormatAvailable(png_fmt)) {
        continue;
      }
      HANDLE png_handle = ::GetClipboardData(png_fmt);
      if (!png_handle) {
        continue;
      }
      SIZE_T sz = ::GlobalSize(png_handle);
      const uint8_t* ptr = static_cast<const uint8_t*>(::GlobalLock(png_handle));
      if (ptr && sz > 8 && sz <= 50U * 1024U * 1024U) {
        std::vector<uint8_t> png_bytes(ptr, ptr + sz);
        flutter::EncodableMap payload;
        payload[flutter::EncodableValue("kind")] =
            flutter::EncodableValue("png");
        payload[flutter::EncodableValue("bytes")] =
            flutter::EncodableValue(png_bytes);
        result = flutter::EncodableValue(payload);
      }
      if (ptr) {
        ::GlobalUnlock(png_handle);
      }
      if (!result.IsNull()) {
        break;
      }
    }
  }

  if (result.IsNull() && ::IsClipboardFormatAvailable(CF_BITMAP)) {
    HBITMAP hbm = static_cast<HBITMAP>(::GetClipboardData(CF_BITMAP));
    BITMAP bm{};
    if (hbm && ::GetObjectW(hbm, sizeof(bm), &bm) > 0 && bm.bmWidth > 0 &&
        bm.bmHeight > 0 &&
        static_cast<int64_t>(bm.bmWidth) * static_cast<int64_t>(bm.bmHeight) <=
            16LL * 1024LL * 1024LL) {
      HDC screen_dc = ::GetDC(nullptr);
      HDC mem_dc = ::CreateCompatibleDC(screen_dc);
      if (screen_dc && mem_dc) {
        BITMAPINFO bmi{};
        bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        bmi.bmiHeader.biWidth = bm.bmWidth;
        bmi.bmiHeader.biHeight = -bm.bmHeight;  // top-down
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = BI_RGB;

        size_t byte_count = static_cast<size_t>(bm.bmWidth) *
                            static_cast<size_t>(bm.bmHeight) * 4U;
        std::vector<uint8_t> pixels(byte_count);
        int rows = ::GetDIBits(mem_dc, hbm, 0,
                               static_cast<UINT>(bm.bmHeight), pixels.data(),
                               &bmi, DIB_RGB_COLORS);
        if (rows <= 0) {
          // Fallback via CreateDIBSection + BitBlt for device-dependent DDBs.
          HDC src_dc = ::CreateCompatibleDC(screen_dc);
          HDC dst_dc = ::CreateCompatibleDC(screen_dc);
          void* dib_bits = nullptr;
          HBITMAP dib_bm = ::CreateDIBSection(screen_dc, &bmi, DIB_RGB_COLORS,
                                              &dib_bits, nullptr, 0);
          if (src_dc && dst_dc && dib_bm && dib_bits) {
            HGDIOBJ old_src = ::SelectObject(src_dc, hbm);
            HGDIOBJ old_dst = ::SelectObject(dst_dc, dib_bm);
            if (::BitBlt(dst_dc, 0, 0, bm.bmWidth, bm.bmHeight, src_dc, 0, 0,
                         SRCCOPY)) {
              std::memcpy(pixels.data(), dib_bits, byte_count);
              rows = bm.bmHeight;
            }
            ::SelectObject(src_dc, old_src);
            ::SelectObject(dst_dc, old_dst);
          }
          if (dib_bm) ::DeleteObject(dib_bm);
          if (src_dc) ::DeleteDC(src_dc);
          if (dst_dc) ::DeleteDC(dst_dc);
        }
        if (rows > 0) {
          // Ensure opaque alpha when source DIB has zeroed alpha channel.
          bool any_alpha = false;
          for (size_t i = 3; i < pixels.size(); i += 4) {
            if (pixels[i] != 0) {
              any_alpha = true;
              break;
            }
          }
          if (!any_alpha) {
            for (size_t i = 3; i < pixels.size(); i += 4) {
              pixels[i] = 255;
            }
          }
          flutter::EncodableMap payload;
          payload[flutter::EncodableValue("kind")] =
              flutter::EncodableValue("image");
          payload[flutter::EncodableValue("width")] =
              flutter::EncodableValue(static_cast<int32_t>(bm.bmWidth));
          payload[flutter::EncodableValue("height")] =
              flutter::EncodableValue(static_cast<int32_t>(bm.bmHeight));
          payload[flutter::EncodableValue("bgra")] =
              flutter::EncodableValue(pixels);
          result = flutter::EncodableValue(payload);
        }
      }
      if (mem_dc) {
        ::DeleteDC(mem_dc);
      }
      if (screen_dc) {
        ::ReleaseDC(nullptr, screen_dc);
      }
    }
  }

  ::CloseClipboard();
  return result;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool launch_as_capsule)
    : project_(project), launched_as_capsule_(launch_as_capsule) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  HWND hwnd = GetHandle();
  if (hwnd) {
    ::DragAcceptFiles(hwnd, TRUE);
    ::ChangeWindowMessageFilterEx(hwnd, WM_DROPFILES, MSGFLT_ALLOW, nullptr);
    ::ChangeWindowMessageFilterEx(hwnd, 0x0049 /* WM_COPYGLOBALDATA */,
                                  MSGFLT_ALLOW, nullptr);
  }

  SetupDesktopChannel();

  if (launched_as_capsule_) {
    ApplyCapsuleStyle(true, 224, 44, false, 0, 0, false);
  } else if (hwnd) {
    // Hide native black caption bar while keeping thick resize frame and Win11 rounded shadow.
    LONG_PTR style = ::GetWindowLongPtrW(hwnd, GWL_STYLE);
    style &= ~WS_CAPTION;
    style |= (WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU);
    ::SetWindowLongPtrW(hwnd, GWL_STYLE, style);
    ::SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
  }

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!launched_as_capsule_) {
      this->Show();
    }
  });

  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::OnDestroy() {
  HWND hwnd = GetHandle();
  if (hwnd) {
    ::KillTimer(hwnd, kCapsuleHoverTimerId);
    ::KillTimer(hwnd, kCapsuleAnimTimerId);
  }
  DestroyAuraWindow();
  if (desktop_channel_) {
    desktop_channel_->SetMethodCallHandler(nullptr);
    desktop_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SetupDesktopChannel() {
  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kDesktopChannelUtf8,
          &flutter::StandardMethodCodec::GetInstance());

  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        const auto* args_map =
            call.arguments()
                ? std::get_if<flutter::EncodableMap>(call.arguments())
                : nullptr;

        if (method == "getWindowState") {
          result->Success(flutter::EncodableValue(BuildWindowStateMap()));
          return;
        }

        if (method == "setWindowMode") {
          std::string mode = "full";
          int w = 64;
          int h = 210;
          int x = 0;
          int y = 0;
          bool has_pos = false;
          if (args_map) {
            TryGetStringArg(*args_map, "mode", &mode);
            TryGetIntArg(*args_map, "width", &w);
            TryGetIntArg(*args_map, "height", &h);
            bool has_x = TryGetIntArg(*args_map, "x", &x);
            bool has_y = TryGetIntArg(*args_map, "y", &y);
            has_pos = has_x && has_y;
          }
          ApplyCapsuleStyle(mode == "capsule", w, h, has_pos, x, y);
          result->Success(flutter::EncodableValue(BuildWindowStateMap()));
          return;
        }

        if (method == "resizeCapsule") {
          int w = 224;
          int h = 44;
          bool expanded = false;
          std::string shape;
          if (args_map) {
            TryGetIntArg(*args_map, "width", &w);
            TryGetIntArg(*args_map, "height", &h);
            TryGetBoolArg(*args_map, "expanded", &expanded);
            TryGetStringArg(*args_map, "shape", &shape);
          }
          if (shape.empty()) {
            shape = expanded ? "panel" : "horizontal_pill";
          }
          if (is_capsule_mode_) {
            ResizeWindowLogical(w, h, true, shape);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "setCapsuleAwake") {
          bool awake = true;
          int w = 224;
          int h = 44;
          std::string shape = "horizontal_pill";
          if (args_map) {
            TryGetBoolArg(*args_map, "awake", &awake);
            TryGetIntArg(*args_map, "width", &w);
            TryGetIntArg(*args_map, "height", &h);
            TryGetStringArg(*args_map, "shape", &shape);
          }
          if (is_capsule_mode_) {
            StartCapsuleTransition(awake, w, h, shape);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "setCapsuleAuraAlert") {
          std::string kind = "none";
          if (args_map) {
            TryGetStringArg(*args_map, "kind", &kind);
          }
          if (kind != "file" && kind != "text") {
            kind = "none";
          }
          if (capsule_aura_alert_ != kind) {
            capsule_aura_alert_ = kind;
            capsule_aura_alert_since_ms_ =
                (kind == "none") ? 0ULL : ::GetTickCount64();
          }
          if (is_capsule_mode_) {
            UpdateAuraWindowVisual();
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "startWindowDrag") {
          HWND hwnd = GetHandle();
          if (hwnd) {
            if (is_capsule_mode_) {
              ::GetCursorPos(&capsule_drag_start_cursor_);
              ::GetWindowRect(hwnd, &capsule_drag_start_rect_);
              is_dragging_capsule_ = true;
              ::SetCapture(hwnd);
            } else {
              ::ReleaseCapture();
              ::SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "minimizeWindow") {
          HWND hwnd = GetHandle();
          if (hwnd) {
            ::ShowWindow(hwnd, SW_MINIMIZE);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "toggleMaximizeWindow") {
          HWND hwnd = GetHandle();
          bool maximized = false;
          if (hwnd && !is_capsule_mode_) {
            if (::IsZoomed(hwnd)) {
              ::ShowWindow(hwnd, SW_RESTORE);
              maximized = false;
            } else {
              ::ShowWindow(hwnd, SW_MAXIMIZE);
              maximized = true;
            }
          }
          result->Success(flutter::EncodableValue(maximized));
          return;
        }

        if (method == "isWindowMaximized") {
          HWND hwnd = GetHandle();
          result->Success(
              flutter::EncodableValue(hwnd != nullptr && ::IsZoomed(hwnd) != FALSE));
          return;
        }

        if (method == "closeWindow") {
          HWND hwnd = GetHandle();
          if (hwnd) {
            ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "setAlwaysOnTop") {
          bool enabled = false;
          if (args_map) {
            TryGetBoolArg(*args_map, "enabled", &enabled);
          }
          SetAlwaysOnTopNative(enabled);
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "setBounds") {
          int x = 40;
          int y = 40;
          int w = 1360;
          int h = 860;
          if (args_map) {
            TryGetIntArg(*args_map, "x", &x);
            TryGetIntArg(*args_map, "y", &y);
            TryGetIntArg(*args_map, "width", &w);
            TryGetIntArg(*args_map, "height", &h);
          }
          if (!is_capsule_mode_) {
            SetBoundsLogical(x, y, w, h);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "setInterceptClose") {
          bool enabled = false;
          if (args_map) {
            TryGetBoolArg(*args_map, "enabled", &enabled);
          }
          intercept_close_ = enabled;
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "bringToFront") {
          HWND hwnd = GetHandle();
          if (hwnd) {
            if (::IsIconic(hwnd)) {
              ::ShowWindow(hwnd, SW_RESTORE);
            } else {
              ::ShowWindow(hwnd, SW_SHOW);
            }
            ::SetForegroundWindow(hwnd);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        if (method == "readClipboardAttachments") {
          result->Success(ReadClipboardAttachmentsNative(GetHandle()));
          return;
        }

        if (method == "closeAndExit") {
          intercept_close_ = false;
          SetQuitOnClose(true);
          HWND hwnd = GetHandle();
          if (hwnd) {
            ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }

        result->NotImplemented();
      });
}

void FlutterWindow::ApplyCapsuleRegion(int phys_w, int phys_h,
                                       const std::string& shape) {
  HWND hwnd = GetHandle();
  if (!hwnd || phys_w <= 0 || phys_h <= 0) {
    return;
  }
  capsule_shape_ = shape;
  double scale = GetDpiScaleForWindow(hwnd);
  int radius = (shape == "panel") ? static_cast<int>(28 * scale)
                                  : std::min(phys_w, phys_h);
  HRGN rgn = ::CreateRoundRectRgn(0, 0, phys_w + 1, phys_h + 1, radius, radius);
  if (rgn) {
    if (!::SetWindowRgn(hwnd, rgn, TRUE)) {
      ::DeleteObject(rgn);
    }
  }
}

void FlutterWindow::UpdateCapsuleAnchor() {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  RECT rect{};
  if (!::GetWindowRect(hwnd, &rect)) {
    return;
  }
  capsule_anchor_cx_ = (rect.left + rect.right) / 2;
  capsule_anchor_cy_ = (rect.top + rect.bottom) / 2;
  has_capsule_anchor_ = true;
}

void FlutterWindow::EnsureAuraWindow() {
  if (aura_hwnd_) {
    return;
  }
  static bool s_aura_class_registered = false;
  HINSTANCE hinst = ::GetModuleHandleW(nullptr);
  if (!s_aura_class_registered) {
    WNDCLASSW wc{};
    wc.lpfnWndProc = ::DefWindowProcW;
    wc.hInstance = hinst;
    wc.lpszClassName = kPortalAuraClassName;
    if (::RegisterClassW(&wc) != 0 || ::GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
      s_aura_class_registered = true;
    }
  }
  if (!s_aura_class_registered) {
    return;
  }
  aura_hwnd_ = ::CreateWindowExW(
      WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST | WS_EX_TOOLWINDOW |
          WS_EX_NOACTIVATE,
      kPortalAuraClassName, L"", WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, hinst,
      nullptr);
}

void FlutterWindow::DestroyAuraWindow() {
  if (aura_hwnd_) {
    ::DestroyWindow(aura_hwnd_);
    aura_hwnd_ = nullptr;
  }
}

void FlutterWindow::UpdateAuraWindowVisual() {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_capsule_mode_ || (capsule_awake_ && !capsule_animating_)) {
    if (aura_hwnd_) {
      ::ShowWindow(aura_hwnd_, SW_HIDE);
    }
    return;
  }
  EnsureAuraWindow();
  if (!aura_hwnd_) {
    return;
  }
  HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(mon, &mi)) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  bool is_horiz = (capsule_dock_edge_ == "top" || capsule_dock_edge_ == "bottom");
  int phys_w = static_cast<int>((is_horiz ? 112.0 : 8.0) * scale);
  int phys_h = static_cast<int>((is_horiz ? 8.0 : 104.0) * scale);
  phys_w = std::max(4, phys_w);
  phys_h = std::max(4, phys_h);

  int cx = has_capsule_anchor_
               ? capsule_anchor_cx_
               : static_cast<int>((mi.rcWork.left + mi.rcWork.right) / 2);
  int cy = has_capsule_anchor_
               ? capsule_anchor_cy_
               : static_cast<int>((mi.rcWork.top + mi.rcWork.bottom) / 2);

  int pos_x = cx - phys_w / 2;
  int pos_y = cy - phys_h / 2;
  if (capsule_dock_edge_ == "right") {
    pos_x = static_cast<int>(mi.rcWork.right) - phys_w;
  } else if (capsule_dock_edge_ == "left") {
    pos_x = static_cast<int>(mi.rcWork.left);
  } else if (capsule_dock_edge_ == "top") {
    pos_y = static_cast<int>(mi.rcWork.top);
  } else {
    pos_y = static_cast<int>(mi.rcWork.bottom) - phys_h;
  }
  pos_x = ClampSafe(pos_x, static_cast<int>(mi.rcWork.left),
                    static_cast<int>(mi.rcWork.right) - phys_w);
  pos_y = ClampSafe(pos_y, static_cast<int>(mi.rcWork.top),
                    static_cast<int>(mi.rcWork.bottom) - phys_h);

  constexpr double kPi = 3.14159265358979323846;
  uint64_t now_ms = ::GetTickCount64();
  double phase = (static_cast<double>(now_ms % 4500ULL) / 4500.0) * 2.0 * kPi;
  double breath = 0.28 + 0.30 * (0.5 - 0.5 * std::cos(phase));
  bool is_alert = (capsule_aura_alert_ == "file" || capsule_aura_alert_ == "text");
  if (is_alert) {
    uint64_t since = capsule_aura_alert_since_ms_;
    uint64_t alert_elapsed = (now_ms >= since) ? (now_ms - since) : 0ULL;
    if (alert_elapsed < 2400ULL) {
      // Two crisp pulse flashes during the first 2.4s to catch attention.
      double pulse_phase = (static_cast<double>(alert_elapsed % 1200ULL) / 1200.0) * 2.0 * kPi;
      breath = 0.36 + 0.62 * (0.5 - 0.5 * std::cos(pulse_phase));
    } else {
      breath = 0.44 + 0.40 * (0.5 - 0.5 * std::cos(phase));
    }
  }
  if (last_capsule_magnetic_) {
    breath = 0.92;
  }
  if (capsule_animating_) {
    double fade_mul = capsule_anim_target_awake_
                          ? (1.0 - capsule_anim_progress_)
                          : capsule_anim_progress_;
    breath *= std::clamp(fade_mul, 0.0, 1.0);
  }

  double base_r = 103.0;
  double base_g = 212.0;
  double base_b = 255.0;
  double peak_r = 150.0;
  double peak_g = 230.0;
  double peak_b = 255.0;
  if (capsule_aura_alert_ == "file") {
    base_r = 52.0;
    base_g = 211.0;
    base_b = 153.0;
    peak_r = 110.0;
    peak_g = 242.0;
    peak_b = 192.0;
  } else if (capsule_aura_alert_ == "text") {
    base_r = 251.0;
    base_g = 191.0;
    base_b = 36.0;
    peak_r = 255.0;
    peak_g = 222.0;
    peak_b = 120.0;
  }

  HDC screen_dc = ::GetDC(nullptr);
  HDC mem_dc = ::CreateCompatibleDC(screen_dc);
  if (!screen_dc || !mem_dc) {
    if (mem_dc) ::DeleteDC(mem_dc);
    if (screen_dc) ::ReleaseDC(nullptr, screen_dc);
    return;
  }

  BITMAPINFO bmi{};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = phys_w;
  bmi.bmiHeader.biHeight = -phys_h;
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  void* bits = nullptr;
  HBITMAP dib = ::CreateDIBSection(mem_dc, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (dib && bits) {
    HGDIOBJ old_bmp = ::SelectObject(mem_dc, dib);
    uint8_t* pixels = static_cast<uint8_t*>(bits);
    for (int py = 0; py < phys_h; ++py) {
      for (int px = 0; px < phys_w; ++px) {
        double u = 0.5;
        double d = 0.0;
        if (is_horiz) {
          u = phys_w > 1 ? static_cast<double>(px) / static_cast<double>(phys_w - 1) : 0.5;
          int dist_edge = (capsule_dock_edge_ == "bottom") ? (phys_h - 1 - py) : py;
          d = phys_h > 1 ? static_cast<double>(dist_edge) / static_cast<double>(phys_h - 1) : 0.0;
        } else {
          u = phys_h > 1 ? static_cast<double>(py) / static_cast<double>(phys_h - 1) : 0.5;
          int dist_edge = (capsule_dock_edge_ == "right") ? (phys_w - 1 - px) : px;
          d = phys_w > 1 ? static_cast<double>(dist_edge) / static_cast<double>(phys_w - 1) : 0.0;
        }
        double s = std::sin(u * kPi);
        double len_fade = s * s;
        double thick_fade = std::exp(-d * d * 4.6);
        double alpha_f = std::clamp(breath * len_fade * thick_fade, 0.0, 1.0);
        double mid_glow = std::pow(len_fade, 1.5);
        double r_f = (base_r + (peak_r - base_r) * mid_glow) * alpha_f;
        double g_f = (base_g + (peak_g - base_g) * mid_glow) * alpha_f;
        double b_f = (base_b + (peak_b - base_b) * mid_glow) * alpha_f;

        size_t off = (static_cast<size_t>(py) * static_cast<size_t>(phys_w) +
                      static_cast<size_t>(px)) * 4U;
        pixels[off + 0] = static_cast<uint8_t>(std::clamp(b_f, 0.0, 255.0));
        pixels[off + 1] = static_cast<uint8_t>(std::clamp(g_f, 0.0, 255.0));
        pixels[off + 2] = static_cast<uint8_t>(std::clamp(r_f, 0.0, 255.0));
        pixels[off + 3] = static_cast<uint8_t>(std::clamp(alpha_f * 255.0, 0.0, 255.0));
      }
    }

    POINT pt_dst{pos_x, pos_y};
    SIZE sz_wnd{phys_w, phys_h};
    POINT pt_src{0, 0};
    BLENDFUNCTION bf{};
    bf.BlendOp = AC_SRC_OVER;
    bf.SourceConstantAlpha = 255;
    bf.AlphaFormat = AC_SRC_ALPHA;
    ::UpdateLayeredWindow(aura_hwnd_, screen_dc, &pt_dst, &sz_wnd, mem_dc,
                          &pt_src, 0, &bf, ULW_ALPHA);
    ::SetWindowPos(aura_hwnd_, HWND_TOPMOST, pos_x, pos_y, phys_w, phys_h,
                   SWP_NOACTIVATE | SWP_SHOWWINDOW);
    ::SelectObject(mem_dc, old_bmp);
  }
  if (dib) {
    ::DeleteObject(dib);
  }
  ::DeleteDC(mem_dc);
  ::ReleaseDC(nullptr, screen_dc);
}

void FlutterWindow::StartCapsuleTransition(bool awake, int target_logical_w,
                                           int target_logical_h,
                                           const std::string& shape) {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_capsule_mode_) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  capsule_shape_ = shape;
  bool is_horiz = (capsule_dock_edge_ == "top" || capsule_dock_edge_ == "bottom");
  int strip_w = static_cast<int>((is_horiz ? 96.0 : 5.0) * scale);
  int strip_h = static_cast<int>((is_horiz ? 5.0 : 96.0) * scale);

  if (awake) {
    capsule_anim_from_w_ = capsule_animating_ ? std::max(4, capsule_phys_w_) : strip_w;
    capsule_anim_from_h_ = capsule_animating_ ? std::max(4, capsule_phys_h_) : strip_h;
    capsule_anim_to_w_ = static_cast<int>(std::max(32, target_logical_w) * scale);
    capsule_anim_to_h_ = static_cast<int>(std::max(32, target_logical_h) * scale);
    capsule_anim_duration_ms_ = 280U;
    ::SetLayeredWindowAttributes(hwnd, 0, 45, LWA_ALPHA);
    ::ShowWindow(hwnd, SW_SHOWNOACTIVATE);
  } else {
    RECT cur{};
    if (::GetWindowRect(hwnd, &cur)) {
      capsule_anim_from_w_ = std::max(4, static_cast<int>(cur.right - cur.left));
      capsule_anim_from_h_ = std::max(4, static_cast<int>(cur.bottom - cur.top));
    } else {
      capsule_anim_from_w_ = std::max(4, capsule_phys_w_);
      capsule_anim_from_h_ = std::max(4, capsule_phys_h_);
    }
    capsule_anim_to_w_ = strip_w;
    capsule_anim_to_h_ = strip_h;
    capsule_anim_duration_ms_ = 340U;
  }

  capsule_anim_target_awake_ = awake;
  capsule_animating_ = true;
  capsule_anim_progress_ = 0.0;
  capsule_anim_start_ms_ = ::GetTickCount64();
  ::SetTimer(hwnd, kCapsuleAnimTimerId, kCapsuleAnimTickMs, nullptr);
  StepCapsuleTransition();
}

void FlutterWindow::StepCapsuleTransition() {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_capsule_mode_ || !capsule_animating_) {
    return;
  }
  uint64_t elapsed = ::GetTickCount64() - capsule_anim_start_ms_;
  double raw_t = capsule_anim_duration_ms_ > 0U
                     ? static_cast<double>(elapsed) /
                           static_cast<double>(capsule_anim_duration_ms_)
                     : 1.0;
  raw_t = std::clamp(raw_t, 0.0, 1.0);
  capsule_anim_progress_ = raw_t;

  double ease = 0.0;
  if (capsule_anim_target_awake_) {
    double inv = 1.0 - raw_t;
    ease = 1.0 - inv * inv * inv;
  } else {
    if (raw_t < 0.5) {
      ease = 4.0 * raw_t * raw_t * raw_t;
    } else {
      double k = -2.0 * raw_t + 2.0;
      ease = 1.0 - (k * k * k) / 2.0;
    }
  }

  int cur_w = static_cast<int>(std::round(
      capsule_anim_from_w_ + (capsule_anim_to_w_ - capsule_anim_from_w_) * ease));
  int cur_h = static_cast<int>(std::round(
      capsule_anim_from_h_ + (capsule_anim_to_h_ - capsule_anim_from_h_) * ease));
  cur_w = std::max(4, cur_w);
  cur_h = std::max(4, cur_h);
  capsule_phys_w_ = cur_w;
  capsule_phys_h_ = cur_h;

  HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(mon, &mi)) {
    int cx = has_capsule_anchor_
                 ? capsule_anchor_cx_
                 : static_cast<int>((mi.rcWork.left + mi.rcWork.right) / 2);
    int cy = has_capsule_anchor_
                 ? capsule_anchor_cy_
                 : static_cast<int>((mi.rcWork.top + mi.rcWork.bottom) / 2);
    int nx = cx - cur_w / 2;
    int ny = cy - cur_h / 2;
    if (capsule_dock_edge_ == "right") {
      nx = static_cast<int>(mi.rcWork.right) - cur_w;
    } else if (capsule_dock_edge_ == "left") {
      nx = static_cast<int>(mi.rcWork.left);
    } else if (capsule_dock_edge_ == "top") {
      ny = static_cast<int>(mi.rcWork.top);
    } else {
      ny = static_cast<int>(mi.rcWork.bottom) - cur_h;
    }
    nx = ClampSafe(nx, static_cast<int>(mi.rcWork.left),
                   static_cast<int>(mi.rcWork.right) - cur_w);
    ny = ClampSafe(ny, static_cast<int>(mi.rcWork.top),
                   static_cast<int>(mi.rcWork.bottom) - cur_h);

    allow_capsule_resize_ = true;
    ::SetWindowPos(hwnd, HWND_TOPMOST, nx, ny, cur_w, cur_h, SWP_NOACTIVATE);
    allow_capsule_resize_ = false;
  }

  ApplyCapsuleRegion(cur_w, cur_h, capsule_shape_);
  double alpha_f = capsule_anim_target_awake_
                       ? (45.0 + 210.0 * ease)
                       : (255.0 * (1.0 - ease));
  ::SetLayeredWindowAttributes(
      hwnd, 0, static_cast<BYTE>(std::clamp(alpha_f, 0.0, 255.0)), LWA_ALPHA);
  UpdateAuraWindowVisual();

  if (raw_t >= 1.0) {
    ::KillTimer(hwnd, kCapsuleAnimTimerId);
    capsule_animating_ = false;
    capsule_awake_ = capsule_anim_target_awake_;
    if (!capsule_awake_) {
      ::ShowWindow(hwnd, SW_HIDE);
    } else {
      ::SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
    }
    UpdateAuraWindowVisual();
  }
}

void FlutterWindow::NotifyCapsuleDockEdge() {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_capsule_mode_) {
    return;
  }
  RECT rect{};
  if (!::GetWindowRect(hwnd, &rect)) {
    return;
  }
  HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(mon, &mi)) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  int tol = static_cast<int>(14 * scale);
  std::string edge = "top";
  if (rect.top - mi.rcWork.top <= tol) {
    edge = "top";
  } else if (mi.rcWork.right - rect.right <= tol) {
    edge = "right";
  } else if (rect.left - mi.rcWork.left <= tol) {
    edge = "left";
  } else if (mi.rcWork.bottom - rect.bottom <= tol) {
    edge = "bottom";
  }
  capsule_dock_edge_ = edge;
  UpdateCapsuleAnchor();
  if (!desktop_channel_) {
    return;
  }
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("edge")] = flutter::EncodableValue(edge);
  desktop_channel_->InvokeMethod(
      "onCapsuleDockChanged",
      std::make_unique<flutter::EncodableValue>(payload));
}

void FlutterWindow::PollCapsuleProximity() {
  HWND hwnd = GetHandle();
  if (!hwnd || !is_capsule_mode_ || is_dragging_capsule_ || !desktop_channel_) {
    return;
  }
  if (!capsule_awake_ || capsule_animating_) {
    UpdateAuraWindowVisual();
  }
  HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(mon, &mi)) {
    return;
  }
  POINT pt{};
  if (!::GetCursorPos(&pt)) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  int hot_margin = static_cast<int>(30 * scale);
  int pad = static_cast<int>(16 * scale);
  int mag_margin = static_cast<int>(84 * scale);

  RECT hot{};
  RECT mag{};
  if (!capsule_awake_) {
    bool is_horiz = (capsule_dock_edge_ == "top" || capsule_dock_edge_ == "bottom");
    int half_span = static_cast<int>((is_horiz ? 64.0 : 58.0) * scale);
    int cx = has_capsule_anchor_
                 ? capsule_anchor_cx_
                 : static_cast<int>((mi.rcWork.left + mi.rcWork.right) / 2);
    int cy = has_capsule_anchor_
                 ? capsule_anchor_cy_
                 : static_cast<int>((mi.rcWork.top + mi.rcWork.bottom) / 2);
    if (capsule_dock_edge_ == "right") {
      hot = {static_cast<LONG>(mi.rcWork.right) - hot_margin, cy - half_span - pad,
             static_cast<LONG>(mi.rcWork.right) + 4, cy + half_span + pad};
      mag = {static_cast<LONG>(mi.rcWork.right) - mag_margin, cy - half_span - pad * 2,
             static_cast<LONG>(mi.rcWork.right) + 4, cy + half_span + pad * 2};
    } else if (capsule_dock_edge_ == "left") {
      hot = {static_cast<LONG>(mi.rcWork.left) - 4, cy - half_span - pad,
             static_cast<LONG>(mi.rcWork.left) + hot_margin, cy + half_span + pad};
      mag = {static_cast<LONG>(mi.rcWork.left) - 4, cy - half_span - pad * 2,
             static_cast<LONG>(mi.rcWork.left) + mag_margin, cy + half_span + pad * 2};
    } else if (capsule_dock_edge_ == "top") {
      hot = {cx - half_span - pad, static_cast<LONG>(mi.rcWork.top) - 4,
             cx + half_span + pad, static_cast<LONG>(mi.rcWork.top) + hot_margin};
      mag = {cx - half_span - pad * 2, static_cast<LONG>(mi.rcWork.top) - 4,
             cx + half_span + pad * 2, static_cast<LONG>(mi.rcWork.top) + mag_margin};
    } else {
      hot = {cx - half_span - pad, static_cast<LONG>(mi.rcWork.bottom) - hot_margin,
             cx + half_span + pad, static_cast<LONG>(mi.rcWork.bottom) + 4};
      mag = {cx - half_span - pad * 2, static_cast<LONG>(mi.rcWork.bottom) - mag_margin,
             cx + half_span + pad * 2, static_cast<LONG>(mi.rcWork.bottom) + 4};
    }
  } else {
    RECT rect{};
    if (!::GetWindowRect(hwnd, &rect)) {
      return;
    }
    int keep_pad = static_cast<int>(12 * scale);
    hot = {rect.left - keep_pad, rect.top - keep_pad, rect.right + keep_pad,
           rect.bottom + keep_pad};
    mag = hot;
  }

  bool in_hot = ::PtInRect(&hot, pt) != FALSE;
  bool lbtn_down = (::GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
  bool magnetic = !capsule_awake_ && lbtn_down && (::PtInRect(&mag, pt) != FALSE);

  if (in_hot != last_capsule_hovered_ || magnetic != last_capsule_magnetic_) {
    last_capsule_hovered_ = in_hot;
    last_capsule_magnetic_ = magnetic;
    if (magnetic && !capsule_awake_) {
      UpdateAuraWindowVisual();
    }
    flutter::EncodableMap payload;
    payload[flutter::EncodableValue("hovered")] =
        flutter::EncodableValue(in_hot);
    payload[flutter::EncodableValue("magnetic")] =
        flutter::EncodableValue(magnetic);
    payload[flutter::EncodableValue("dragging")] =
        flutter::EncodableValue(lbtn_down);
    desktop_channel_->InvokeMethod(
        "onCapsuleProximityChanged",
        std::make_unique<flutter::EncodableValue>(payload));
  }
}

void FlutterWindow::ApplyCapsuleStyle(bool enabled, int logical_w, int logical_h,
                                      bool has_pos, int logical_x,
                                      int logical_y, bool show_window) {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  UINT swp_flags = SWP_FRAMECHANGED | (show_window ? SWP_SHOWWINDOW : SWP_NOACTIVATE);

  if (enabled) {
    if (!is_capsule_mode_) {
      RECT cur{};
      if (::GetWindowRect(hwnd, &cur)) {
        saved_full_rect_ = cur;
        has_saved_full_rect_ = true;
      }
      if (::IsZoomed(hwnd)) {
        ::ShowWindow(hwnd, SW_RESTORE);
      }
    }
    is_capsule_mode_ = true;

    LONG_PTR style = ::GetWindowLongPtrW(hwnd, GWL_STYLE);
    style &= ~(WS_OVERLAPPEDWINDOW | WS_CAPTION);
    style |= show_window ? (WS_POPUP | WS_VISIBLE) : WS_POPUP;
    ::SetWindowLongPtrW(hwnd, GWL_STYLE, style);

    LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    ex_style |= (WS_EX_TOOLWINDOW | WS_EX_LAYERED);
    ::SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style);

    ApplyRoundedCorners(hwnd, false);

    int phys_w = static_cast<int>(std::max(32, logical_w) * scale);
    int phys_h = static_cast<int>(std::max(32, logical_h) * scale);
    capsule_phys_w_ = phys_w;
    capsule_phys_h_ = phys_h;
    capsule_animating_ = false;
    capsule_awake_ = show_window;

    HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    ::GetMonitorInfoW(mon, &mi);

    int target_x = static_cast<int>(mi.rcWork.left) +
                   ((static_cast<int>(mi.rcWork.right - mi.rcWork.left)) - phys_w) / 2;
    int target_y = static_cast<int>(mi.rcWork.top);
    if (has_pos) {
      target_x = static_cast<int>(logical_x * scale);
      target_y = static_cast<int>(logical_y * scale);
      target_x = ClampSafe(target_x, static_cast<int>(mi.rcWork.left),
                           static_cast<int>(mi.rcWork.right - phys_w));
      target_y = ClampSafe(target_y, static_cast<int>(mi.rcWork.top),
                           static_cast<int>(mi.rcWork.bottom - phys_h));
    }

    allow_capsule_resize_ = true;
    ::SetWindowPos(hwnd, HWND_TOPMOST, target_x, target_y, phys_w, phys_h,
                   swp_flags);
    allow_capsule_resize_ = false;
    SnapRectToWorkArea(hwnd, static_cast<int>(28 * scale));
    ApplyCapsuleRegion(phys_w, phys_h,
                       phys_h > phys_w ? "vertical_pill" : "horizontal_pill");
    NotifyCapsuleDockEdge();
    if (show_window) {
      ::SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
      ::ShowWindow(hwnd, SW_SHOWNOACTIVATE);
    } else {
      ::SetLayeredWindowAttributes(hwnd, 0, 0, LWA_ALPHA);
      ::ShowWindow(hwnd, SW_HIDE);
    }
    UpdateAuraWindowVisual();
    last_capsule_hovered_ = show_window;
    last_capsule_magnetic_ = false;
    ::SetTimer(hwnd, kCapsuleHoverTimerId, kCapsuleHoverPollMs, nullptr);
    return;
  }

  // Restore full frameless window mode (no WS_CAPTION black titlebar)
  ::KillTimer(hwnd, kCapsuleHoverTimerId);
  ::KillTimer(hwnd, kCapsuleAnimTimerId);
  DestroyAuraWindow();
  is_capsule_mode_ = false;
  capsule_awake_ = false;
  capsule_animating_ = false;
  is_dragging_capsule_ = false;
  has_capsule_anchor_ = false;
  last_capsule_hovered_ = false;
  last_capsule_magnetic_ = false;
  capsule_phys_w_ = 0;
  capsule_phys_h_ = 0;
  ::SetWindowRgn(hwnd, nullptr, TRUE);

  LONG_PTR style = ::GetWindowLongPtrW(hwnd, GWL_STYLE);
  style &= ~(WS_POPUP | WS_CAPTION);
  style |= (WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU);
  if (show_window) {
    style |= WS_VISIBLE;
  }
  ::SetWindowLongPtrW(hwnd, GWL_STYLE, style);

  LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  ex_style &= ~(WS_EX_TOOLWINDOW | WS_EX_LAYERED);
  ::SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style);

  ApplyRoundedCorners(hwnd, true);

  HWND insert_after = always_on_top_ ? HWND_TOPMOST : HWND_NOTOPMOST;
  if (has_saved_full_rect_) {
    int fw = saved_full_rect_.right - saved_full_rect_.left;
    int fh = saved_full_rect_.bottom - saved_full_rect_.top;
    if (fw < 400 || fh < 300) {
      fw = static_cast<int>(1360 * scale);
      fh = static_cast<int>(860 * scale);
    }
    ::SetWindowPos(hwnd, insert_after, saved_full_rect_.left,
                   saved_full_rect_.top, fw, fh, swp_flags);
  } else {
    int fw = static_cast<int>(std::max(800, logical_w) * scale);
    int fh = static_cast<int>(std::max(560, logical_h) * scale);
    HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    ::GetMonitorInfoW(mon, &mi);
    int cx = mi.rcWork.left + ((mi.rcWork.right - mi.rcWork.left) - fw) / 2;
    int cy = mi.rcWork.top + ((mi.rcWork.bottom - mi.rcWork.top) - fh) / 2;
    ::SetWindowPos(hwnd, insert_after, cx, cy, fw, fh, swp_flags);
  }
  if (show_window) {
    ::SetForegroundWindow(hwnd);
  }
}

void FlutterWindow::ResizeWindowLogical(int logical_w, int logical_h,
                                        bool clamp_to_workarea,
                                        const std::string& shape) {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  RECT rect{};
  if (!::GetWindowRect(hwnd, &rect)) {
    return;
  }
  int phys_w = static_cast<int>(std::max(6, logical_w) * scale);
  int phys_h = static_cast<int>(std::max(6, logical_h) * scale);
  if (is_capsule_mode_) {
    capsule_phys_w_ = phys_w;
    capsule_phys_h_ = phys_h;
  }
  int cx = (rect.left + rect.right) / 2;
  int cy = (rect.top + rect.bottom) / 2;
  int x = rect.left;
  int y = rect.top;

  if (clamp_to_workarea) {
    HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    ::GetMonitorInfoW(mon, &mi);
    if (is_capsule_mode_) {
      if (capsule_dock_edge_ == "right") {
        x = mi.rcWork.right - phys_w;
        y = cy - phys_h / 2;
      } else if (capsule_dock_edge_ == "left") {
        x = mi.rcWork.left;
        y = cy - phys_h / 2;
      } else if (capsule_dock_edge_ == "top") {
        x = cx - phys_w / 2;
        y = mi.rcWork.top;
      } else if (capsule_dock_edge_ == "bottom") {
        x = cx - phys_w / 2;
        y = mi.rcWork.bottom - phys_h;
      }
    }
    x = ClampSafe(x, static_cast<int>(mi.rcWork.left),
                  static_cast<int>(mi.rcWork.right - phys_w));
    y = ClampSafe(y, static_cast<int>(mi.rcWork.top),
                  static_cast<int>(mi.rcWork.bottom - phys_h));
  }
  allow_capsule_resize_ = true;
  ::SetWindowPos(hwnd, nullptr, x, y, phys_w, phys_h,
                 SWP_NOZORDER | SWP_NOACTIVATE);
  allow_capsule_resize_ = false;
  if (is_capsule_mode_) {
    ApplyCapsuleRegion(phys_w, phys_h, shape);
  }
}

void FlutterWindow::SetBoundsLogical(int logical_x, int logical_y,
                                     int logical_w, int logical_h) {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  double scale = GetDpiScaleForWindow(hwnd);
  int phys_w = static_cast<int>(std::clamp(logical_w, 640, 3840) * scale);
  int phys_h = static_cast<int>(std::clamp(logical_h, 480, 2160) * scale);
  int phys_x = static_cast<int>(logical_x * scale);
  int phys_y = static_cast<int>(logical_y * scale);

  RECT target{phys_x, phys_y, phys_x + phys_w, phys_y + phys_h};
  HMONITOR mon = ::MonitorFromRect(&target, MONITOR_DEFAULTTONULL);
  if (!mon) {
    mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    ::GetMonitorInfoW(mon, &mi);
    phys_w = std::min(phys_w, static_cast<int>(mi.rcWork.right - mi.rcWork.left));
    phys_h = std::min(phys_h, static_cast<int>(mi.rcWork.bottom - mi.rcWork.top));
    phys_x = mi.rcWork.left + ((mi.rcWork.right - mi.rcWork.left) - phys_w) / 2;
    phys_y = mi.rcWork.top + ((mi.rcWork.bottom - mi.rcWork.top) - phys_h) / 2;
  }
  ::SetWindowPos(hwnd, nullptr, phys_x, phys_y, phys_w, phys_h, SWP_NOZORDER);
}

void FlutterWindow::SetAlwaysOnTopNative(bool enabled) {
  always_on_top_ = enabled;
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  if (is_capsule_mode_) {
    return;  // capsule stays topmost
  }
  ::SetWindowPos(hwnd, enabled ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

flutter::EncodableMap FlutterWindow::BuildWindowStateMap() const {
  flutter::EncodableMap m;
  m[flutter::EncodableValue("mode")] =
      flutter::EncodableValue(is_capsule_mode_ ? "capsule" : "full");
  m[flutter::EncodableValue("launchedAsCapsule")] =
      flutter::EncodableValue(launched_as_capsule_);
  m[flutter::EncodableValue("alwaysOnTop")] =
      flutter::EncodableValue(always_on_top_);
  HWND hwnd = const_cast<FlutterWindow*>(this)->GetHandle();
  RECT rect{};
  double scale = hwnd ? GetDpiScaleForWindow(hwnd) : 1.0;
  if (hwnd && ::GetWindowRect(hwnd, &rect) && scale > 0.0) {
    m[flutter::EncodableValue("x")] =
        flutter::EncodableValue(static_cast<int>(rect.left / scale));
    m[flutter::EncodableValue("y")] =
        flutter::EncodableValue(static_cast<int>(rect.top / scale));
    m[flutter::EncodableValue("width")] = flutter::EncodableValue(
        static_cast<int>((rect.right - rect.left) / scale));
    m[flutter::EncodableValue("height")] = flutter::EncodableValue(
        static_cast<int>((rect.bottom - rect.top) / scale));
  }
  return m;
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_TIMER: {
      if (wparam == kCapsuleHoverTimerId) {
        PollCapsuleProximity();
        return 0;
      }
      if (wparam == kCapsuleAnimTimerId) {
        StepCapsuleTransition();
        return 0;
      }
      break;
    }

    case WM_FONTCHANGE:
      if (flutter_controller_) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;

    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      POINT pt{0, 0};
      ::DragQueryPoint(hdrop, &pt);
      UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      flutter::EncodableList paths;
      for (UINT i = 0; i < count; ++i) {
        UINT char_count = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (char_count == 0) {
          continue;
        }
        std::wstring wide_path(static_cast<size_t>(char_count) + 1, L'\0');
        if (::DragQueryFileW(hdrop, i, wide_path.data(), char_count + 1) > 0) {
          std::string utf8 = Utf8FromUtf16(wide_path.c_str());
          if (!utf8.empty()) {
            paths.push_back(flutter::EncodableValue(utf8));
          }
        }
      }
      ::DragFinish(hdrop);

      if (desktop_channel_ && !paths.empty()) {
        double scale = GetDpiScaleForWindow(hwnd);
        flutter::EncodableMap payload;
        payload[flutter::EncodableValue("paths")] =
            flutter::EncodableValue(paths);
        payload[flutter::EncodableValue("x")] =
            flutter::EncodableValue(static_cast<int>(pt.x / scale));
        payload[flutter::EncodableValue("y")] =
            flutter::EncodableValue(static_cast<int>(pt.y / scale));
        desktop_channel_->InvokeMethod(
            "onFilesDropped",
            std::make_unique<flutter::EncodableValue>(payload));
      }
      return 0;
    }

    case WM_COPYDATA: {
      const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (cds && cds->dwData == 3ULL) {
        intercept_close_ = false;
        SetQuitOnClose(true);
        ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
        return 1;
      }
      if (cds && (cds->dwData == 1ULL || cds->dwData == 2ULL)) {
        if (::IsIconic(hwnd)) {
          ::ShowWindow(hwnd, SW_RESTORE);
        } else {
          ::ShowWindow(hwnd, SW_SHOW);
        }
        ::SetForegroundWindow(hwnd);
        if (desktop_channel_) {
          flutter::EncodableMap payload;
          payload[flutter::EncodableValue("mode")] =
              flutter::EncodableValue(cds->dwData == 2ULL ? "capsule" : "full");
          desktop_channel_->InvokeMethod(
              "onExternalCommand",
              std::make_unique<flutter::EncodableValue>(payload));
        }
        return 1;
      }
      break;
    }

    case WM_NCCALCSIZE: {
      if (!is_capsule_mode_ && wparam == TRUE) {
        if (::IsZoomed(hwnd)) {
          auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
          HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
          MONITORINFO mi{};
          mi.cbSize = sizeof(mi);
          if (::GetMonitorInfoW(mon, &mi)) {
            RECT work = mi.rcWork;
            if (mi.rcWork.left == mi.rcMonitor.left &&
                mi.rcWork.top == mi.rcMonitor.top &&
                mi.rcWork.right == mi.rcMonitor.right &&
                mi.rcWork.bottom == mi.rcMonitor.bottom &&
                (work.bottom - work.top) > 1) {
              work.bottom -= 1;
            }
            params->rgrc[0] = work;
          }
        }
        return 0;
      }
      break;
    }

    case WM_SYSCOMMAND: {
      if (is_capsule_mode_) {
        WPARAM cmd = wparam & 0xFFF0;
        if (cmd == SC_MAXIMIZE || cmd == SC_SIZE) {
          return 0;
        }
      }
      break;
    }

    case WM_WINDOWPOSCHANGING: {
      if (is_capsule_mode_ && !allow_capsule_resize_ &&
          capsule_phys_w_ > 0 && capsule_phys_h_ > 0) {
        auto* wp = reinterpret_cast<WINDOWPOS*>(lparam);
        wp->cx = capsule_phys_w_;
        wp->cy = capsule_phys_h_;
      }
      break;
    }

    case WM_MOUSEMOVE: {
      if (is_capsule_mode_ && is_dragging_capsule_) {
        POINT pt{};
        ::GetCursorPos(&pt);
        int dx = pt.x - capsule_drag_start_cursor_.x;
        int dy = pt.y - capsule_drag_start_cursor_.y;
        int nx = capsule_drag_start_rect_.left + dx;
        int ny = capsule_drag_start_rect_.top + dy;
        ::SetWindowPos(hwnd, nullptr, nx, ny, 0, 0,
                       SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
      }
      break;
    }

    case WM_LBUTTONUP:
    case WM_CAPTURECHANGED: {
      if (is_dragging_capsule_) {
        is_dragging_capsule_ = false;
        if (message == WM_LBUTTONUP) {
          ::ReleaseCapture();
        }
        double scale = GetDpiScaleForWindow(hwnd);
        SnapRectToWorkArea(hwnd, static_cast<int>(28 * scale));
        NotifyCapsuleDockEdge();
        return 0;
      }
      break;
    }

    case WM_GETMINMAXINFO: {
      if (is_capsule_mode_ && capsule_phys_w_ > 0 && capsule_phys_h_ > 0) {
        auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
        mmi->ptMinTrackSize.x = capsule_phys_w_;
        mmi->ptMinTrackSize.y = capsule_phys_h_;
        mmi->ptMaxTrackSize.x = capsule_phys_w_;
        mmi->ptMaxTrackSize.y = capsule_phys_h_;
        return 0;
      }
      if (!is_capsule_mode_) {
        HMONITOR mon = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (::GetMonitorInfoW(mon, &mi)) {
          auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
          int work_w = mi.rcWork.right - mi.rcWork.left;
          int work_h = mi.rcWork.bottom - mi.rcWork.top;
          if (mi.rcWork.left == mi.rcMonitor.left &&
              mi.rcWork.top == mi.rcMonitor.top &&
              mi.rcWork.right == mi.rcMonitor.right &&
              mi.rcWork.bottom == mi.rcMonitor.bottom &&
              work_h > 1) {
            work_h -= 1;
          }
          mmi->ptMaxPosition.x = mi.rcWork.left - mi.rcMonitor.left;
          mmi->ptMaxPosition.y = mi.rcWork.top - mi.rcMonitor.top;
          mmi->ptMaxSize.x = work_w;
          mmi->ptMaxSize.y = work_h;
          mmi->ptMaxTrackSize.x =
              std::max<LONG>(mmi->ptMaxTrackSize.x, work_w);
          mmi->ptMaxTrackSize.y =
              std::max<LONG>(mmi->ptMaxTrackSize.y, work_h);
          return 0;
        }
      }
      break;
    }

    case WM_NCHITTEST: {
      if (is_capsule_mode_) {
        LRESULT hit = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
        if (hit >= HTLEFT && hit <= HTBOTTOMRIGHT) {
          return HTCLIENT;
        }
        return hit;
      }
      if (!::IsZoomed(hwnd)) {
        RECT wr{};
        if (::GetWindowRect(hwnd, &wr)) {
          int x = GET_X_LPARAM(lparam);
          int y = GET_Y_LPARAM(lparam);
          int border = static_cast<int>(6 * GetDpiScaleForWindow(hwnd));
          bool left = x >= wr.left && x < wr.left + border;
          bool right = x <= wr.right && x > wr.right - border;
          bool top = y >= wr.top && y < wr.top + border;
          bool bottom = y <= wr.bottom && y > wr.bottom - border;
          if (top && left) return HTTOPLEFT;
          if (top && right) return HTTOPRIGHT;
          if (bottom && left) return HTBOTTOMLEFT;
          if (bottom && right) return HTBOTTOMRIGHT;
          if (left) return HTLEFT;
          if (right) return HTRIGHT;
          if (top) return HTTOP;
          if (bottom) return HTBOTTOM;
        }
      }
      return HTCLIENT;
    }

    case WM_EXITSIZEMOVE: {
      if (is_capsule_mode_) {
        double scale = GetDpiScaleForWindow(hwnd);
        SnapRectToWorkArea(hwnd, static_cast<int>(28 * scale));
        return 0;
      }
      break;
    }

    case WM_CLOSE: {
      if (intercept_close_ && desktop_channel_) {
        desktop_channel_->InvokeMethod("onCloseRequested", nullptr);
        return 0;
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
