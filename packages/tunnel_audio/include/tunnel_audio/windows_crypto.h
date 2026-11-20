#pragma once
#include <windows.h>
#include <bcrypt.h>
#include "wire.h"

namespace tunnel_audio {
// Windows CNG implements AES-256-GCM. No home-grown cryptographic primitive.
// A fresh key is required for EVERY session. Direction is part of the nonce.
class PacketCrypto {
 public:
  explicit PacketCrypto(const SessionKey& key) {
    if (BCryptOpenAlgorithmProvider(&algorithm_, BCRYPT_AES_ALGORITHM, nullptr, 0) < 0)
      return;
    if (BCryptSetProperty(algorithm_, BCRYPT_CHAINING_MODE,
        reinterpret_cast<PUCHAR>(const_cast<wchar_t*>(BCRYPT_CHAIN_MODE_GCM)),
        sizeof(BCRYPT_CHAIN_MODE_GCM), 0) < 0) return;
    if (BCryptGenerateSymmetricKey(algorithm_, &key_, nullptr, 0,
        const_cast<PUCHAR>(key.data()), static_cast<ULONG>(key.size()), 0) < 0)
      key_ = nullptr;
  }
  PacketCrypto(const PacketCrypto&) = delete;
  PacketCrypto& operator=(const PacketCrypto&) = delete;
  ~PacketCrypto() {
    if (key_) BCryptDestroyKey(key_);
    if (algorithm_) BCryptCloseAlgorithmProvider(algorithm_, 0);
  }
  bool ready() const noexcept { return key_ != nullptr; }
  bool encrypt(const std::uint8_t* hdr, const std::uint8_t* plain,
               ULONG length, std::uint8_t* out) {
    if (!ready()) return false;
    std::memcpy(out, hdr, kHeaderBytes);
    auto iv = nonce(hdr);
    BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
    BCRYPT_INIT_AUTH_MODE_INFO(info);
    info.pbNonce = iv.data(); info.cbNonce = static_cast<ULONG>(iv.size());
    info.pbAuthData = out; info.cbAuthData = static_cast<ULONG>(kHeaderBytes);
    info.pbTag = out + kHeaderBytes + length; info.cbTag = static_cast<ULONG>(kTagBytes);
    ULONG written = 0;
    return BCryptEncrypt(key_, const_cast<PUCHAR>(plain), length, &info,
        nullptr, 0, out + kHeaderBytes, length, &written, 0) >= 0 && written == length;
  }
  bool decrypt(std::uint8_t* packet, ULONG length, std::uint8_t* plain) {
    if (!ready() || length < kHeaderBytes + kTagBytes) return false;
    const auto payload = length - static_cast<ULONG>(kHeaderBytes + kTagBytes);
    auto iv = nonce(packet);
    BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
    BCRYPT_INIT_AUTH_MODE_INFO(info);
    info.pbNonce = iv.data(); info.cbNonce = static_cast<ULONG>(iv.size());
    info.pbAuthData = packet; info.cbAuthData = static_cast<ULONG>(kHeaderBytes);
    info.pbTag = packet + kHeaderBytes + payload; info.cbTag = static_cast<ULONG>(kTagBytes);
    ULONG written = 0;
    return BCryptDecrypt(key_, packet + kHeaderBytes, payload, &info, nullptr,
        0, plain, payload, &written, 0) >= 0 && written == payload;
  }
 private:
  BCRYPT_ALG_HANDLE algorithm_ = nullptr;
  BCRYPT_KEY_HANDLE key_ = nullptr;
};
}  // namespace tunnel_audio
