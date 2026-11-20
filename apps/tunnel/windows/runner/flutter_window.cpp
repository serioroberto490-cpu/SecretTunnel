#include "flutter_window.h"

#include <optional>
#include <algorithm>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <string>
#include "resource.h"
#include "tunnel_audio/windows_bridge.h"

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 41;
constexpr UINT kShow = 41001;
constexpr UINT kQuit = 41002;
constexpr UINT kExitNow = WM_APP + 42;

std::wstring Wide(const std::string& value) {
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
      value.data(), static_cast<int>(value.size()), nullptr, 0);
  if (size <= 0) return L"";
  std::wstring result(size, L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
      static_cast<int>(value.size()), result.data(), size);
  return result;
}

class CopyDropSource final : public IDropSource {
 public:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
    if (!object) return E_POINTER;
    *object = nullptr;
    if (iid == IID_IUnknown || iid == IID_IDropSource) {
      *object = static_cast<IDropSource*>(this);
      AddRef();
      return S_OK;
    }
    return E_NOINTERFACE;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++references_; }
  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG remaining = --references_;
    if (!remaining) delete this;
    return remaining;
  }
  HRESULT STDMETHODCALLTYPE QueryContinueDrag(BOOL escape, DWORD keys) override {
    if (escape) return DRAGDROP_S_CANCEL;
    return (keys & MK_LBUTTON) ? S_OK : DRAGDROP_S_DROP;
  }
  HRESULT STDMETHODCALLTYPE GiveFeedback(DWORD) override {
    return DRAGDROP_S_USEDEFAULTCURSORS;
  }
 private:
  ULONG references_ = 1;
};

bool DragFile(HWND window, const std::wstring& path) {
  if (!(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return false;
  PIDLIST_ABSOLUTE pidl = nullptr;
  if (FAILED(SHParseDisplayName(path.c_str(), nullptr, &pidl, 0, nullptr))) return false;
  IShellFolder* parent = nullptr;
  PCUITEMID_CHILD child = nullptr;
  IDataObject* data = nullptr;
  HRESULT hr = SHBindToParent(pidl, IID_PPV_ARGS(&parent), &child);
  if (SUCCEEDED(hr)) {
    hr = parent->GetUIObjectOf(window, 1, &child, IID_IDataObject,
        nullptr, reinterpret_cast<void**>(&data));
  }
  bool copied = false;
  if (SUCCEEDED(hr)) {
    auto* source = new CopyDropSource();
    DWORD effect = DROPEFFECT_NONE;
    ReleaseCapture();
    hr = DoDragDrop(data, source, DROPEFFECT_COPY, &effect);
    copied = hr == DRAGDROP_S_DROP && (effect & DROPEFFECT_COPY);
    source->Release();
    data->Release();
  }
  if (parent) parent->Release();
  CoTaskMemFree(pidl);
  return copied;
}

std::string StringArgument(const flutter::MethodCall<>& call, const char* name) {
  if (!call.arguments()) return {};
  const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
  if (!map) return {};
  const auto found = map->find(flutter::EncodableValue(name));
  if (found == map->end()) return {};
  const auto* value = std::get_if<std::string>(&found->second);
  return value ? *value : "";
}

const flutter::EncodableValue* Argument(const flutter::MethodCall<>& call, const char* name) {
  if (!call.arguments()) return nullptr;
  const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
  if (!map) return nullptr;
  const auto found = map->find(flutter::EncodableValue(name));
  return found == map->end() ? nullptr : &found->second;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  channel_ = std::make_unique<flutter::MethodChannel<>>(
      flutter_controller_->engine()->messenger(), "tunnel/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const flutter::MethodCall<>& call,
      std::unique_ptr<flutter::MethodResult<>> result) {
    if (call.method_name() == "initialize") {
      dart_ready_ = true;
      if (!tray_ready_) tray_ready_ = AddTrayIcon();
      result->Success(flutter::EncodableValue(tray_ready_));
    } else if (call.method_name() == "show") {
      ShowFromTray();
      result->Success();
    } else if (call.method_name() == "hide") {
      SendMessage(GetHandle(), WM_CLOSE, 0, 0);
      result->Success();
    } else if (call.method_name() == "windowState") {
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("visible"),
          flutter::EncodableValue(IsWindowVisible(GetHandle()) != FALSE)},
        {flutter::EncodableValue("tray"), flutter::EncodableValue(tray_ready_)}
      }));
    } else if (call.method_name() == "exit") {
      exit_requested_ = true;
      result->Success();
      PostMessage(GetHandle(), kExitNow, 0, 0);
    } else if (call.method_name() == "version") {
      result->Success(flutter::EncodableValue(
           std::string(FLUTTER_VERSION) + "+" + std::to_string(FLUTTER_VERSION_BUILD)));
    } else if (call.method_name() == "mixStartSender") {
      const auto* raw_port = Argument(call, "port");
      const auto* raw_key = Argument(call, "key");
      const auto* raw_session = Argument(call, "session");
      const auto* key = raw_key ? std::get_if<std::vector<uint8_t>>(raw_key) : nullptr;
      const auto* session = raw_session ? std::get_if<std::vector<uint8_t>>(raw_session) : nullptr;
      int64_t port = 0;
      if (raw_port && std::get_if<int32_t>(raw_port)) port = std::get<int32_t>(*raw_port);
      if (raw_port && std::get_if<int64_t>(raw_port)) port = std::get<int64_t>(*raw_port);
      if (!key || key->size() != 32 || !session || session->size() != 16 ||
          port < 1 || port > 65535) {
        result->Error("mix_config", "Configurazione audio non valida");
      } else {
        tunnel_audio::SessionKey secret{};
        tunnel_audio::SessionId identity{};
        std::copy(key->begin(), key->end(), secret.begin());
        std::copy(session->begin(), session->end(), identity.begin());
        const auto bound = mix_sender_.start(StringArgument(call, "host"),
            static_cast<int>(port), identity, secret);
        SecureZeroMemory(secret.data(), secret.size());
        if (!bound) result->Error(tunnel_audio::issueCode(mix_sender_.status().issue),
            "Avvio audio non disponibile");
        else result->Success(flutter::EncodableValue(bound));
      }
    } else if (call.method_name() == "mixStopSender") {
      mix_sender_.stop();
      result->Success();
    } else if (call.method_name() == "mixSenderStatus") {
      const auto status = mix_sender_.status();
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("active"), flutter::EncodableValue(status.active)},
        {flutter::EncodableValue("playing"), flutter::EncodableValue(status.playing)},
        {flutter::EncodableValue("udpConfirmed"), flutter::EncodableValue(status.endpoint_confirmed)},
        {flutter::EncodableValue("packets"), flutter::EncodableValue(static_cast<int64_t>(status.packets))},
        {flutter::EncodableValue("issue"), flutter::EncodableValue(
          std::string(tunnel_audio::issueCode(status.issue)))}
      }));
    } else if (call.method_name() == "mixSourceStatus") {
      // Metadata only. PCM is never marshalled over the Flutter UI channel.
      tunnel_audio::WindowsBridge source;
      const bool opened = source.openObserver();
      const auto* capture = source.get();
      const bool available = opened && capture->source_alive.load() != 0;
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("available"), flutter::EncodableValue(available)},
        {flutter::EncodableValue("enabled"), flutter::EncodableValue(
          available && capture->source_enabled.load() != 0)},
        {flutter::EncodableValue("sampleRate"), flutter::EncodableValue(
          static_cast<int32_t>(available ? capture->sample_rate.load() : 0))},
        {flutter::EncodableValue("realtime"), flutter::EncodableValue(
          available && capture->realtime.load() != 0)}
      }));
    } else if (call.method_name() == "prepareExport") {
      const auto source = Wide(StringArgument(call, "source"));
      const auto destination = Wide(StringArgument(call, "destination"));
      const bool linked = !source.empty() && !destination.empty() &&
          CreateHardLink(destination.c_str(), source.c_str(), nullptr);
      result->Success(flutter::EncodableValue(linked));
    } else if (call.method_name() == "dragFile") {
      const auto path = Wide(StringArgument(call, "path"));
      result->Success(flutter::EncodableValue(!path.empty() &&
          DragFile(GetHandle(), path)));
    } else {
      result->NotImplemented();
    }
  });
  taskbar_created_ = RegisterWindowMessage(L"TaskbarCreated");
  SetWindowText(GetHandle(), L"Tunnel - RS ecosystem");
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  mix_sender_.stop();
  if (tray_ready_) {
    NOTIFYICONDATA data{};
    data.cbSize = sizeof(data);
    data.hWnd = tray_window_;
    data.uID = 1;
    Shell_NotifyIcon(NIM_DELETE, &data);
    tray_ready_ = false;
  }
  channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Intercept before Flutter/default WM_CLOSE can destroy the engine.
  // Keeping this native guarantees the receiver survives the X button.
  if (message == WM_CLOSE && !exit_requested_) {
    if (!tray_ready_) tray_ready_ = AddTrayIcon();
    if (tray_ready_) {
      ShowWindow(hwnd, SW_HIDE);
      return 0;
    }
    // Never hide the app without a working way to bring it back.
    MessageBox(hwnd, L"Impossibile creare l'icona nell'area di notifica. "
        L"Riduci a icona Tunnel per continuare a ricevere.",
        L"Tunnel", MB_OK);
    ShowWindow(hwnd, SW_MINIMIZE);
    return 0;
  }
  if (message == kExitNow) {
    DestroyWindow(hwnd);
    return 0;
  }
  if (taskbar_created_ != 0 && message == taskbar_created_) {
    tray_ready_ = AddTrayIcon();
    if (!tray_ready_) ShowFromTray();
    return 0;
  }
  if (message == kTrayMessage) {
    const UINT event = LOWORD(lparam);
    if (event == WM_LBUTTONUP || event == NIN_SELECT || event == NIN_KEYSELECT) {
      ShowFromTray();
    } else if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
      ShowTrayMenu();
    }
    return 0;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

bool FlutterWindow::AddTrayIcon() {
  NOTIFYICONDATA data{};
  data.cbSize = sizeof(data);
  data.hWnd = GetHandle();
  data.uID = 1;
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(data.szTip, L"Tunnel - pronto a ricevere - RS ecosystem");
  if (!Shell_NotifyIcon(NIM_ADD, &data)) return false;
  tray_window_ = GetHandle();
  data.uVersion = NOTIFYICON_VERSION_4;
  Shell_NotifyIcon(NIM_SETVERSION, &data);
  return true;
}

void FlutterWindow::ShowFromTray() {
  ShowWindow(GetHandle(), IsIconic(GetHandle()) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(GetHandle());
}

void FlutterWindow::ShowTrayMenu() {
  const HMENU menu = CreatePopupMenu();
  AppendMenu(menu, MF_STRING, kShow, L"Apri Tunnel");
  AppendMenu(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenu(menu, MF_STRING, kQuit, L"Esci");
  POINT cursor;
  GetCursorPos(&cursor);
  SetForegroundWindow(GetHandle());
  const UINT selected = TrackPopupMenu(menu,
      TPM_RETURNCMD | TPM_RIGHTBUTTON, cursor.x, cursor.y, 0, GetHandle(), nullptr);
  DestroyMenu(menu);
  PostMessage(GetHandle(), WM_NULL, 0, 0);
  if (selected == kShow) ShowFromTray();
  if (selected == kQuit && channel_ && !exit_requested_) {
    if (dart_ready_) {
      channel_->InvokeMethod("quitRequested", nullptr);
    } else {
      PostMessage(GetHandle(), kExitNow, 0, 0);
    }
  }
}
