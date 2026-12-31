#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

struct ExistingWindowSearch {
  HWND hwnd = nullptr;
};

BOOL CALLBACK FindExistingTetraSyncWindow(HWND hwnd, LPARAM lparam) {
  wchar_t cls[128]{};
  if (::GetClassNameW(hwnd, cls, 128) <= 0) {
    return TRUE;
  }
  if (std::wstring(cls) != L"FLUTTER_RUNNER_WIN32_WINDOW") {
    return TRUE;
  }
  wchar_t title[256]{};
  if (::GetWindowTextW(hwnd, title, 256) <= 0) {
    return TRUE;
  }
  if (std::wstring(title).find(L"TetraSync") != std::wstring::npos) {
    auto* found = reinterpret_cast<ExistingWindowSearch*>(lparam);
    found->hwnd = hwnd;
    return FALSE;
  }
  return TRUE;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  (void)instance;
  (void)prev;
  (void)command_line;
  (void)show_command;

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  bool launch_as_capsule = false;
  for (const auto& arg : command_line_arguments) {
    if (arg == "--capsule") {
      launch_as_capsule = true;
      break;
    }
  }

  // Scope single-instance mutex to the current Win32 desktop (so sandboxed
  // desktops never lock out Default desktop) and only exit if a matching
  // window is actually found on this desktop.
  std::wstring mutex_name = L"Local\\TetraSyncDesktopFrontendMutex";
  if (HDESK hdesk = ::GetThreadDesktop(::GetCurrentThreadId())) {
    wchar_t desk_name[128]{};
    DWORD needed = 0;
    if (::GetUserObjectInformationW(hdesk, UOI_NAME, desk_name,
                                    sizeof(desk_name), &needed) &&
        desk_name[0] != L'\0') {
      mutex_name.append(L"_");
      mutex_name.append(desk_name);
    }
  }
  HANDLE single_mutex =
      ::CreateMutexW(nullptr, FALSE, mutex_name.c_str());
  if (single_mutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    ExistingWindowSearch search;
    ::EnumWindows(FindExistingTetraSyncWindow,
                  reinterpret_cast<LPARAM>(&search));
    if (search.hwnd) {
      COPYDATASTRUCT cds{};
      cds.dwData = launch_as_capsule ? 2ULL : 1ULL;
      cds.cbData = 0;
      cds.lpData = nullptr;
      ::SendMessageTimeoutW(search.hwnd, WM_COPYDATA, 0,
                            reinterpret_cast<LPARAM>(&cds), SMTO_ABORTIFHUNG,
                            1500, nullptr);
      if (::IsIconic(search.hwnd)) {
        ::ShowWindow(search.hwnd, SW_RESTORE);
      } else {
        ::ShowWindow(search.hwnd, SW_SHOW);
      }
      ::SetForegroundWindow(search.hwnd);
      ::CloseHandle(single_mutex);
      return EXIT_SUCCESS;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, launch_as_capsule);
  Win32Window::Point origin(40, 40);
  Win32Window::Size size(1360, 860);
  if (!window.Create(L"TetraSync", origin, size)) {
    ::CoUninitialize();
    if (single_mutex) {
      ::CloseHandle(single_mutex);
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (single_mutex) {
    ::CloseHandle(single_mutex);
  }
  return EXIT_SUCCESS;
}
