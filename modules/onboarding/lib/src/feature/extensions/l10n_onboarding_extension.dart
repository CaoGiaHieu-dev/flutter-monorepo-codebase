import 'package:flutter/widgets.dart';

import '../gen/language/app_localizations.dart';

export 'package:onboarding/src/feature/gen/language/app_localizations.dart';

extension ContextOnboardingExtension on BuildContext {
  FeatureOnboardingLocalizations get l10nOnboarding =>
      FeatureOnboardingLocalizations.of(this)!;
}
