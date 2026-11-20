#pragma once

#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstring>

#include "pcm_ring.h"

namespace tunnel_audio {

constexpr std::uint32_t kBridgeVersion = 1;
constexpr std::size_t kCapacityFrames = 16384;

// Windows x64 bridge layout shared by the plugin and the desktop process.
// It contains no pointer, handle, credential or persistent audio.
struct SharedCapture {
  std::atomic<std::uint32_t> version{0};
  std::atomic<std::uint32_t> source_alive{0};
  std::atomic<std::uint32_t> source_enabled{0};
  std::atomic<std::uint32_t> sample_rate{0};
  std::atomic<std::uint32_t> realtime{0};
  std::atomic<std::uint32_t> listener_attached{0};
  std::atomic<std::uint64_t> processed_frames{0};
  PcmRing<kCapacityFrames> ring;
};

// A host can use a 64-bit engine: the *local* path remains 64-bit and bit
// identical. Only the optional network copy is converted to float32.
template <typename Sample>
void processStereo(const Sample* left, const Sample* right, Sample* out_left,
                   Sample* out_right, std::size_t frames, SharedCapture* bridge,
                   bool enabled, bool realtime, std::uint32_t rate) noexcept {
  if (!left || !right || !out_left || !out_right) return;
  if (out_left != left) std::memmove(out_left, left, frames * sizeof(Sample));
  if (out_right != right) std::memmove(out_right, right, frames * sizeof(Sample));
  if (!bridge) return;
  bridge->source_enabled.store(enabled ? 1U : 0U, std::memory_order_relaxed);
  bridge->sample_rate.store(rate, std::memory_order_relaxed);
  bridge->realtime.store(realtime ? 1U : 0U, std::memory_order_relaxed);
  bridge->processed_frames.fetch_add(frames, std::memory_order_relaxed);
  // First proof-of-concept supports only 48k stereo. Never change the DAW's
  // project rate, capture offline renders, or silently label another rate 48k.
  if (enabled && realtime && rate == 48000 &&
      bridge->listener_attached.load(std::memory_order_acquire) != 0) {
    bridge->ring.push(left, right, frames);
  }
}

}  // namespace tunnel_audio
