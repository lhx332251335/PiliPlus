import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/utils/accounts/account.dart' show NoAccount;
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show GetxController;
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

class _Stream extends Fake implements PlayerStream {
  final positions = StreamController<Duration>.broadcast(sync: true);
  @override
  Stream<Duration> get buffer => Stream.value(Duration.zero);
  @override
  Stream<Duration> get position => positions.stream;
}

class _Player extends Fake implements Player {
  @override
  final _Stream stream = _Stream();
}

class _Config with BlockConfigMixin {}

class _Playback extends GetxController with BlockMixin {
  @override
  final blockConfig = _Config();
  @override
  final _Player player = _Player();
  @override
  bool get autoPlay => false;
  @override
  bool get preInitPlayer => false;
  @override
  bool get isUgc => true;
  @override
  int get timeLength => 958000;
  @override
  int get currPosInMilliseconds => 0;
  final seeks = <Duration>[];
  @override
  Future<void> seekTo(Duration duration) async => seeks.add(duration);
}

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pili-sb-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.putAll({
      SettingBoxKey.enableSponsorBlock: true,
      SettingBoxKey.blockTrack: false,
      SettingBoxKey.retryCount: 0,
    });
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('upgrade handles absent and explicitly saved legacy defaults', () async {
    expect(Pref.blockServer, SponsorBlockApi.server);
    for (final value in [
      'https://www.bsbsb.top',
      ' https://www.bsbsb.top/ ',
      '',
    ]) {
      await GStorage.setting.put(SettingBoxKey.blockServer, value);
      expect(Pref.blockServer, SponsorBlockApi.server);
    }
  });

  test(
    'custom hosts and case-sensitive paths survive upgrade and reset',
    () async {
      const url = 'https://www.bsbsb.top.example.org/MyServer';
      await GStorage.setting.put(SettingBoxKey.blockServer, '$url/');
      expect(Pref.blockServer, url);
      await GStorage.setting.delete(SettingBoxKey.blockServer);
      expect(Pref.blockServer, SponsorBlockApi.server);
    },
  );

  test(
    'anonymous ready and segment requests drive a single automatic seek',
    () async {
      await GStorage.setting.put(
        SettingBoxKey.blockServer,
        'https://www.bsbsb.top',
      );
      Request();
      final requests = <dio.RequestOptions>[];
      Request.dio.interceptors.add(AccountManager());
      Request.dio.interceptors.add(
        dio.InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              dio.Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: options.uri.path == '/api/ready'
                    ? 'OK'
                    : [
                        {
                          'category': 'sponsor',
                          'actionType': 'skip',
                          'UUID': 'test',
                          'cid': '123',
                          'segment': [375.083, 412.727],
                          'videoDuration': 958,
                        },
                      ],
              ),
            );
          },
        ),
      );
      expect((await SponsorBlock.ready()).isSuccess, isTrue);
      final playback = _Playback();
      final stream = playback.player.stream.positions;
      addTearDown(() async {
        playback.onClose();
        await stream.close();
        Request.dio.close(force: true);
      });
      await playback.querySponsorBlock(bvid: 'BVtest', cid: 123);
      expect(requests.map((r) => r.uri.path), [
        '/api/ready',
        '/api/skipSegments',
      ]);
      for (final request in requests) {
        expect(request.uri.origin, SponsorBlockApi.server);
        expect(request.extra['account'], isA<NoAccount>());
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('cookie')),
        );
      }
      expect(requests.last.uri.queryParameters, {
        'videoID': 'BVtest',
        'cid': '123',
      });
      expect(playback.segmentProgressList, hasLength(1));
      await playback.initSkip();
      stream.add(const Duration(seconds: 374));
      expect(playback.seeks, isEmpty);
      stream
        ..add(const Duration(seconds: 376))
        ..add(const Duration(seconds: 377));
      expect(playback.seeks, [const Duration(milliseconds: 412727)]);
    },
  );
}
