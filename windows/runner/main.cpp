#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// MSIX registers this protocol for installed builds. Debug builds launched
// directly by Flutter are not installed, so register the current executable
// for the current Windows user as well. This keeps password-recovery links
// working during development without requiring administrator privileges.
void RegisterMuscleUpProtocol() {
  wchar_t executable_path[MAX_PATH];
  const DWORD path_length =
      ::GetModuleFileNameW(nullptr, executable_path, MAX_PATH);
  if (path_length == 0 || path_length == MAX_PATH) {
    return;
  }

  constexpr wchar_t kProtocolKey[] =
      L"Software\\Classes\\io.muscleup.app";
  HKEY protocol_key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, kProtocolKey, 0, nullptr, 0,
                        KEY_WRITE, nullptr, &protocol_key, nullptr) !=
      ERROR_SUCCESS) {
    return;
  }

  constexpr wchar_t kDescription[] = L"URL:MuscleUp Password Recovery";
  ::RegSetValueExW(protocol_key, nullptr, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(kDescription),
                   sizeof(kDescription));
  constexpr wchar_t kEmptyValue[] = L"";
  ::RegSetValueExW(protocol_key, L"URL Protocol", 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(kEmptyValue),
                   sizeof(kEmptyValue));
  ::RegCloseKey(protocol_key);

  HKEY command_key = nullptr;
  const std::wstring command_key_path =
      std::wstring(kProtocolKey) + L"\\shell\\open\\command";
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, command_key_path.c_str(), 0,
                        nullptr, 0, KEY_WRITE, nullptr, &command_key,
                        nullptr) != ERROR_SUCCESS) {
    return;
  }

  const std::wstring command =
      L"\"" + std::wstring(executable_path) + L"\" \"%1\"";
  ::RegSetValueExW(command_key, nullptr, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(command.c_str()),
                   static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  ::RegCloseKey(command_key);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  RegisterMuscleUpProtocol();

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"MuscleUp", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
