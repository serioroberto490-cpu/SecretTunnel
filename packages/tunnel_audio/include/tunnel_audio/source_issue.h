#pragma once
#include "capture.h"

namespace tunnel_audio {
// Stable codes, not raw platform exception strings or session credentials.
enum class SourceIssue {
  none, unavailable, disabled, rate, realtime, occupied, stalled, network, overflow
};
inline SourceIssue sourceIssue(const SharedCapture* capture) {
  if (!capture || !capture->source_alive.load()) return SourceIssue::unavailable;
  if (!capture->source_enabled.load()) return SourceIssue::disabled;
  if (capture->sample_rate.load() != 48000) return SourceIssue::rate;
  if (!capture->realtime.load()) return SourceIssue::realtime;
  return SourceIssue::none;
}
inline const char* issueCode(SourceIssue issue) {
  switch (issue) {
    case SourceIssue::none: return "";
    case SourceIssue::unavailable: return "mix_source_missing";
    case SourceIssue::disabled: return "mix_source_disabled";
    case SourceIssue::rate: return "mix_source_rate";
    case SourceIssue::realtime: return "mix_source_realtime";
    case SourceIssue::occupied: return "mix_source_occupied";
    case SourceIssue::stalled: return "mix_source_stalled";
    case SourceIssue::network: return "mix_network";
    case SourceIssue::overflow: return "mix_overflow";
  }
  return "mix_unavailable";
}
}  // namespace tunnel_audio
