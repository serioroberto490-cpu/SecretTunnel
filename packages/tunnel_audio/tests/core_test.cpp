#include <array>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <thread>
#include "tunnel_audio/capture.h"
#ifdef _WIN32
#include "tunnel_audio/windows_bridge.h"
#endif

void require(bool condition, const char* reason) {
  if (!condition) { std::cerr << reason << '\n'; std::exit(1); }
}

int main() {
  using namespace tunnel_audio;
  PcmRing<8> ring;
  float left[8]{1, 2, 3, 4, 5, 6, 7, 8};
  float right[8]{-1, -2, -3, -4, -5, -6, -7, -8};
  float output[16]{};
  require(ring.push(left, right, 8), "initial push");
  require(!ring.push(left, right, 1), "overflow must not overwrite");
  require(ring.dropped() == 1, "drop counter");
  require(ring.pop(output, 5) == 5, "partial read");
  require(ring.push(left, right, 5), "wrapped write");
  require(ring.pop(output, 8) == 8, "wrapped read");
  require(output[0] == 6 && output[1] == -6 &&
          output[6] == 1 && output[7] == -1, "stereo and order");
  require(ring.pop(output, 8) == 0, "empty queue");
  require(ring.push(left, right, 8), "push before new listener");
  ring.discard();
  require(ring.pop(output, 8) == 0, "never replay previous listener");

  SharedCapture capture;
  capture.listener_attached.store(1);
  double in_l[3]{0.123456789012345, -0.2, 1.25};
  double in_r[3]{0.9, -0.987654321012345, -1.25};
  double out_l[3]{}, out_r[3]{};
  processStereo(in_l, in_r, out_l, out_r, 3, &capture, true, true, 48000);
  require(std::memcmp(in_l, out_l, sizeof(in_l)) == 0 &&
          std::memcmp(in_r, out_r, sizeof(in_r)) == 0, "local 64bit path changed");
  require(capture.ring.pop(output, 8) == 3, "48k live capture");
  require(output[0] == static_cast<float>(in_l[0]), "network float conversion");
  processStereo(in_l, in_r, in_l, in_r, 3, &capture, true, false, 48000);
  processStereo(in_l, in_r, out_l, out_r, 3, &capture, false, true, 48000);
  processStereo(in_l, in_r, out_l, out_r, 3, &capture, true, true, 96000);
  capture.listener_attached.store(0);
  processStereo(in_l, in_r, out_l, out_r, 3, &capture, true, true, 48000);
  require(capture.ring.pop(output, 8) == 0,
          "offline, disabled, unsupported rate or no listener must not capture");

  PcmRing<1024> concurrent;
  constexpr std::size_t count = 200000;
  std::thread producer([&] {
    for (std::size_t i = 0; i < count; ++i) {
      float l = static_cast<float>(i), r = -l;
      while (!concurrent.push(&l, &r, 1)) std::this_thread::yield();
    }
  });
  for (std::size_t i = 0; i < count; ++i) {
    while (concurrent.pop(output, 1) == 0) std::this_thread::yield();
    require(output[0] == static_cast<float>(i) &&
            output[1] == -static_cast<float>(i), "SPSC concurrency corruption");
  }
  producer.join();
#ifdef _WIN32
  WindowsBridge publisher;
  WindowsBridge second;
  WindowsBridge observer;
  require(publisher.openPublisher(), "publisher mapping");
  require(!second.openPublisher(), "a second producer must not steal the source");
  require(observer.openObserver(), "desktop observes the same mapping");
  require(observer.get()->source_alive.load() == 1, "publisher advertised");
  publisher.close();
  require(observer.get()->source_alive.load() == 0, "normal close clears source");
#endif
  std::cout << "OK: bounded SPSC, stereo, transparent 64bit path, capture guards, "
               "200000 concurrent frames, Windows bridge\n";
}
