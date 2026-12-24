import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_colour_icon.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';

/// Finds the app's line icon drawn from [icon]'s file.
Finder findAppIcon(AppIconAsset icon) => find.byWidgetPredicate(
  (widget) => widget is AppIcon && widget.icon == icon,
  description: 'AppIcon(${icon.fileName})',
);

/// Finds an icon drawn in its own colours.
Finder findColourIcon(AppColourIconAsset icon) => find.byWidgetPredicate(
  (widget) => widget is AppColourIcon && widget.icon == icon,
  description: 'AppColourIcon(${icon.name})',
);

/// Finds the bookmark of what is saved, or of what is not.
Finder findSaveMark({required bool saved}) => find.byWidgetPredicate(
  (widget) => widget is SaveMark && widget.saved == saved,
  description: 'SaveMark(saved: $saved)',
);
