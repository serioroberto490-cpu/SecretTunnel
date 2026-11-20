#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <array>
#include <chrono>
#include <cstdlib>
#include <iostream>
#include <thread>
#include "public.sdk/source/vst/hosting/module.h"
#include "public.sdk/source/vst/hosting/hostclasses.h"
#include "public.sdk/source/vst/hosting/parameterchanges.h"
#include "public.sdk/source/vst/hosting/processdata.h"
#include "pluginterfaces/vst/ivsteditcontroller.h"
#include "pluginterfaces/gui/iplugview.h"
#include "tunnel_audio/windows_bridge.h"
#include "tunnel_audio/windows_crypto.h"
#include "tunnel_audio/windows_sender.h"

void require(bool value, const char* message) {
  if (!value) { std::cerr << message << '\n'; std::exit(1); }
}

int main(int argc, char** argv) {
  using namespace Steinberg;
  using namespace Steinberg::Vst;
  require(argc == 2, "Expected plugin bundle path");
  std::string error;
  auto module = VST3::Hosting::Module::create(argv[1], error);
  if (!module) { std::cerr << error << '\n'; return 1; }
  HostApplication host;
  const auto& factory = module->getFactory();
  IPtr<IComponent> component;
  IPtr<IEditController> controller;
  for (const auto& info : factory.classInfos()) {
    if (info.category() == kVstAudioEffectClass)
      component = factory.createInstance<IComponent>(info.ID());
    if (info.category() == kVstComponentControllerClass)
      controller = factory.createInstance<IEditController>(info.ID());
  }
  require(component && controller, "Factory classes");
  require(component->initialize(&host) == kResultOk, "Initialize processor");
  require(controller->initialize(&host) == kResultOk, "Initialize controller");
  FUnknownPtr<IAudioProcessor> processor(component);
  require(processor != nullptr, "Audio processor interface");
  ProcessSetup setup{};
  setup.processMode = kRealtime;
  setup.symbolicSampleSize = kSample32;
  setup.sampleRate = 48000;
  setup.maxSamplesPerBlock = 128;
  require(processor->setupProcessing(setup) == kResultOk, "Setup processing");
  component->activateBus(kAudio, kInput, 0, true);
  component->activateBus(kAudio, kOutput, 0, true);
  require(component->setActive(true) == kResultOk, "Activate processor");
  require(processor->setProcessing(true) == kResultOk, "Start processor");
  require(processor->getLatencySamples() == 0, "Local latency must stay zero");

  // Test-only native consumer: no Flutter channel or network connection.
  const auto name = tunnel_audio::bridgeName(L"Capture");
  auto mapping = OpenFileMappingW(FILE_MAP_ALL_ACCESS, FALSE, name.c_str());
  require(mapping != nullptr, "Plugin published bridge");
  auto* shared = static_cast<tunnel_audio::SharedCapture*>(
      MapViewOfFile(mapping, FILE_MAP_ALL_ACCESS, 0, 0, sizeof(tunnel_audio::SharedCapture)));
  require(shared != nullptr, "Map plugin bridge");
  shared->ring.discard();
  shared->listener_attached.store(1);
  HostProcessData data;
  require(data.prepare(*component, 128, kSample32), "Prepare host audio buffers");
  data.numSamples = 128;
  data.processMode = kRealtime;
  ParameterChanges parameters;
  ParamID id = 100;
  int32 parameter_index = 0, point_index = 0;
  auto* queue = parameters.addParameterData(id, parameter_index);
  queue->addPoint(0, 1.0, point_index);
  data.inputParameterChanges = &parameters;
  for (int i = 0; i < 128; ++i) {
    data.inputs[0].channelBuffers32[0][i] = static_cast<float>(i) / 256;
    data.inputs[0].channelBuffers32[1][i] = -static_cast<float>(i) / 256;
  }
  data.inputs[0].silenceFlags = 0;
  require(processor->process(data) == kResultOk, "Process actual plugin");
  std::array<float, 256> captured{};
  require(shared->ring.pop(captured.data(), 128) == 128, "Native capture from actual plugin");
  for (int i = 0; i < 128; ++i) {
    require(data.outputs[0].channelBuffers32[0][i] == data.inputs[0].channelBuffers32[0][i] &&
      data.outputs[0].channelBuffers32[1][i] == data.inputs[0].channelBuffers32[1][i],
      "Plugin changed local audio");
    require(captured[i * 2] == data.inputs[0].channelBuffers32[0][i] &&
      captured[i * 2 + 1] == data.inputs[0].channelBuffers32[1][i], "Capture stereo order");
  }
  data.processMode = kPrefetch;
  require(processor->process(data) == kResultOk, "Prefetch remains transparent");
  require(shared->ring.pop(captured.data(), 128) == 0, "Do not capture anticipative rendering");

  // Full native path: actual VST3 -> IPC -> sender -> authenticated UDP.
  shared->listener_attached.store(0);
  data.processMode = kRealtime;
  processor->process(data);
  WSADATA wsa{};
  require(WSAStartup(MAKEWORD(2, 2), &wsa) == 0, "network receiver");
  const auto receiver = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  sockaddr_in address{};
  address.sin_family = AF_INET;
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  require(bind(receiver, reinterpret_cast<sockaddr*>(&address), sizeof(address)) == 0, "receiver bind");
  int address_size = sizeof(address);
  getsockname(receiver, reinterpret_cast<sockaddr*>(&address), &address_size);
  DWORD receive_timeout = 2000;
  setsockopt(receiver, SOL_SOCKET, SO_RCVTIMEO,
      reinterpret_cast<const char*>(&receive_timeout), sizeof(receive_timeout));
  tunnel_audio::SessionKey key{};
  tunnel_audio::SessionId session{};
  tunnel_audio::PacketCrypto codec(key);
  tunnel_audio::WindowsSender sender;
  const int udp_port = sender.start("127.0.0.1", ntohs(address.sin_port), session, key);
  require(udp_port > 0, "actual plugin sender start");
  address.sin_port = htons(static_cast<u_short>(udp_port));
  const auto heartbeat_header = tunnel_audio::header(session, 0, false);
  std::array<std::uint8_t, 9> ready{};
  std::array<std::uint8_t, 65> heartbeat{};
  codec.encrypt(heartbeat_header.data(), ready.data(), 9, heartbeat.data());
  sendto(receiver, reinterpret_cast<const char*>(heartbeat.data()), 65, 0,
      reinterpret_cast<sockaddr*>(&address), sizeof(address));
  const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(2);
  while (!shared->listener_attached.load() && std::chrono::steady_clock::now() < deadline)
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  require(shared->listener_attached.load() == 1, "actual plugin endpoint authentication");
  processor->process(data);
  std::array<std::uint8_t, tunnel_audio::kDatagramBytes> wire{};
  std::array<float, 256> audio{};
  const int received = recv(receiver, reinterpret_cast<char*>(wire.data()),
      static_cast<int>(wire.size()), 0);
  require(received == static_cast<int>(wire.size()) &&
      codec.decrypt(wire.data(), static_cast<ULONG>(received),
          reinterpret_cast<std::uint8_t*>(audio.data())), "decrypt actual plugin audio");
  for (int i = 0; i < 128; ++i) {
    require(audio[i * 2] == data.inputs[0].channelBuffers32[0][i] &&
        audio[i * 2 + 1] == data.inputs[0].channelBuffers32[1][i],
        "VST3 audio changed on encrypted transport");
  }
  sender.stop();
  closesocket(receiver);
  WSACleanup();

  auto* view = controller->createView(ViewType::kEditor);
  require(view != nullptr, "Create editor");
  const auto parent = CreateWindowExW(0, L"STATIC", L"Tunnel isolated view test",
      WS_POPUP, 0, 0, 420, 280, nullptr, nullptr, GetModuleHandle(nullptr), nullptr);
  require(parent != nullptr, "Create hidden editor host");
  require(view->attached(parent, kPlatformTypeHWND) == kResultOk, "Attach Win32 view");
  controller->setParamNormalized(100, 1.0);
  MSG message{};
  while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
    TranslateMessage(&message);
    DispatchMessageW(&message);
  }
  const auto child = GetWindow(parent, GW_CHILD);
  require(child != nullptr, "Editor child window");
  for (int i = 0; i < 3; ++i) SendMessageW(child, WM_TIMER, 1, 0);
  UpdateWindow(child);
  require(view->removed() == kResultOk, "Remove view and stop timers");
  view->release();
  DestroyWindow(parent);
  processor->setProcessing(false);
  component->setActive(false);
  require(shared->source_alive.load() == 0, "Closing plugin clears source metadata");
  UnmapViewOfFile(shared);
  CloseHandle(mapping);
  controller->terminate();
  component->terminate();
  std::cout << "OK: real VST3 -> shared PCM -> encrypted UDP, transparent output, prefetch guard, editor lifecycle\n";
}
