import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';

/// 술결을 운영하는 사업자의 정보: 상호, 대표자, 사업자등록번호와 공개
/// 이메일. 주소와 전화번호는 적지 않는다.
class BusinessInfoFooter extends StatelessWidget {
  const BusinessInfoFooter({super.key, this.textAlign = TextAlign.center});

  final TextAlign textAlign;

  static const businessName = '핏클';
  static const representative = '송시호';
  static const registrationNumber = '445-14-02979';
  static const email = 'fitkle.official@gmail.com';

  static const businessLine =
      '$businessName · 대표자 $representative · 사업자등록번호 $registrationNumber';
  static const emailLine = '이메일 $email';

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('business-info-footer'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(businessLine, textAlign: textAlign, style: AppTextStyles.caption),
      const SizedBox(height: AppSpacing.xxs),
      Text(emailLine, textAlign: textAlign, style: AppTextStyles.caption),
    ],
  );
}
