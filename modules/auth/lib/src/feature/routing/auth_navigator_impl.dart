import 'package:injectable/injectable.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/navigators/auth_navigator.dart';
import 'auth_route_module.dart';

@LazySingleton(as: AuthNavigator)
class AuthNavigatorImpl implements AuthNavigator {
  @override
  void toLogin(BuildContext context) => const LoginRoute().go(context);
}
