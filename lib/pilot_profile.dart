import 'app_language.dart';

const pilotNoticeVersion = 'pilot-synthetic-v1';

enum PilotAvatar { wave, leaf, train }

class PilotProfile {
  const PilotProfile({
    required this.displayName,
    required this.avatar,
    required this.language,
    required this.noticeVersion,
    required this.acknowledgedAt,
  });

  factory PilotProfile.fromRow(Map<String, dynamic> row) => PilotProfile(
    displayName: row['display_name'] as String,
    avatar: PilotAvatar.values.byName(row['avatar'] as String),
    language: AppLanguage.values.firstWhere(
      (language) => language.code == row['language'],
    ),
    noticeVersion: row['notice_version'] as String,
    acknowledgedAt: DateTime.parse(row['acknowledged_at'] as String),
  );

  final String displayName;
  final PilotAvatar avatar;
  final AppLanguage language;
  final String noticeVersion;
  final DateTime acknowledgedAt;

  bool get needsAcknowledgement => noticeVersion != pilotNoticeVersion;
}

final _aliasPattern = RegExp(
  r"^[\p{L}\p{N}][\p{L}\p{N} '-]*[\p{L}\p{N}]$",
  unicode: true,
);
final _containsLetter = RegExp(r'\p{L}', unicode: true);

bool isPilotDisplayName(String name) =>
    name.runes.length >= 2 &&
    name.runes.length <= 32 &&
    _aliasPattern.hasMatch(name) &&
    _containsLetter.hasMatch(name);
