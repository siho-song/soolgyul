import '../../../core/contract/api.g.dart';

/// Asks the server whether this app may go on: an app of [platform] at
/// [installedVersion] (null where no version can be too old, as on the web).
/// The server decides; the app only shows its answer.
Future<AppGate> Function() appGateFrom(
  SoolgyulApi api, {
  required AppPlatform platform,
  required String? installedVersion,
}) =>
    () =>
        api.getAppGate(platform: platform, installedVersion: installedVersion);
