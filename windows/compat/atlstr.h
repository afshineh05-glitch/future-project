#pragma once

#include <windows.h>

#include <string>

// Minimal CA2W compatibility helper used by flutter_secure_storage_windows.
// It intentionally implements only the API that plugin needs.
class CA2W {
 public:
  explicit CA2W(const char* value) {
    if (value == nullptr) {
      m_psz = L"";
      return;
    }

    const int size = MultiByteToWideChar(CP_UTF8, 0, value, -1, nullptr, 0);
    if (size <= 0) {
      m_psz = L"";
      return;
    }

    value_.resize(static_cast<size_t>(size));
    MultiByteToWideChar(CP_UTF8, 0, value, -1, value_.data(), size);
    m_psz = value_.data();
  }

  wchar_t* m_psz;

 private:
  std::wstring value_;
};

class CW2A {
 public:
  explicit CW2A(const wchar_t* value) {
    if (value == nullptr) {
      m_psz = const_cast<char*>("");
      return;
    }

    const int size = WideCharToMultiByte(CP_UTF8, 0, value, -1, nullptr, 0,
                                         nullptr, nullptr);
    if (size <= 0) {
      m_psz = const_cast<char*>("");
      return;
    }

    value_.resize(static_cast<size_t>(size));
    WideCharToMultiByte(CP_UTF8, 0, value, -1, value_.data(), size, nullptr,
                        nullptr);
    m_psz = value_.data();
  }

  operator const char*() const { return m_psz; }

  char* m_psz;

 private:
  std::string value_;
};
