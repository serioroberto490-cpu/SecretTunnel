#pragma once

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>

namespace tunnel_audio {

#ifdef _MSC_VER
#pragma warning(push)
// Cache-line padding is deliberate: producer and consumer do not contend on
// the same cache line. Do not silence any other compiler warnings.
#pragma warning(disable : 4324)
#endif
// One producer (the DAW callback), one consumer (the transport worker).
// Never overwrites unread samples. A slow receiver drops a whole block instead
// of blocking REAPER or allowing the queue/latency to grow without a bound.
template <std::size_t CapacityFrames>
class PcmRing {
 public:
  static_assert(CapacityFrames > 0, "A ring needs storage");
  static_assert(std::atomic<std::uint64_t>::is_always_lock_free,
                "The audio callback must not acquire an emulated atomic lock");

  template <typename Sample>
  bool push(const Sample* left, const Sample* right, std::size_t frames) noexcept {
    if (!left || !right || frames > CapacityFrames) return false;
    const auto write = write_.load(std::memory_order_relaxed);
    const auto read = read_.load(std::memory_order_acquire);
    if (write - read > CapacityFrames || frames > CapacityFrames - (write - read)) {
      dropped_.fetch_add(frames, std::memory_order_relaxed);
      return false;
    }
    for (std::size_t i = 0; i < frames; ++i) {
      const auto slot = static_cast<std::size_t>((write + i) % CapacityFrames);
      samples_[slot * 2] = static_cast<float>(left[i]);
      samples_[slot * 2 + 1] = static_cast<float>(right[i]);
    }
    write_.store(write + frames, std::memory_order_release);
    return true;
  }

  std::size_t pop(float* interleaved, std::size_t maximum) noexcept {
    if (!interleaved) return 0;
    const auto read = read_.load(std::memory_order_relaxed);
    const auto write = write_.load(std::memory_order_acquire);
    const auto available = write - read;
    if (available > CapacityFrames) return 0;
    const auto count = static_cast<std::size_t>(
        available < maximum ? available : maximum);
    for (std::size_t i = 0; i < count; ++i) {
      const auto slot = static_cast<std::size_t>((read + i) % CapacityFrames);
      interleaved[i * 2] = samples_[slot * 2];
      interleaved[i * 2 + 1] = samples_[slot * 2 + 1];
    }
    read_.store(read + count, std::memory_order_release);
    return count;
  }

  // Consumer only, before accepting a new listening session. Never replay
  // samples that were queued for an earlier listener.
  void discard() noexcept {
    read_.store(write_.load(std::memory_order_acquire),
                std::memory_order_release);
  }

  std::uint64_t dropped() const noexcept {
    return dropped_.load(std::memory_order_relaxed);
  }

  std::size_t available() const noexcept {
    const auto read = read_.load(std::memory_order_acquire);
    const auto write = write_.load(std::memory_order_acquire);
    const auto frames = write - read;
    return frames <= CapacityFrames ? static_cast<std::size_t>(frames) : 0;
  }

 private:
  alignas(64) std::atomic<std::uint64_t> write_{0};
  alignas(64) std::atomic<std::uint64_t> read_{0};
  alignas(64) std::atomic<std::uint64_t> dropped_{0};
  alignas(64) std::array<float, CapacityFrames * 2> samples_{};
};

#ifdef _MSC_VER
#pragma warning(pop)
#endif

}  // namespace tunnel_audio
