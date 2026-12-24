/// The words of the profile page and the profile row of 내 정보. Only the
/// ones the product fixed are final; the rest are placeholders.
abstract final class ProfileEditWords {
  static const tabTitle = '내 정보';
  static const savedDrinksRow = '내 술 저장고';
  static const editRow = '프로필 편집';
  static const pageTitle = '프로필';
  static const nicknameRow = '닉네임';
  static const nicknameCopy = '복사';
  static const nicknameChange = '변경';
  static const nicknameCopied = '닉네임을 복사했어요';
  static const nicknameLimit = '한 달에 한 번만 바꿀 수 있어요';
  static const nicknameOncePerMonth = '닉네임은 한 달에 한 번만 바꿀 수 있어요';

  /// Said when the nickname cannot be changed yet; without the day, the rule.
  static String nicknameBlocked(DateTime? at) => at == null
      ? nicknameOncePerMonth
      : '닉네임은 ${at.month}월 ${at.day}일부터 바꿀 수 있어요';

  static const photoNote = '사진은 친구에게만 보여요.';
  static const photoTitle = '프로필 사진 설정';
  static const album = '앨범에서 선택';
  static const remove = '기본 이미지 적용';
  static const uploadFailed = '사진을 올리지 못했어요. 잠시 후 다시 시도해 주세요.';
  static const removeFailed = '사진을 내리지 못했어요. 잠시 후 다시 시도해 주세요.';
}
