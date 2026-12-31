// Shared enums for the simulated live room and console settings.

enum BackgroundKind { defaultHint, image, video }

enum DanmakuMode { system, realtime }

/// Only one PK style can be active at a time.
enum PkMode { none, singleVote, teamDouble, liveDouble, liveQuad }

enum GroupMode { none, team, voiceHall }

enum AudiencePanelType { contribution, highLevel, thousandDiamond, starGuard }

enum GiftTrayStyle { apexKing, roseDuke, urbanRanger, off }

enum AiEntryMode { ai, smiley }

enum AppIconVariant { defaultIcon, dylogo }

T enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  if (name == null) return fallback;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}
