import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../label_camera_screen.dart';

const String tasteFitLabelButtonLabel = '라벨 사진으로 찾기';

/// The label button again, after a label photo found nothing.
const String labelRetakeLabel = '라벨 다시 찍기';
const String tasteFitLabelReadingHint = '라벨을 분석하고 있어요. 잠시만 기다려 주세요.';
const String tasteFitLabelUnreadableHint =
    '라벨을 인식하지 못했어요. 술 이름이 있는 앞면 라벨이 보이게 다시 찍어 주세요.';

/// A label was read and the catalog does not carry its drink yet.
const String tasteFitLabelNoMatchHint = '아직 준비 중인 제품이에요. 금방 채워 넣을게요.';

/// What an empty name search says where a label photo can be taken from
/// the same screen.
const String searchEmptyPhotoHint = '검색하신 술이 없나요? 라벨 사진을 찍어 보세요.';

const String tasteFitLabelTiedHint =
    '라벨에서 브랜드까지만 읽혔어요. 품종이나 종류가 적힌 곳이 가려지지 않게 다시 찍거나, 아래에서 골라 주세요.';

const String tasteFitLabelBackSideHint =
    '뒷면에서 술 이름을 찾지 못했어요. 이름이 크게 적힌 앞면도 찍어 보세요.';

/// Opens the label camera for one photo and hands it back: the camera
/// closes as soon as it is taken. `null` when it was closed without one.
Future<XFile?> takeLabelPhoto(BuildContext context) =>
    Navigator.of(context).push<XFile>(
      MaterialPageRoute<XFile>(
        fullscreenDialog: true,
        builder: (context) => LabelCameraScreen(
          onShot: (shot) => Navigator.of(context).pop(shot.file),
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
