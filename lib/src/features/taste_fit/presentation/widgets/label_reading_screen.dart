import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_paper.dart';
import '../../../../widgets/app_top_bar.dart';
import '../../../../widgets/failure_words.dart';
import '../../../../widgets/gyeol_looking.dart';

String labelReadingTitle(int photos) => '사진 $photos장을 읽고 있어요';
const String labelReadingNote = '완료되면 잘 맞는 술부터\n순서대로 보여 드릴게요';
const String labelReadingFailedTitle = '사진을 읽지 못했어요';
const String labelReadingFailedNote = '잠시 후 다시 시도해 주세요.';
const String labelReadingRetryLabel = '다시 시도';

/// Between the camera and the finds, while the photos taken are read
/// together: 결이 looks them over.
class LabelReadingScreen extends StatelessWidget {
  const LabelReadingScreen({
    required this.shots,
    required this.onBack,
    this.failed = false,
    this.failure,
    this.onRetry,
    super.key,
  });

  /// The photos being read, oldest first.
  final List<XFile> shots;

  /// Back to the camera, the photos kept.
  final VoidCallback onBack;

  /// The reading stopped on an error: 결이 gives way to 다시 시도.
  final bool failed;

  /// What the reading failed with: a connection that failed is told as
  /// one, anything else as a photo not read.
  final Object? failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final failedWords = failureWords(
      failure,
      title: labelReadingFailedTitle,
      description: labelReadingFailedNote,
    );
    return AppPaperScaffold(
      appBar: AppTopBar.back(onPressed: onBack),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sheetX,
            0,
            AppSpacing.sheetX,
            AppSpacing.massive,
          ),
          child: failed
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      failedWords.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sheetTitle,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      failedWords.description ?? labelReadingFailedNote,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.sheetBody,
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    Center(
                      child: AppButton(
                        key: const ValueKey<String>('label-reading-retry'),
                        label: labelReadingRetryLabel,
                        widthMode: AppButtonWidthMode.intrinsic,
                        onPressed: onRetry,
                      ),
                    ),
                  ],
                )
              : GyeolLooking(
                  message: labelReadingTitle(shots.length),
                  note: labelReadingNote,
                ),
        ),
      ),
    );
  }
}
