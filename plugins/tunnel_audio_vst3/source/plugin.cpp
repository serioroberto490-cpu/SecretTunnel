#include <windows.h>
#include <algorithm>
#include <cmath>
#include <cstring>

#include "public.sdk/source/vst/vstaudioeffect.h"
#include "public.sdk/source/vst/vsteditcontroller.h"
#include "public.sdk/source/main/pluginfactory.h"
#include "pluginterfaces/base/ibstream.h"
#include "pluginterfaces/vst/ivstparameterchanges.h"
#include "base/source/fstreamer.h"
#include "tunnel_audio/windows_bridge.h"

namespace tunnel_plugin {
using namespace Steinberg;
using namespace Steinberg::Vst;
const FUID kProcessorId(0x8B7277A0, 0xE3E948E0, 0x99180C58, 0xE1070172);
const FUID kControllerId(0xFBD552A1, 0x2C1D4AF0, 0x8E0B1BB2, 0x1230F8C4);
constexpr ParamID kEnabled = 100;
constexpr UINT kChanged = WM_APP + 73;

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
    if (active) bridge_.openPublisher();
    else bridge_.close();
    return AudioEffect::setActive(active);
  }
  tresult PLUGIN_API setProcessing(TBool processing) override {
    if (!processing && bridge_.get()) {
      bridge_.get()->realtime.store(0, std::memory_order_relaxed);
      bridge_.get()->listener_attached.store(0, std::memory_order_release);
    }
    return kResultOk;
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
    if (data.numInputs < 1 || data.numOutputs < 1 || data.numSamples <= 0) {
      return kResultOk;
    }
    auto& input = data.inputs[0];
    auto& output = data.outputs[0];
    if (input.numChannels != 2 || output.numChannels != 2) return kResultFalse;
    // kPrefetch is deliberately NOT treated as wall-clock realtime.
    // Disable anticipative FX on the chosen track in this first prototype.
    const bool live = data.processMode == kRealtime;
    // Do not truncate 48000.5 Hz into a supported 48000-Hz stream.
    const auto sample_rate = processSetup.sampleRate;
    const auto rate = std::isfinite(sample_rate) && sample_rate >= 1 &&
        sample_rate <= 4000000 && sample_rate == std::floor(sample_rate)
        ? static_cast<std::uint32_t>(sample_rate) : 0U;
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
  tunnel_audio::WindowsBridge bridge_;
};

class Controller final : public EditController {
 public:
  HWND editor = nullptr;  // UI thread only; no audio frames cross this view.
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
    rect = ViewRect(0, 0, 420, 280);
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
        WS_CHILD | WS_VISIBLE, 0, 0, 420, 280, static_cast<HWND>(parent),
        nullptr, wc.hInstance, this);
    if (!window_) return kResultFalse;
    owner_->editor = window_;
    return CPluginView::attached(parent, type);
  }
  tresult PLUGIN_API removed() override {
    if (window_) {
      if (owner_->editor == window_) owner_->editor = nullptr;
      KillTimer(window_, 1);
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
    if (!self) return DefWindowProc(window, message, w, l);
    if (message == WM_ERASEBKGND) return 1;
    if (message == kChanged) {
      self->pose_ = w ? 0 : 3;
      KillTimer(window, 1);
      if (w) SetTimer(window, 1, 75, nullptr);
      InvalidateRect(window, nullptr, FALSE);
      return 0;
    }
    if (message == WM_TIMER) {
      if (++self->pose_ >= 3) KillTimer(window, 1);
      InvalidateRect(window, nullptr, FALSE);
      return 0;
    }
    if (message == WM_LBUTTONUP) {
      const bool enabled = self->owner_->getParamNormalized(kEnabled) < 0.5;
      self->owner_->beginEdit(kEnabled);
      self->owner_->setParamNormalized(kEnabled, enabled ? 1 : 0);
      self->owner_->performEdit(kEnabled, enabled ? 1 : 0);
      self->owner_->endEdit(kEnabled);
      return 0;
    }
    if (message == WM_PAINT) {
      PAINTSTRUCT ps{};
      const auto dc = BeginPaint(window, &ps);
      self->paint(dc);
      EndPaint(window, &ps);
      return 0;
    }
    return DefWindowProc(window, message, w, l);
  }
  void paint(HDC dc) {
    const bool enabled = owner_->getParamNormalized(kEnabled) >= 0.5;
    RECT area{0, 0, 420, 280};
    auto bg = CreateSolidBrush(RGB(8, 15, 22));
    FillRect(dc, &area, bg); DeleteObject(bg);
    auto door = CreateSolidBrush(RGB(27, 46, 62));
    RECT door_rect{250, 44, 350, 218};
    FillRect(dc, &door_rect, door); DeleteObject(door);
    auto pen = CreatePen(PS_SOLID, 3, RGB(120, 191, 255));
    const auto old_pen = SelectObject(dc, pen);
    const auto old_brush = SelectObject(dc, GetStockObject(NULL_BRUSH));
    Rectangle(dc, 247, 41, 353, 221);
    MoveToEx(dc, 333, 135, nullptr); LineTo(dc, 341, 135);
    if (!enabled || pose_ < 3) {
      const int x = enabled ? 140 + pose_ * 45 : 120;
      Ellipse(dc, x - 12, 81, x + 12, 105);
      MoveToEx(dc, x, 105, nullptr); LineTo(dc, x, 150);
      MoveToEx(dc, x, 118, nullptr); LineTo(dc, x - 18, enabled ? 107 : 140);
      MoveToEx(dc, x, 118, nullptr); LineTo(dc, x + 18, enabled ? 137 : 140);
      MoveToEx(dc, x, 150, nullptr); LineTo(dc, x - 18, 181);
      MoveToEx(dc, x, 150, nullptr); LineTo(dc, x + 18, enabled ? 166 : 181);
    }
    SelectObject(dc, old_brush); SelectObject(dc, old_pen); DeleteObject(pen);
    SetBkMode(dc, TRANSPARENT); SetTextColor(dc, RGB(190, 211, 230));
    RECT title{20, 12, 400, 36};
    DrawTextW(dc, L"TUNNEL AUDIO - prototipo 0.4.1", -1, &title, DT_LEFT | DT_SINGLELINE);
    RECT button{20, 232, 400, 252};
    DrawTextW(dc, enabled ? L"Sorgente abilitata - clic per disattivare"
                         : L"Clic per abilitare la sorgente REAPER",
        -1, &button, DT_CENTER | DT_SINGLELINE);
    RECT footer{20, 257, 400, 277};
    SetTextColor(dc, RGB(139, 166, 186));
    DrawTextW(dc, L"RS ecosystem", -1, &footer, DT_CENTER | DT_SINGLELINE);
  }
  Controller* owner_;
  HWND window_ = nullptr;
  HMODULE instance_ = nullptr;
  int pose_ = 3;
};

IPlugView* PLUGIN_API Controller::createView(FIDString name) {
  return name && std::strcmp(name, ViewType::kEditor) == 0 ? new View(this) : nullptr;
}
}  // namespace tunnel_plugin

using namespace Steinberg;
using namespace Steinberg::Vst;
BEGIN_FACTORY_DEF("RS ecosystem", "", "")
DEF_CLASS2(INLINE_UID_FROM_FUID(tunnel_plugin::kProcessorId), PClassInfo::kManyInstances,
    kVstAudioEffectClass, "Tunnel Audio", 0, "Fx|Tools", "0.4.1", kVstVersionString,
    tunnel_plugin::Processor::create)
DEF_CLASS2(INLINE_UID_FROM_FUID(tunnel_plugin::kControllerId), PClassInfo::kManyInstances,
    kVstComponentControllerClass, "Tunnel Audio Controller", 0, "", "0.4.1",
    kVstVersionString, tunnel_plugin::Controller::create)
END_FACTORY
