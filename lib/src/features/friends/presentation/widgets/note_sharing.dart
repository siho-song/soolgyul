import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_switch.dart';
import 'social_ui.dart';
import '../../data/friends_gateway.dart';
import '../../data/friends_words.dart';

/// Asks whether a record just made is shown to friends, and whether the
/// ones to come are: one answer for both. A sheet that is closed without
/// an answer changes nothing.
Future<void> askNoteSharing(
  BuildContext context,
  FriendsGateway gateway, {
  required String recordId,
}) async {
  final show = await showSocialSheet<bool>(
    context: context,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SocialSheetHeading(
          title: FriendsWords.sharingTitle,
          body: FriendsWords.sharingBody,
        ),
        const SizedBox(height: AppSpacing.xxl),
        SocialButton(
          key: const ValueKey<String>('sharing-yes'),
          label: FriendsWords.sharingYes,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: AppSpacing.sm),
        SocialButton(
          key: const ValueKey<String>('sharing-no'),
          label: FriendsWords.sharingNo,
          tone: SocialTone.sand,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
  if (show == null) return;
  try {
    await gateway.setSharing(shareNew: show, recordId: recordId, public: show);
  } on FriendsGatewayException catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    }
  }
}

/// Whether one record is shown to friends, from its card: what friends see
/// of it, and the switch.
Future<void> showNoteSharingSheet(
  BuildContext context,
  FriendsGateway gateway, {
  required String recordId,
}) => showSocialSheet<void>(
  context: context,
  builder: (_) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const SocialSheetHeading(
        title: FriendsWords.sharingSheetTitle,
        body: FriendsWords.sharingBody,
      ),
      const SizedBox(height: AppSpacing.lg),
      NoteSharingRow(gateway: gateway, recordId: recordId),
    ],
  ),
);

/// A small row with a switch: whether one record is shown to friends.
class NoteSharingRow extends StatefulWidget {
  const NoteSharingRow({
    required this.gateway,
    required this.recordId,
    super.key,
  });

  final FriendsGateway gateway;
  final String recordId;

  @override
  State<NoteSharingRow> createState() => _NoteSharingRowState();
}

class _NoteSharingRowState extends State<NoteSharingRow> {
  /// Null while it is being read.
  bool? _public;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(NoteSharingRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recordId != widget.recordId) {
      setState(() => _public = null);
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final recordId = widget.recordId;
    try {
      final sharing = await widget.gateway.sharing(recordId: recordId);
      if (mounted && recordId == widget.recordId) {
        setState(() => _public = sharing.record?.public ?? false);
      }
    } on FriendsGatewayException {
      // Without an answer the switch stays out of reach.
    }
  }

  Future<void> _set(bool value) async {
    final before = _public;
    setState(() => _public = value);
    try {
      await widget.gateway.setSharing(recordId: widget.recordId, public: value);
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      setState(() => _public = before);
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const Expanded(
        child: Text(FriendsWords.sharingRow, style: AppTextStyles.body),
      ),
      AppSwitch(
        key: const ValueKey<String>('note-sharing-switch'),
        value: _public ?? false,
        semanticLabel: FriendsWords.sharingRow,
        onChanged: _public == null ? null : (value) => unawaited(_set(value)),
      ),
    ],
  );
}
