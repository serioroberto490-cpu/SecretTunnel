#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <array>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <thread>
#include "tunnel_audio/windows_crypto.h"
#include "tunnel_audio/windows_bridge.h"
#include "tunnel_audio/windows_sender.h"

void require(bool condition, const char* reason) {
  if (!condition) { std::cerr << reason << '\n'; std::exit(1); }
}
std::string hex(const std::uint8_t* data, std::size_t bytes) {
  const char* alphabet = "0123456789abcdef";
  std::string result;
  for (std::size_t i = 0; i < bytes; ++i) {
    result += alphabet[data[i] >> 4]; result += alphabet[data[i] & 15];
  }
  return result;
}
int main() {
  using namespace tunnel_audio;
  SessionKey key{};
  SessionId session{};
  for (std::size_t i = 0; i < key.size(); ++i) key[i] = static_cast<std::uint8_t>(i);
  for (std::size_t i = 0; i < session.size(); ++i) session[i] = static_cast<std::uint8_t>(i);
  PacketCrypto codec(key);
  require(codec.ready(), "CNG GCM initialization");
  std::array<std::uint8_t, kAudioBytes> zeros{}, decoded{};
  std::array<std::uint8_t, kDatagramBytes> encrypted{};
  auto hdr = header(session, 0, true);
  require(codec.encrypt(hdr.data(), zeros.data(), static_cast<ULONG>(zeros.size()),
                        encrypted.data()), "encrypt");
  require(validHeader(encrypted.data(), encrypted.size(), session, true), "header");
  require(codec.decrypt(encrypted.data(), static_cast<ULONG>(encrypted.size()), decoded.data()),
          "authenticate/decrypt");
  require(decoded == zeros, "PCM roundtrip");
  std::cout << "CROSS-PLATFORM VECTOR head=" << hex(encrypted.data() + 40, 32)
            << " tag=" << hex(encrypted.data() + encrypted.size() - 16, 16) << '\n';
  require(hex(encrypted.data() + 40, 32) ==
      "3090926890595edc25fc6fc5096474bb5284d98b0c1944239c3997fcb5e174c7" &&
      hex(encrypted.data() + encrypted.size() - 16, 16) ==
      "c4ef072c6d5172384d89440c5f06d1f2", "CNG/JCE compatibility vector changed");
  encrypted[60] ^= 1;
  require(!codec.decrypt(encrypted.data(), static_cast<ULONG>(encrypted.size()), decoded.data()),
          "ciphertext tamper accepted");
  encrypted[60] ^= 1;
  encrypted[32] ^= 1;
  require(!codec.decrypt(encrypted.data(), static_cast<ULONG>(encrypted.size()), decoded.data()),
          "AAD tamper accepted");

  WSADATA wsa{};
  require(WSAStartup(MAKEWORD(2, 2), &wsa) == 0, "Winsock startup");
  const auto receiver = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  sockaddr_in local{};
  local.sin_family = AF_INET; local.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  require(bind(receiver, reinterpret_cast<sockaddr*>(&local), sizeof(local)) == 0, "bind");
  int length = sizeof(local);
  getsockname(receiver, reinterpret_cast<sockaddr*>(&local), &length);
  DWORD timeout = 2000;
  setsockopt(receiver, SOL_SOCKET, SO_RCVTIMEO,
      reinterpret_cast<const char*>(&timeout), sizeof(timeout));
  WindowsBridge publisher;
  require(publisher.openPublisher(), "publisher");
  auto* capture = publisher.get();
  capture->source_enabled.store(1); capture->sample_rate.store(48000);
  capture->realtime.store(1);
  WindowsSender sender;
  capture->source_enabled.store(0);
  require(sender.start("127.0.0.1", ntohs(local.sin_port), session, key) == 0 &&
      sender.status().issue == SourceIssue::disabled, "disabled source diagnosis");
  capture->source_enabled.store(1);
  capture->sample_rate.store(44100);
  require(sender.start("127.0.0.1", ntohs(local.sin_port), session, key) == 0 &&
      sender.status().issue == SourceIssue::rate, "wrong-rate diagnosis");
  capture->sample_rate.store(48000);
  capture->realtime.store(0);
  require(sender.start("127.0.0.1", ntohs(local.sin_port), session, key) == 0 &&
      sender.status().issue == SourceIssue::realtime, "prefetch/offline diagnosis");
  capture->realtime.store(1);
  const int sender_port = sender.start("127.0.0.1", ntohs(local.sin_port), session, key);
  require(sender_port != 0, "sender start");
  require(capture->listener_attached.load() == 0, "audio before endpoint authentication");
  sockaddr_in destination = local;
  destination.sin_port = htons(static_cast<u_short>(sender_port));
  std::array<std::uint8_t, 65> feedback{};
  std::array<std::uint8_t, 9> feedback_plain{};
  auto hb = header(session, 0, false);
  require(codec.encrypt(hb.data(), feedback_plain.data(), 9, feedback.data()), "heartbeat");
  feedback.back() ^= 1;
  sendto(receiver, reinterpret_cast<const char*>(feedback.data()),
      static_cast<int>(feedback.size()), 0,
      reinterpret_cast<sockaddr*>(&destination), sizeof(destination));
  std::this_thread::sleep_for(std::chrono::milliseconds(20));
  require(capture->listener_attached.load() == 0, "forged heartbeat opened the stream");
  feedback.back() ^= 1;
  sendto(receiver, reinterpret_cast<const char*>(feedback.data()),
      static_cast<int>(feedback.size()), 0,
      reinterpret_cast<sockaddr*>(&destination), sizeof(destination));
  const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(2);
  while (!capture->listener_attached.load() && std::chrono::steady_clock::now() < deadline)
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  require(capture->listener_attached.load() == 1, "endpoint did not authenticate");
  float left[128]{}, right[128]{};
  for (int i = 0; i < 128; ++i) { left[i] = i / 256.0f; right[i] = -left[i]; }
  require(capture->ring.push(left, right, 128), "push real PCM");
  capture->processed_frames.fetch_add(128);
  const int count = recv(receiver, reinterpret_cast<char*>(encrypted.data()),
      static_cast<int>(encrypted.size()), 0);
  require(count == static_cast<int>(encrypted.size()), "receive encrypted audio");
  require(codec.decrypt(encrypted.data(), static_cast<ULONG>(count), decoded.data()),
      "decrypt network audio");
  for (int i = 0; i < 128; ++i) {
    float samples[2]{};
    std::memcpy(samples, decoded.data() + i * 8, 8);
    require(samples[0] == left[i] && samples[1] == right[i], "PCM/stereo changed over UDP");
  }
  feedback_plain[0] = 1; put64(feedback_plain.data() + 1, 128);
  hb = header(session, 1, false);
  codec.encrypt(hb.data(), feedback_plain.data(), 9, feedback.data());
  sendto(receiver, reinterpret_cast<const char*>(feedback.data()), 65, 0,
      reinterpret_cast<sockaddr*>(&destination), sizeof(destination));
  for (int i = 0; i < 100 && !sender.status().playing; ++i)
    std::this_thread::sleep_for(std::chrono::milliseconds(2));
  require(sender.status().playing, "authenticated playback not confirmed");
  hb = header(session, 0, false);  // authentic but stale READY packet
  feedback_plain.fill(0);
  codec.encrypt(hb.data(), feedback_plain.data(), 9, feedback.data());
  sendto(receiver, reinterpret_cast<const char*>(feedback.data()), 65, 0,
      reinterpret_cast<sockaddr*>(&destination), sizeof(destination));
  std::this_thread::sleep_for(std::chrono::milliseconds(20));
  require(sender.status().playing, "replayed heartbeat changed the session");
  capture->realtime.store(0);
  std::this_thread::sleep_for(std::chrono::milliseconds(120));
  require(sender.status().active && capture->listener_attached.load() == 1,
      "brief REAPER mode change must not close the authenticated session");
  capture->processed_frames.fetch_add(128);
  capture->realtime.store(1);
  std::this_thread::sleep_for(std::chrono::milliseconds(20));
  require(capture->ring.push(left, right, 128), "push after realtime resumes");
  require(recv(receiver, reinterpret_cast<char*>(encrypted.data()),
      static_cast<int>(encrypted.size()), 0) == static_cast<int>(encrypted.size()),
      "resume UDP audio on the same session");
  capture->realtime.store(0);
  const auto mode_deadline = std::chrono::steady_clock::now() + std::chrono::seconds(2);
  while (sender.status().active && std::chrono::steady_clock::now() < mode_deadline)
    std::this_thread::sleep_for(std::chrono::milliseconds(5));
  require(!sender.status().active && sender.status().issue == SourceIssue::realtime,
      "sustained non-realtime source must stop with a specific error");
  sender.stop();
  require(!sender.status().active && capture->listener_attached.load() == 0, "stop cleanup");
  // A new session MUST use another key/ID, even in the timeout fixture.
  key[0] ^= 0x80;
  session[0] ^= 0x80;
  capture->realtime.store(1);
  PacketCrypto second_codec(key);
  const int second_port = sender.start("127.0.0.1", ntohs(local.sin_port), session, key);
  require(second_port != 0, "restart with a fresh session");
  destination.sin_port = htons(static_cast<u_short>(second_port));
  feedback_plain.fill(0);
  hb = header(session, 0, false);
  second_codec.encrypt(hb.data(), feedback_plain.data(), 9, feedback.data());
  sendto(receiver, reinterpret_cast<const char*>(feedback.data()), 65, 0,
      reinterpret_cast<sockaddr*>(&destination), sizeof(destination));
  const auto expires = std::chrono::steady_clock::now() + std::chrono::seconds(6);
  while (sender.status().active && std::chrono::steady_clock::now() < expires) {
    // Keep the source alive: it must be the feedback watchdog, not the
    // missing-source watchdog, that closes this abandoned listening session.
  capture->processed_frames.fetch_add(128);
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }
  require(!sender.status().active && capture->listener_attached.load() == 0,
          "missing authenticated feedback did not release the stream");
  sender.stop();
  closesocket(receiver); WSACleanup();
  std::cout << "OK: AES-GCM, tampering/replay rejection, endpoint proof, UDP stereo, stop/watchdog\n";
}
