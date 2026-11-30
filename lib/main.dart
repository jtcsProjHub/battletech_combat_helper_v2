import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_routes.dart';
import 'app_theme.dart';
import 'screens/lance_builder_screen.dart';
import 'screens/load_skirmish_screen.dart';
import 'screens/main_menu_screen.dart';
import 'screens/map_builder_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/skirmish_setup_screen.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// The screen for each of the [AppRoutes] names.
  static final Map<String, WidgetBuilder> routes = {
    AppRoutes.mainMenu: (_) => const MainMenuScreen(),
    AppRoutes.lanceBuilder: (_) => const LanceBuilderScreen(),
    AppRoutes.mapBuilder: (_) => const MapBuilderScreen(),
    AppRoutes.newSkirmish: (_) => const SkirmishSetupScreen(),
    AppRoutes.loadSkirmish: (_) => const LoadSkirmishScreen(),
    AppRoutes.settings: (_) => const SettingsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Combat Helper',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      initialRoute: AppRoutes.mainMenu,
      routes: routes,
    );
  }
}
