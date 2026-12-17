import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/generated/app_localizations_zh.dart';

export '../../l10n/generated/app_localizations.dart';

extension L10nBuildContextX on BuildContext {
  /// Safe localization accessor that falls back to Chinese if a test widget
  /// renders a subtree without MaterialApp localization delegates.
  AppLocalizations get l10n => AppLocalizations.of(this) ?? AppLocalizationsZh();
}
