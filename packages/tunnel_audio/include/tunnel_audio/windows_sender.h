#pragma once
#include <memory>
#include <string>
#include "wire.h"
#include "source_issue.h"

namespace tunnel_audio {
struct SenderStatus {
  bool active = false;
  bool playing = false;
  std::uint64_t packets = 0;
  SourceIssue issue = SourceIssue::none;
  bool endpoint_confirmed = false;
};
class WindowsSender {
 public:
  WindowsSender();
  ~WindowsSender();
  WindowsSender(const WindowsSender&) = delete;
  WindowsSender& operator=(const WindowsSender&) = delete;
  int start(const std::string& ipv4, int port,
            const SessionId& session, const SessionKey& key);
  void stop();
  SenderStatus status() const;
 private:
  struct State;
  std::unique_ptr<State> state_;
};
}  // namespace tunnel_audio
