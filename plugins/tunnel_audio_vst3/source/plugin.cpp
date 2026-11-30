#include <windows.h>
#include <algorithm>
#include <cmath>
#include <cstring>

#include "public.sdk/source/vst/vstaudioeffect.h"
#include "public.sdk/source/vst/vsteditcontroller.h"
#include "public.sdk/source/main/pluginfactory.h"
#include "pluginterfaces/base/ibstream.h"
#include "pluginterfaces/vst/ivstparameterchanges.h"
#include "pluginterfaces/vst/ivstmessage.h"
#include "base/source/fstreamer.h"
#include "tunnel_audio/windows_bridge.h"

namespace tunnel_plugin {
using namespace Steinberg;
using namespace Steinberg::Vst;
const FUID kProcessorId(0x8B7277A0, 0xE3E948E0, 0x99180C58, 0xE1070172);
const FUID kControllerId(0xFBD552A1, 0x2C1D4AF0, 0x8E0B1BB2, 0x1230F8C4);
constexpr ParamID kEnabled = 100;
constexpr UINT kChanged = WM_APP + 73;
constexpr UINT kStatus = WM_APP + 74;

std::uint32_t integerRate(double rate) {
  return std::isfinite(rate) && rate >= 1 && rate <= 4000000 &&
      rate == std::floor(rate) ? static_cast<std::uint32_t>(rate) : 0U;
}

class Processor final : public AudioEffect {
 public:
  Processor() { setControllerClass(kControllerId); }
  static FUnknown* create(void*) { return static_cast<IAudioProcessor*>(new Processor); }
  tresult PLUGIN_API initialize(FUnknown* context) override {
    const auto result = AudioEffect::initialize(context);
    if (result != kResultOk) return result;
    addAudioInput(STR16("Stereo input"), SpeakerArr::kStereo);
    addAudioOutput(STR16("Stereo output"), SpeakerArr::kStereo);
    return kResultOk;
  }
  tresult PLUGIN_API setBusArrangements(SpeakerArrangement* inputs, int32 num_inputs,
      SpeakerArrangement* outputs, int32 num_outputs) override {
    if (num_inputs != 1 || num_outputs != 1 || !inputs || !outputs ||
        inputs[0] != SpeakerArr::kStereo || outputs[0] != SpeakerArr::kStereo) {
      return kResultFalse;
    }
    return AudioEffect::setBusArrangements(inputs, num_inputs, outputs, num_outputs);
  }
  tresult PLUGIN_API canProcessSampleSize(int32 size) override {
    return size == kSample32 || size == kSample64 ? kResultTrue : kResultFalse;
  }
  tresult PLUGIN_API setActive(TBool active) override {
    // Mapping/Win32 calls are outside process(). A second instance simply
    // passes audio through and cannot hijack the first publisher.
    if (active) published_.store(bridge_.openPublisher());
    else bridge_.close();
    if (!active) published_.store(false);
    return AudioEffect::setActive(active);
  }
  tresult PLUGIN_API setupProcessing(ProcessSetup& setup) override {
    const auto result = AudioEffect::setupProcessing(setup);
    if (result == kResultOk) {
      rate_.store(integerRate(setup.sampleRate));
      mode_.store(setup.processMode);
    }
    return result;
  }
  tresult PLUGIN_API setProcessing(TBool processing) override {
    processing_.store(processing != 0);
    if (!processing && bridge_.get()) {
      bridge_.get()->realtime.store(0, std::memory_order_relaxed);
      // A pause is not a deactivation; the sender limits how long it can wait.
    }
    return kResultOk;
  }
  tresult PLUGIN_API notify(IMessage* request) override {
    if (request && request->getMessageID() &&
        std::strcmp(request->getMessageID(), "Tunnel.StatusRequest") == 0) {
      // Host UI/control thread only: no allocation, messages or Win32 in process().
      auto* reply = allocateMessage();
      if (!reply) return kResultFalse;
      reply->setMessageID("Tunnel.Status");
      auto* attrs = reply->getAttributes();
      attrs->setInt("publisher", published_.load() ? 1 : 0);
      attrs->setInt("enabled", applied_enabled_.load() ? 1 : 0);
      attrs->setInt("processing", processing_.load() ? 1 : 0);
      attrs->setInt("rate", rate_.load());
      attrs->setInt("mode", mode_.load());
      attrs->setInt("stereo", stereo_.load() ? 1 : 0);
      attrs->setInt("frames", static_cast<int64>(frames_.load()));
      const auto sent = sendMessage(reply);
      reply->release();
      return sent;
    }
    return AudioEffect::notify(request);
  }
  tresult PLUGIN_API process(ProcessData& data) override {
    if (data.inputParameterChanges) {
      for (int32 i = 0; i < data.inputParameterChanges->getParameterCount(); ++i) {
        auto* queue = data.inputParameterChanges->getParameterData(i);
        if (!queue || queue->getParameterId() != kEnabled) continue;
        int32 offset = 0;
        ParamValue value = 0;
        const auto count = queue->getPointCount();
        if (count > 0 && queue->getPoint(count - 1, offset, value) == kResultTrue) {
          enabled_ = value >= 0.5;
        }
      }
    }
    applied_enabled_.store(enabled_, std::memory_order_relaxed);
    if (bridge_.get())
      bridge_.get()->source_enabled.store(enabled_ ? 1U : 0U, std::memory_order_relaxed);
    if (data.numInputs < 1 || data.numOutputs < 1 || data.numSamples <= 0) {
      return kResultOk;
    }
    auto& input = data.inputs[0];
    auto& output = data.outputs[0];
    stereo_.store(input.numChannels == 2 && output.numChannels == 2);
    if (!stereo_.load()) {
      if (bridge_.get()) bridge_.get()->realtime.store(0);
      return kResultFalse;
    }
    // kPrefetch is deliberately NOT treated as wall-clock realtime.
    // Disable anticipative FX on the chosen track in this first prototype.
    const bool live = data.processMode == kRealtime;
    // Do not truncate 48000.5 Hz into a supported 48000-Hz stream.
    const auto rate = integerRate(processSetup.sampleRate);
    rate_.store(rate, std::memory_order_relaxed);
    mode_.store(data.processMode, std::memory_order_relaxed);
    frames_.fetch_add(static_cast<std::uint64_t>(data.numSamples), std::memory_order_relaxed);
    if (data.symbolicSampleSize == kSample32) {
      if (!input.channelBuffers32 || !output.channelBuffers32) return kResultOk;
      tunnel_audio::processStereo(input.channelBuffers32[0], input.channelBuffers32[1],
          output.channelBuffers32[0], output.channelBuffers32[1],
          static_cast<std::size_t>(data.numSamples), bridge_.get(), enabled_, live, rate);
    } else if (data.symbolicSampleSize == kSample64) {
      if (!input.channelBuffers64 || !output.channelBuffers64) return kResultOk;
      tunnel_audio::processStereo(input.channelBuffers64[0], input.channelBuffers64[1],
          output.channelBuffers64[0], output.channelBuffers64[1],
          static_cast<std::size_t>(data.numSamples), bridge_.get(), enabled_, live, rate);
    }
    output.silenceFlags = input.silenceFlags;
    return kResultOk;
  }
  tresult PLUGIN_API setState(IBStream* state) override {
    if (!state) return kResultFalse;
    IBStreamer stream(state, kLittleEndian);
    int32 version = 0, enabled = 0;
    if (!stream.readInt32(version) || version != 1 ||
        !stream.readInt32(enabled) || (enabled != 0 && enabled != 1)) return kResultFalse;
    enabled_ = enabled != 0;
    applied_enabled_.store(enabled_);
    return kResultOk;
  }
  tresult PLUGIN_API getState(IBStream* state) override {
    if (!state) return kResultFalse;
    IBStreamer stream(state, kLittleEndian);
    return stream.writeInt32(1) && stream.writeInt32(enabled_ ? 1 : 0)
        ? kResultOk : kResultFalse;
  }
  uint32 PLUGIN_API getLatencySamples() override { return 0; }
 private:
  bool enabled_ = false;
  std::atomic<bool> published_{false}, applied_enabled_{false},
      processing_{false}, stereo_{true};
  std::atomic<std::uint32_t> rate_{0};
  std::atomic<int32> mode_{kOffline};
  std::atomic<std::uint64_t> frames_{0};
  tunnel_audio::WindowsBridge bridge_;
};

class Controller final : public EditController {
 public:
  HWND editor = nullptr;  // UI thread only; no audio frames cross this view.
  std::atomic<int64> publisher{0}, applied{0}, processing{0},
      rate{0}, mode{kOffline}, stereo{0}, frames{0}, replies{0};
  void requestStatus() {
    auto* request = allocateMessage();
    if (!request) return;
    request->setMessageID("Tunnel.StatusRequest");
    sendMessage(request);
    request->release();
  }
  tresult PLUGIN_API notify(IMessage* reply) override {
    if (reply && reply->getMessageID() &&
        std::strcmp(reply->getMessageID(), "Tunnel.Status") == 0) {
      auto* attrs = reply->getAttributes();
      int64 p = 0, e = 0, active = 0, r = 0, m = kOffline, s = 0, f = 0;
      if (!attrs || attrs->getInt("publisher", p) != kResultOk ||
          attrs->getInt("enabled", e) != kResultOk ||
          attrs->getInt("processing", active) != kResultOk ||
          attrs->getInt("rate", r) != kResultOk ||
          attrs->getInt("mode", m) != kResultOk ||
          attrs->getInt("stereo", s) != kResultOk ||
          attrs->getInt("frames", f) != kResultOk) return kResultFalse;
      publisher.store(p); applied.store(e); processing.store(active);
      rate.store(r); mode.store(m); stereo.store(s); frames.store(f);
      replies.fetch_add(1);
      if (editor) PostMessage(editor, kStatus, 0, 0);
      return kResultOk;
    }
    return EditController::notify(reply);
  }
  static FUnknown* create(void*) { return static_cast<IEditController*>(new Controller); }
  tresult PLUGIN_API initialize(FUnknown* context) override {
    const auto result = EditController::initialize(context);
    if (result != kResultOk) return result;
    parameters.addParameter(STR16("Abilita sorgente"), nullptr, 1, 0,
        ParameterInfo::kCanAutomate, kEnabled);
    return kResultOk;
  }
  tresult PLUGIN_API setComponentState(IBStream* state) override {
    if (!state) return kResultFalse;
    IBStreamer stream(state, kLittleEndian);
    int32 version = 0, enabled = 0;
    if (!stream.readInt32(version) || version != 1 ||
        !stream.readInt32(enabled) || (enabled != 0 && enabled != 1)) return kResultFalse;
    setParamNormalized(kEnabled, enabled ? 1.0 : 0.0);
    return kResultOk;
  }
  tresult PLUGIN_API setParamNormalized(ParamID id, ParamValue value) override {
    const bool before = getParamNormalized(kEnabled) >= 0.5;
    const auto result = EditController::setParamNormalized(id, value);
    if (id == kEnabled && editor && before != (value >= 0.5)) {
      PostMessage(editor, kChanged, value >= 0.5 ? 1 : 0, 0);
    }
    return result;
  }
  IPlugView* PLUGIN_API createView(FIDString name) override;
};

class View final : public EditorView {
 public:
  explicit View(Controller* controller) : EditorView(controller), owner_(controller) {
    rect = ViewRect(0, 0, 520, 360);
  }
  ~View() override { removed(); }
  tresult PLUGIN_API isPlatformTypeSupported(FIDString type) override {
    return type && std::strcmp(type, kPlatformTypeHWND) == 0 ? kResultTrue : kResultFalse;
  }
  tresult PLUGIN_API attached(void* parent, FIDString type) override {
    if (!parent || isPlatformTypeSupported(type) != kResultTrue || window_) return kResultFalse;
    WNDCLASSW wc{};
    wc.lpfnWndProc = procedure;
    GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
        GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        reinterpret_cast<LPCWSTR>(&procedure), &instance_);
    wc.hInstance = instance_;
    wc.lpszClassName = L"TunnelAudioEditor.v1";
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    RegisterClassW(&wc);
    window_ = CreateWindowExW(0, wc.lpszClassName, L"Tunnel Audio",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP, 0, 0, 520, 360, static_cast<HWND>(parent),
        nullptr, wc.hInstance, this);
    if (!window_) return kResultFalse;
    owner_->editor = window_;
    SetTimer(window_, 2, 500, nullptr);
    owner_->requestStatus();
    return CPluginView::attached(parent, type);
  }
  tresult PLUGIN_API removed() override {
    if (window_) {
      if (owner_->editor == window_) owner_->editor = nullptr;
      KillTimer(window_, 1);
      KillTimer(window_, 2);
      DestroyWindow(window_);
      window_ = nullptr;
      UnregisterClassW(L"TunnelAudioEditor.v1", instance_);
    }
    return CPluginView::removed();
  }
 private:
  static LRESULT CALLBACK procedure(HWND window, UINT message, WPARAM w, LPARAM l) {
    auto* self = reinterpret_cast<View*>(GetWindowLongPtr(window, GWLP_USERDATA));
    if (message == WM_NCCREATE) {
      self = static_cast<View*>(reinterpret_cast<CREATESTRUCT*>(l)->lpCreateParams);
      SetWindowLongPtr(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    if (!self) return DefWindowProcW(window, message, w, l);
    if (message == WM_ERASEBKGND) return 1;
    if (message == kChanged) {
      self->pose_ = w ? 0 : 8;
      KillTimer(window, 1);
      if (w) SetTimer(window, 1, 75, nullptr);
      SetWindowTextW(window, self->sourceStatus(w != 0).c_str());
      InvalidateRect(window, nullptr, FALSE);
      return 0;
    }
    if (message == kStatus) {
      const auto now = GetTickCount64();
      self->reply_tick_ = now;
      const auto frames = self->owner_->frames.load();
      if (frames != self->seen_frames_) self->progress_tick_ = now;
      self->seen_frames_ = frames;
      SetWindowTextW(window, self->sourceStatus(
          self->owner_->getParamNormalized(kEnabled) >= 0.5).c_str());
      InvalidateRect(window, nullptr, FALSE);
      return 0;
    }
    if (message == WM_TIMER) {
      if (w == 2) self->owner_->requestStatus();
      else if (w == 1 && ++self->pose_ >= 8) KillTimer(window, 1);
      InvalidateRect(window, nullptr, FALSE);
      return 0;
    }
    if (message == WM_LBUTTONDOWN) { SetFocus(window); return 0; }
    if (message == WM_LBUTTONUP) {
      const POINT point{static_cast<short>(LOWORD(l)), static_cast<short>(HIWORD(l))};
      const RECT door{285, 45, 410, 240}, button{20, 245, 500, 268};
      if (PtInRect(&door, point) || PtInRect(&button, point)) self->toggle();
      return 0;
    }
    if (message == WM_KEYUP && (w == VK_SPACE || w == VK_RETURN)) {
      self->toggle();
      return 0;
    }
    if (message == WM_PAINT) {
      PAINTSTRUCT ps{};
      const auto dc = BeginPaint(window, &ps);
      self->paint(dc);
      EndPaint(window, &ps);
      return 0;
    }
    return DefWindowProcW(window, message, w, l);
  }
  void toggle() {
    const bool enabled = owner_->getParamNormalized(kEnabled) < 0.5;
    owner_->beginEdit(kEnabled);
    owner_->setParamNormalized(kEnabled, enabled ? 1 : 0);
    owner_->performEdit(kEnabled, enabled ? 1 : 0);
    owner_->endEdit(kEnabled);
    owner_->requestStatus();
  }
  std::wstring sourceStatus(bool enabled) const {
    if (!enabled) return L"DISABILITATO - clic sulla porta per abilitare";
    const auto now = GetTickCount64();
    if (!reply_tick_ || now - reply_tick_ > 2000)
      return L"VERIFICA - REAPER non conferma lo stato del plugin";
    if (!owner_->publisher.load())
      return L"NON PRONTO - altra istanza VST3 attiva o bridge negato";
    if (owner_->rate.load() != 48000)
      return L"NON PRONTO - imposta il progetto/dispositivo a 48000 Hz";
    if (!owner_->stereo.load()) return L"NON PRONTO - serve un bus stereo";
    if (!owner_->processing.load())
      return L"NON PRONTO - elaborazione sospesa da REAPER";
    if (!owner_->applied.load())
      return L"IN ATTESA - REAPER non ha applicato l'abilitazione";
    if (owner_->mode.load() == kPrefetch)
      return L"NON PRONTO - REAPER invia blocchi FX anticipativi";
    if (owner_->mode.load() == kOffline)
      return L"NON PRONTO - REAPER elabora in modalita' offline";
    if (owner_->mode.load() != kRealtime)
      return L"NON PRONTO - modalita' REAPER non riconosciuta";
    if (!progress_tick_ || now - progress_tick_ > 1500)
      return L"NON PRONTO - nessun audio in elaborazione: premi Play";
    return L"PRONTO - sorgente abilitata, ascolta dal telefono";
  }
  void paint(HDC dc) {
    const bool enabled = owner_->getParamNormalized(kEnabled) >= 0.5;
    const auto status = sourceStatus(enabled);
    const bool ready = status.find(L"PRONTO - sorgente") == 0;
    RECT area{0, 0, 520, 360};
    auto bg = CreateSolidBrush(RGB(8, 15, 22));
    FillRect(dc, &area, bg); DeleteObject(bg);
    auto floor = CreateSolidBrush(RGB(56, 76, 91));
    RECT floor_line{55, 235, 465, 237};
    FillRect(dc, &floor_line, floor); DeleteObject(floor);
    auto door = CreateSolidBrush(enabled && pose_ >= 8
        ? (ready ? RGB(27, 67, 96) : RGB(65, 49, 31)) : RGB(13, 36, 51));
    RECT door_rect{290, 48, 405, 235};
    FillRect(dc, &door_rect, door); DeleteObject(door);
    auto pen = CreatePen(PS_SOLID, 3, !enabled ? RGB(139, 166, 186) :
        ready ? RGB(120, 191, 255) : RGB(232, 181, 101));
    const auto old_pen = SelectObject(dc, pen);
    const auto old_brush = SelectObject(dc, GetStockObject(NULL_BRUSH));
    Rectangle(dc, 287, 45, 408, 238);
    if (!enabled || pose_ < 8) {
      // Open leaf while the man waits/runs; the final enabled pose is closed.
      MoveToEx(dc, 290, 48, nullptr); LineTo(dc, 314, 65);
      LineTo(dc, 314, 233); LineTo(dc, 290, 235);
      const int x = enabled ? 120 + pose_ * 25 : 120;
      const int raised = enabled ? 15 : 0;
      const int left_foot = 235 - (pose_ % 2 ? raised : 0);
      const int right_foot = 235 - (pose_ % 2 ? 0 : raised);
      Ellipse(dc, x - 12, 132, x + 12, 156);
      MoveToEx(dc, x, 156, nullptr); LineTo(dc, x, 201);
      MoveToEx(dc, x, 168, nullptr); LineTo(dc, x - 13, 185);
      LineTo(dc, x + 6, 181);
      MoveToEx(dc, x, 168, nullptr); LineTo(dc, x + 22, 180);
      MoveToEx(dc, x, 201, nullptr); LineTo(dc, x - 15, left_foot);
      LineTo(dc, x - 7, left_foot);
      MoveToEx(dc, x, 201, nullptr); LineTo(dc, x + 15, right_foot);
      LineTo(dc, x + 23, right_foot);
      auto paper = CreateSolidBrush(RGB(185, 199, 205));
      auto ink = CreatePen(PS_SOLID, 1, RGB(52, 71, 83));
      SelectObject(dc, paper); SelectObject(dc, ink);
      const POINT newspaper[] = {{x+4,175}, {x+19,179}, {x+34,175},
          {x+30,195}, {x+18,200}, {x+7,195}};
      Polygon(dc, newspaper, 6);
      MoveToEx(dc, x+19, 179, nullptr); LineTo(dc, x+18, 199);
      for (int y = 184; y <= 192; y += 4) {
        MoveToEx(dc, x+9, y, nullptr); LineTo(dc, x+15, y+2);
        MoveToEx(dc, x+22, y+2, nullptr); LineTo(dc, x+29, y);
      }
      SelectObject(dc, pen); SelectObject(dc, GetStockObject(NULL_BRUSH));
      DeleteObject(ink); DeleteObject(paper);
    } else {
      MoveToEx(dc, 384, 144, nullptr); LineTo(dc, 397, 144);
      // Static wisps escape the closed door's jamb, without another timer.
      auto smoke = CreatePen(PS_SOLID, 2, RGB(121, 148, 163));
      SelectObject(dc, smoke);
      const POINT lower[] = {{408,209}, {438,212}, {445,199}, {425,193},
          {402,186}, {451,185}, {449,164}};
      const POINT upper[] = {{408,173}, {427,172}, {434,163}, {420,156},
          {409,149}, {440,146}, {434,132}};
      PolyBezier(dc, lower, 7);
      PolyBezier(dc, upper, 7);
      SelectObject(dc, pen); DeleteObject(smoke);
    }
    SelectObject(dc, old_brush); SelectObject(dc, old_pen); DeleteObject(pen);
    SetBkMode(dc, TRANSPARENT); SetTextColor(dc, RGB(190, 211, 230));
    RECT title{20, 12, 500, 36};
    DrawTextW(dc, L"TUNNEL AUDIO - prototipo 0.4.8", -1, &title, DT_LEFT | DT_SINGLELINE);
    RECT button{20, 245, 500, 268};
    DrawTextW(dc, enabled ? L"ABILITAZIONE ON - clic sulla porta per spegnere"
                         : L"OFF - omino fermo: clic sulla porta per abilitare",
        -1, &button, DT_CENTER | DT_SINGLELINE);
    RECT state{12, 273, 508, 307};
    SetTextColor(dc, ready ? RGB(120, 191, 255) : RGB(232, 181, 101));
    DrawTextW(dc, status.c_str(), -1, &state, DT_CENTER | DT_WORDBREAK);
    RECT details{12, 311, 508, 332};
    const auto info = std::to_wstring(owner_->rate.load()) +
        L" Hz | omino fuori = OFF, blu = pronto, ambra = non pronto";
    SetTextColor(dc, RGB(139, 166, 186));
    DrawTextW(dc, info.c_str(), -1, &details, DT_CENTER | DT_SINGLELINE);
    RECT footer{20, 337, 500, 357};
    SetTextColor(dc, RGB(139, 166, 186));
    DrawTextW(dc, L"RS ecosystem", -1, &footer, DT_CENTER | DT_SINGLELINE);
  }
  Controller* owner_;
  HWND window_ = nullptr;
  HMODULE instance_ = nullptr;
  int pose_ = 8;
  int64 seen_frames_ = 0;
  ULONGLONG reply_tick_ = 0, progress_tick_ = 0;
};

IPlugView* PLUGIN_API Controller::createView(FIDString name) {
  return name && std::strcmp(name, ViewType::kEditor) == 0 ? new View(this) : nullptr;
}
}  // namespace tunnel_plugin

using namespace Steinberg;
using namespace Steinberg::Vst;
BEGIN_FACTORY_DEF("RS ecosystem", "", "")
DEF_CLASS2(INLINE_UID_FROM_FUID(tunnel_plugin::kProcessorId), PClassInfo::kManyInstances,
    kVstAudioEffectClass, "Tunnel Audio", 0, "Fx|Tools", "0.4.8", kVstVersionString,
    tunnel_plugin::Processor::create)
DEF_CLASS2(INLINE_UID_FROM_FUID(tunnel_plugin::kControllerId), PClassInfo::kManyInstances,
    kVstComponentControllerClass, "Tunnel Audio Controller", 0, "", "0.4.8",
    kVstVersionString, tunnel_plugin::Controller::create)
END_FACTORY
