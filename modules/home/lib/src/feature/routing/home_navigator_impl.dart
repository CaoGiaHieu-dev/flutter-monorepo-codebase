import 'package:injectable/injectable.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/navigators/home_navigator.dart';
import 'home_route_module.dart';

@LazySingleton(as: HomeNavigator)
class HomeNavigatorImpl implements HomeNavigator {
  @override
  void toHome(BuildContext context) => const HomeRoute().go(context);
}
