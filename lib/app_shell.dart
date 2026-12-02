import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_language.dart';

import 'playtest_theme.dart';

enum PlayMode {
  offline('Offline playtest', Icons.offline_bolt_outlined),
  sandbox('Shared sandbox', Icons.science_outlined),
  pilot('Invite-only pilot', Icons.lock_outline);

  const PlayMode(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum HomeDestination { discover, profile }

enum RoomDestination { talk, map, details }

class NgobrolMaterialApp extends StatelessWidget {
  const NgobrolMaterialApp({
    super.key,
    required this.home,
    this.language = AppLanguage.english,
  });

  final Widget home;
  final AppLanguage language;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ngobrol.',
    theme: playtestTheme(),
    locale: Locale(language.code),
    supportedLocales: const [Locale('en'), Locale('id')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

AppBar ngobrolAppBar({
  required PlayMode mode,
  AppLanguage language = AppLanguage.english,
  String? title,
  Widget? leading,
  List<Widget> actions = const [],
}) => AppBar(
  toolbarHeight: 64,
  leading: leading,
  title: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (title == null)
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_rounded, color: teal, size: 23),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'ngobrol.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 24, letterSpacing: -0.8),
              ),
            ),
          ],
        )
      else
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(mode.icon, color: textMuted, size: 14),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              mode == PlayMode.pilot
                  ? language.text(mode.label, 'Pilot khusus undangan')
                  : mode.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ],
  ),
  actions: actions,
);

class NgobrolHome extends StatelessWidget {
  const NgobrolHome({
    super.key,
    required this.mode,
    required this.destination,
    required this.onDestinationChanged,
    required this.child,
    this.actions = const [],
  });

  final PlayMode mode;
  final HomeDestination destination;
  final ValueChanged<HomeDestination> onDestinationChanged;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ngobrolAppBar(
      mode: mode,
      language: AppLanguage.of(context),
      actions: actions,
    ),
    body: SafeArea(bottom: false, child: PlaytestFrame(child: child)),
    bottomNavigationBar: PlaytestFrame(
      heightFactor: 1,
      child: NavigationBar(
        selectedIndex: destination.index,
        onDestinationSelected: (index) {
          FocusManager.instance.primaryFocus?.unfocus();
          onDestinationChanged(HomeDestination.values[index]);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.explore_outlined),
            selectedIcon: const Icon(Icons.explore, color: teal),
            label: AppLanguage.of(context).text('Discover', 'Jelajahi'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person, color: teal),
            label: AppLanguage.of(context).text('Profile', 'Profil'),
          ),
        ],
      ),
    ),
  );
}

class TopicNavigation extends StatelessWidget {
  const TopicNavigation({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.detailsLabel,
  });

  final RoomDestination selected;
  final ValueChanged<RoomDestination> onChanged;
  final String detailsLabel;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<RoomDestination>(
      segments: [
        ButtonSegment(
          value: RoomDestination.talk,
          label: Text(AppLanguage.of(context).text('Talk', 'Diskusi')),
        ),
        ButtonSegment(
          value: RoomDestination.map,
          label: Text(AppLanguage.of(context).text('Living Map', 'Peta Hidup')),
        ),
        ButtonSegment(
          value: RoomDestination.details,
          label: Text(detailsLabel),
        ),
      ],
      selected: {selected},
      showSelectedIcon: false,
      onSelectionChanged: (value) {
        FocusManager.instance.primaryFocus?.unfocus();
        onChanged(value.single);
      },
    ),
  );
}
