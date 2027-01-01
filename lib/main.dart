import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'net/controller.dart';
import 'state/settings.dart';
import 'state/storage.dart';
import 'ui/game_screen.dart';
import 'logic/home_layout.dart';
import 'ui/home_customize_screen.dart';
import 'ui/rules_menu_screen.dart';
import 'ui/stats_screen.dart';
import 'ui/online_screens.dart';
import 'ui/rules_screen.dart';
import 'ui/scorer_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/setup_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const SkatApp());
}

class SkatApp extends StatefulWidget {
  const SkatApp({super.key});
  @override
  State<SkatApp> createState() => _SkatAppState();
}

class _SkatAppState extends State<SkatApp> {
  final settings = Settings();

  @override
  void initState() {
    super.initState();
    settings.load();
  }

  ThemeData _theme(Brightness b) {
    final base = ColorScheme.fromSeed(seedColor: const Color(0xFF1B6B3A), brightness: b);
    return ThemeData(
      colorScheme: base,
      useMaterial3: true,
      appBarTheme: const AppBarTheme(centerTitle: true),
      cardTheme: CardThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SettingsScope(
        settings: settings,
        child: MaterialApp(
          title: 'Skat',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          home: const HomeScreen(),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SavedGame? saved;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final g = await SavedGame.load();
    if (mounted) setState(() => saved = g);
  }

  void _resume(SavedGame g) {
    final s = SettingsScope.of(context);
    final game = g.restore(botDelay: s.botDelay, trickDelay: s.trickDelay)..bots = s.bots;
    Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(controller: LocalController(game, persist: true)))).then((_) => _reload());
  }

  Widget _page(String id) => switch (id) {
        'play' => const SetupScreen(),
        'online' => const OnlineMenuScreen(),
        'scorer' => const ScorerScreen(),
        'stats' => const StatsScreen(),
        'rules' => const RulesMenuScreen(),
        'rulesRead' => const RulesScreen(),
        _ => const SettingsScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String title, String sub, Widget page, {bool primary = false}) => Card(
          clipBehavior: Clip.antiAlias,
          color: primary ? cs.primaryContainer : null,
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) => _reload()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(children: [
                Icon(icon, size: 36),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(sub, style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
          ),
        );
    final g = saved;
    final settings = SettingsScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          children: [
            Center(child: Text('SKAT', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 6))),
            const SizedBox(height: 4),
            Center(child: Text('Spielen · Notieren · Mitspielen', style: Theme.of(context).textTheme.bodyMedium)),
            const SizedBox(height: 28),
            if (g != null) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                color: cs.tertiaryContainer,
                child: InkWell(
                  onTap: () => _resume(g),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    child: Row(children: [
                      const Icon(Icons.play_circle_fill, size: 36),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Spiel fortsetzen', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(g.description, style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'Gespeichertes Spiel löschen',
                        icon: const Icon(Icons.close),
                        onPressed: () async {
                          await SavedGame.clear();
                          _reload();
                        },
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            for (final id in visibleHomeTiles(settings.homeOrder, settings.homeHidden)) ...[
              tile(homeTileInfo[id]!.$1, homeTileInfo[id]!.$2, homeTileInfo[id]!.$3, _page(id), primary: id == 'play'),
              const SizedBox(height: 10),
            ],
            if (settings.homeHidden.contains('settings'))
              TextButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())).then((_) => _reload()),
                icon: const Icon(Icons.settings),
                label: const Text('Einstellungen'),
              ),
          ],
        ),
      ),
    );
  }
}
