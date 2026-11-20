#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace tunnel_audio {
constexpr std::size_t kHeaderBytes = 40;
constexpr std::size_t kTagBytes = 16;
constexpr std::size_t kPacketFrames = 128;
constexpr std::size_t kAudioBytes = kPacketFrames * 2 * sizeof(float);
constexpr std::size_t kDatagramBytes = kHeaderBytes + kAudioBytes + kTagBytes;
using SessionId = std::array<std::uint8_t, 16>;
using SessionKey = std::array<std::uint8_t, 32>;

inline void put64(std::uint8_t* out, std::uint64_t value) noexcept {
  for (int i = 0; i < 8; ++i) out[i] = static_cast<std::uint8_t>(value >> (8 * i));
}
inline std::uint64_t get64(const std::uint8_t* in) noexcept {
  std::uint64_t value = 0;
  for (int i = 0; i < 8; ++i) value |= static_cast<std::uint64_t>(in[i]) << (8 * i);
  return value;
}
inline std::array<std::uint8_t, kHeaderBytes> header(
    const SessionId& session, std::uint64_t sequence, bool audio) noexcept {
  std::array<std::uint8_t, kHeaderBytes> out{};
  std::memcpy(out.data(), "TMX1", 4);
  out[4] = audio ? 1 : 2;
  out[5] = audio ? 2 : 0;
  out[6] = audio ? 1 : 0;  // stereo little-endian float32
  std::memcpy(out.data() + 8, session.data(), session.size());
  put64(out.data() + 24, sequence);
  if (audio) {
    out[32] = 0x80; out[33] = 0xbb;  // 48000, uint32 LE
    out[36] = static_cast<std::uint8_t>(kPacketFrames);
  }
  return out;
}
inline std::array<std::uint8_t, 12> nonce(const std::uint8_t* hdr) noexcept {
  std::array<std::uint8_t, 12> out{'T', 'M', 'X', hdr[4]};
  std::memcpy(out.data() + 4, hdr + 24, 8);
  return out;
}
inline bool validHeader(const std::uint8_t* bytes, std::size_t size,
                        const SessionId& session, bool audio) noexcept {
  if (!bytes || size != kHeaderBytes + (audio ? kAudioBytes : 9) + kTagBytes) return false;
  const auto expected = header(session, get64(bytes + 24), audio);
  return std::memcmp(bytes, expected.data(), kHeaderBytes) == 0 &&
      get64(bytes + 24) < (std::uint64_t{1} << 63);
}
}  // namespace tunnel_audio
