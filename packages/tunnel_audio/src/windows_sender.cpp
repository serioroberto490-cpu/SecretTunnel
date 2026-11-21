#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <atomic>
#include <chrono>
#include <limits>
#include <optional>
#include <thread>
#include "tunnel_audio/windows_sender.h"
#include "tunnel_audio/windows_bridge.h"
#include "tunnel_audio/windows_crypto.h"

namespace tunnel_audio {
struct WindowsSender::State {
  std::atomic<bool> active{false};
  std::atomic<bool> playing{false};
  std::atomic<std::uint64_t> packets{0};
  std::atomic<SourceIssue> issue{SourceIssue::none};
  std::atomic<bool> endpoint_confirmed{false};
  std::thread worker;
};
WindowsSender::WindowsSender() : state_(std::make_unique<State>()) {}
WindowsSender::~WindowsSender() { stop(); }
void WindowsSender::stop() {
  state_->active.store(false);
  if (state_->worker.joinable()) state_->worker.join();
  state_->playing.store(false);
}
SenderStatus WindowsSender::status() const {
  return {state_->active.load(), state_->playing.load(), state_->packets.load(),
      state_->issue.load(), state_->endpoint_confirmed.load()};
}
int WindowsSender::start(const std::string& ipv4, int port,
                         const SessionId& session, const SessionKey& key) {
  if (state_->active.load()) { state_->issue.store(SourceIssue::occupied); return 0; }
  if (port < 1 || port > 65535) return 0;
  stop();
  state_->endpoint_confirmed.store(false);
  state_->packets.store(0);
  WindowsBridge observer;
  const bool visible = observer.openObserver();
  const auto issue = sourceIssue(visible ? observer.get() : nullptr);
  state_->issue.store(issue);
  if (issue != SourceIssue::none) return 0;
  state_->issue.store(SourceIssue::network);
  WSADATA data{};
  if (WSAStartup(MAKEWORD(2, 2), &data) != 0) return 0;
  const auto socket = ::socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  if (socket == INVALID_SOCKET) { WSACleanup(); return 0; }
  sockaddr_in remote{}, local{};
  remote.sin_family = AF_INET;
  remote.sin_port = htons(static_cast<u_short>(port));
  local.sin_family = AF_INET;
  local.sin_addr.s_addr = htonl(INADDR_ANY);
  u_long nonblocking = 1;
  int local_size = sizeof(local);
  if (inet_pton(AF_INET, ipv4.c_str(), &remote.sin_addr) != 1 ||
      bind(socket, reinterpret_cast<sockaddr*>(&local), sizeof(local)) != 0 ||
      getsockname(socket, reinterpret_cast<sockaddr*>(&local), &local_size) != 0 ||
      ioctlsocket(socket, FIONBIO, &nonblocking) != 0) {
    closesocket(socket); WSACleanup(); return 0;
  }
  auto bridge = std::make_unique<WindowsBridge>();
  if (!bridge->openConsumer()) {
    const auto changed = sourceIssue(observer.get());
    state_->issue.store(changed == SourceIssue::none ? SourceIssue::occupied : changed);
    closesocket(socket); WSACleanup(); return 0;
  }
  auto crypto = std::make_unique<PacketCrypto>(key);
  if (!crypto->ready()) { closesocket(socket); WSACleanup(); return 0; }
  state_->packets.store(0);
  state_->issue.store(SourceIssue::none);
  state_->playing.store(false);
  state_->active.store(true);
  try {
    state_->worker = std::thread([this, socket, remote, session,
        bridge = std::move(bridge), crypto = std::move(crypto)] {
      using Clock = std::chrono::steady_clock;
      const auto started = Clock::now();
       auto last_heartbeat = started, last_frames = started;
       std::optional<Clock::time_point> realtime_gap;
      auto* capture = bridge->get();
      auto processed = capture->processed_frames.load();
      const auto initial_drops = capture->ring.dropped();
      std::uint64_t sequence = 0, heartbeat_sequence = 0, played_frames = 0;
       bool authenticated = false, has_played = false;
      std::array<float, kPacketFrames * 2> pcm{};
      std::array<std::uint8_t, kDatagramBytes> packet{};
      std::array<std::uint8_t, 128> feedback{};
      std::array<std::uint8_t, 9> plain{};
      while (state_->active.load()) {
        const auto now = Clock::now();
        const auto source_issue = sourceIssue(capture);
         const bool realtime = source_issue == SourceIssue::none;
         if (source_issue == SourceIssue::realtime) {
           // Keep the connection during a short DAW transport transition,
           // but never send or retain queued PCM while capture is invalid.
           if (!realtime_gap) realtime_gap = now;
           capture->ring.discard();
           if (now - *realtime_gap >= std::chrono::milliseconds(750)) {
             state_->issue.store(SourceIssue::realtime); break;
           }
         } else if (!realtime) {
           state_->issue.store(source_issue); break;
         } else {
           realtime_gap.reset();
         }
         const auto latest = capture->processed_frames.load();
         if (realtime && latest != processed) { processed = latest; last_frames = now; }
         if (realtime && now - last_frames > std::chrono::seconds(3)) {
          state_->issue.store(SourceIssue::stalled); break;
        }
        if (now - last_heartbeat > std::chrono::seconds(5) ||
            (!has_played && now - started > std::chrono::seconds(10)) ||
            (authenticated && !capture->listener_attached.load())) {
          state_->issue.store(SourceIssue::network); break;
        }
        if (capture->ring.dropped() != initial_drops) {
          state_->issue.store(SourceIssue::overflow); break;
        }
        // Drain at most 8 feedback packets per turn, including hostile traffic.
        for (int i = 0; i < 8; ++i) {
          sockaddr_in from{};
          int from_size = sizeof(from);
          const int count = recvfrom(socket, reinterpret_cast<char*>(feedback.data()),
              static_cast<int>(feedback.size()), 0,
              reinterpret_cast<sockaddr*>(&from), &from_size);
          if (count <= 0) break;
          if (from.sin_addr.s_addr != remote.sin_addr.s_addr ||
              from.sin_port != remote.sin_port ||
              !validHeader(feedback.data(), static_cast<std::size_t>(count), session, false)) continue;
          const auto seq = get64(feedback.data() + 24);
          if (authenticated && seq <= heartbeat_sequence) continue;
          if (!crypto->decrypt(feedback.data(), static_cast<ULONG>(count), plain.data()) ||
              plain[0] > 1) continue;
          if (!authenticated) {
            capture->ring.discard();
            capture->listener_attached.store(1, std::memory_order_release);
          }
          authenticated = true; heartbeat_sequence = seq; last_heartbeat = now;
          state_->endpoint_confirmed.store(true);
          const auto rendered = get64(plain.data() + 1);
           const bool advancing = plain[0] == 1 && rendered > played_frames;
           has_played = has_played || advancing;
           state_->playing.store(advancing);
          played_frames = rendered;
        }
         if (authenticated && realtime && capture->ring.available() >= kPacketFrames) {
          if (sequence >= (std::uint64_t{1} << 63) ||
               capture->ring.pop(pcm.data(), kPacketFrames) != kPacketFrames) break;
           if (sourceIssue(capture) != SourceIssue::none) continue;
          const auto hdr = header(session, sequence++, true);
          if (!crypto->encrypt(hdr.data(), reinterpret_cast<const std::uint8_t*>(pcm.data()),
              static_cast<ULONG>(kAudioBytes), packet.data())) break;
          const auto sent = sendto(socket, reinterpret_cast<const char*>(packet.data()),
              static_cast<int>(packet.size()), 0,
              reinterpret_cast<const sockaddr*>(&remote), sizeof(remote));
          if (sent == static_cast<int>(packet.size())) state_->packets.fetch_add(1);
          continue;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
      }
      bridge->close();
      closesocket(socket);
      WSACleanup();
      state_->playing.store(false);
      state_->active.store(false);
    });
  } catch (...) {
    state_->active.store(false);
    closesocket(socket); WSACleanup(); return 0;
  }
  return ntohs(local.sin_port);
}
}  // namespace tunnel_audio
