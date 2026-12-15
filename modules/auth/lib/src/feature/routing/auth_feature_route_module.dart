import 'package:go_router/go_router.dart';
import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';

import 'auth_route_module.dart';

@LazySingleton(as: IFeatureRouteModule)
class AuthFeatureRouteModule implements IFeatureRouteModule {
  @override
  List<RouteBase> get routes => [$loginRoute];
}
