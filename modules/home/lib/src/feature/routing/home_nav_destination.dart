import 'package:go_router/go_router.dart';
import 'package:injectable/injectable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:platform_core/platform_core.dart';

import '../extensions/l10n_home_extension.dart';
import '../utils/home_path.dart';
import 'home_route_module.dart';

/// SAMPLE: a module contributing one primary navigation destination. It
/// describes the destination ([NavDestination]) instead of building a widget,
/// so the dashboard can render it as a bottom bar or a rail.
@LazySingleton(as: INavDestinationModule)
class HomeNavDestination extends INavDestinationModule {
  @override
  int get order => 0;

  @override
  String get path => HomePath.HOME;

  @override
  List<RouteBase> get routes => [$homeRoute];

  @override
  NavDestination destination(BuildContext context) => NavDestination(
    label: context.l10nHome.tabLabel,
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  );
}
