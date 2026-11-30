/// Named routes for the app. Use these constants with Navigator.pushNamed.
///
/// Names only, so any screen can import this. The table that maps each name
/// to its screen lives in main.dart.
abstract final class AppRoutes {
  static const mainMenu = '/';
  static const lanceBuilder = '/lance-builder';
  static const mapBuilder = '/map-builder';
  static const newSkirmish = '/skirmish/new';
  static const loadSkirmish = '/skirmish/load';
  static const settings = '/settings';
}
