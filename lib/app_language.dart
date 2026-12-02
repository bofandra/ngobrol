import 'package:flutter/widgets.dart';

enum AppLanguage {
  english('en', 'English'),
  indonesian('id', 'Bahasa Indonesia');

  const AppLanguage(this.code, this.label);

  final String code;
  final String label;

  static AppLanguage of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == indonesian.code
      ? indonesian
      : english;

  String text(String english, String indonesian) =>
      this == AppLanguage.indonesian ? indonesian : english;
}
