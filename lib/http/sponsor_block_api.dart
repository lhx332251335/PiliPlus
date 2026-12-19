// dart format width=200
abstract final class SponsorBlockApi {
  static const String server = 'https://bsb.prts.cc';
  // Older builds persisted the default URL even when tapping Reset.
  static String resolveServer(String? saved) {
    final url = saved?.trim().replaceFirst(RegExp(r'/+$'), '') ?? '';
    return url.isEmpty || url.toLowerCase() == 'https://www.bsbsb.top' ? server : url;
  }

  static const String bsbUrl = 'https://github.com/BilibiliSponsorBlock/plugin';

  static const String skipSegments = 'skipSegments';
  static const String voteOnSponsorTime = 'voteOnSponsorTime';
  static const String viewedVideoSponsorTime = 'viewedVideoSponsorTime';
  static const String portVideo = 'portVideo';

  static const String userInfo = 'userInfo';
  static const String ready = 'ready';
}
