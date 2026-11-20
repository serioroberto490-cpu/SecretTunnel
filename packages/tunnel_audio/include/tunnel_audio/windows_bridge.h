#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <sddl.h>
#include <new>
#include <string>

#include "capture.h"

namespace tunnel_audio {

// Per interactive logon session AND user SID. Another Windows user's plugin
// must not attach to this user's Tunnel. Processes running as this same user
// remain inside the OS trust boundary, like other local audio applications.
inline std::wstring currentUserSid() {
  HANDLE token = nullptr;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return {};
  DWORD bytes = 0;
  GetTokenInformation(token, TokenUser, nullptr, 0, &bytes);
  std::string storage(bytes, '\0');
  if (!GetTokenInformation(token, TokenUser, storage.data(), bytes, &bytes)) {
    CloseHandle(token);
    return {};
  }
  auto* user = reinterpret_cast<TOKEN_USER*>(storage.data());
  LPWSTR sid = nullptr;
  const bool ok = ConvertSidToStringSidW(user->User.Sid, &sid) != FALSE;
  CloseHandle(token);
  if (!ok) return {};
  std::wstring result = sid;
  LocalFree(sid);
  return result;
}

inline std::wstring bridgeName(const wchar_t* kind) {
  const auto sid = currentUserSid();
  if (sid.empty()) return {};
  return L"Local\\Tunnel.Audio.v1." + sid + L"." + kind;
}

class UserOnlySecurity {
 public:
  UserOnlySecurity() {
    const auto sid = currentUserSid();
    if (sid.empty()) return;
    const auto sddl = L"D:P(A;;GA;;;" + sid + L")";
    if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
        sddl.c_str(), SDDL_REVISION_1, &descriptor_, nullptr)) return;
    attributes_.nLength = sizeof(attributes_);
    attributes_.lpSecurityDescriptor = descriptor_;
    attributes_.bInheritHandle = FALSE;
  }
  ~UserOnlySecurity() { if (descriptor_) LocalFree(descriptor_); }
  UserOnlySecurity(const UserOnlySecurity&) = delete;
  UserOnlySecurity& operator=(const UserOnlySecurity&) = delete;
  SECURITY_ATTRIBUTES* get() noexcept { return descriptor_ ? &attributes_ : nullptr; }
 private:
  PSECURITY_DESCRIPTOR descriptor_ = nullptr;
  SECURITY_ATTRIBUTES attributes_{};
};

class WindowsBridge {
 public:
  WindowsBridge() = default;
  WindowsBridge(const WindowsBridge&) = delete;
  WindowsBridge& operator=(const WindowsBridge&) = delete;
  ~WindowsBridge() { close(); }

  // Called on activation, never from the audio callback. One publisher is
  // allowed in this prototype; a second plugin remains a transparent effect.
  bool openPublisher() {
    close();
    const auto owner_name = bridgeName(L"Publisher");
    const auto map_name = bridgeName(L"Capture");
    if (owner_name.empty() || map_name.empty()) return false;
    UserOnlySecurity security;
    if (!security.get()) return false;
    owner_ = CreateMutexW(security.get(), FALSE, owner_name.c_str());
    if (!owner_) return false;
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
      close();
      return false;
    }
    mapping_ = CreateFileMappingW(INVALID_HANDLE_VALUE, security.get(), PAGE_READWRITE,
        0, static_cast<DWORD>(sizeof(SharedCapture)), map_name.c_str());
    if (!mapping_) { close(); return false; }
    const bool fresh = GetLastError() != ERROR_ALREADY_EXISTS;
    capture_ = static_cast<SharedCapture*>(
        MapViewOfFile(mapping_, FILE_MAP_ALL_ACCESS, 0, 0, sizeof(SharedCapture)));
    if (!capture_) { close(); return false; }
    if (fresh) {
      new (capture_) SharedCapture();
      capture_->version.store(kBridgeVersion, std::memory_order_release);
    } else if (capture_->version.load(std::memory_order_acquire) != kBridgeVersion) {
      close();
      return false;
    }
    // A crashed/closed publisher cannot leave a new publisher sending to an
    // old listener. A new consent/session handshake is required.
    capture_->listener_attached.store(0, std::memory_order_release);
    publisher_ = true;
    capture_->source_enabled.store(0, std::memory_order_relaxed);
    capture_->source_alive.store(1, std::memory_order_release);
    return true;
  }

  bool openObserver() {
    close();
    const auto name = bridgeName(L"Capture");
    if (name.empty()) return false;
    mapping_ = OpenFileMappingW(FILE_MAP_READ, FALSE, name.c_str());
    if (!mapping_) return false;
    capture_ = static_cast<SharedCapture*>(
        MapViewOfFile(mapping_, FILE_MAP_READ, 0, 0, sizeof(SharedCapture)));
    if (!capture_ ||
        capture_->version.load(std::memory_order_acquire) != kBridgeVersion) {
      close();
      return false;
    }
    return true;
  }

  bool openConsumer() {
    close();
    const auto owner_name = bridgeName(L"Consumer");
    const auto map_name = bridgeName(L"Capture");
    UserOnlySecurity security;
    if (!security.get() || owner_name.empty() || map_name.empty()) return false;
    owner_ = CreateMutexW(security.get(), FALSE, owner_name.c_str());
    if (!owner_ || GetLastError() == ERROR_ALREADY_EXISTS) { close(); return false; }
    mapping_ = OpenFileMappingW(FILE_MAP_ALL_ACCESS, FALSE, map_name.c_str());
    if (!mapping_) { close(); return false; }
    capture_ = static_cast<SharedCapture*>(
        MapViewOfFile(mapping_, FILE_MAP_ALL_ACCESS, 0, 0, sizeof(SharedCapture)));
    if (!capture_ || capture_->version.load() != kBridgeVersion ||
        !capture_->source_alive.load() || !capture_->source_enabled.load() ||
        !capture_->realtime.load() || capture_->sample_rate.load() != 48000) {
      close(); return false;
    }
    consumer_ = true;
    capture_->ring.discard();
    // Start copying only after the remote has authenticated its UDP endpoint.
    capture_->listener_attached.store(0, std::memory_order_release);
    return true;
  }

  void close() noexcept {
    if (capture_ && consumer_) {
      capture_->listener_attached.store(0, std::memory_order_release);
    }
    if (capture_ && publisher_) {
      capture_->source_alive.store(0, std::memory_order_release);
      capture_->source_enabled.store(0, std::memory_order_relaxed);
      capture_->listener_attached.store(0, std::memory_order_release);
    }
    if (capture_) UnmapViewOfFile(capture_);
    if (mapping_) CloseHandle(mapping_);
    if (owner_) CloseHandle(owner_);
    capture_ = nullptr;
    mapping_ = nullptr;
    owner_ = nullptr;
    publisher_ = false;
    consumer_ = false;
  }

  SharedCapture* get() const noexcept { return capture_; }

 private:
  HANDLE owner_ = nullptr;
  HANDLE mapping_ = nullptr;
  SharedCapture* capture_ = nullptr;
  bool publisher_ = false;
  bool consumer_ = false;
};

}  // namespace tunnel_audio
