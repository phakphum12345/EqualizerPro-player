import 'dart:async';

import 'package:equalizer_pro/youtube/youtube_playback_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

// Verify the embedded player pauses at foreground boundaries and advances
// only from genuine official-player ended events.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pauses the selected video on background', () async {
    final fake = _FakeYoutubePlayerController();
    final controller = YoutubePlaybackController(playerFactory: (_) => fake);

    await controller.playVideo(
      videoId: 'M7lc1UVf-VE',
      title: 'Example video',
      channelTitle: 'Example channel',
    );

    expect(controller.hasVideo, isTrue);
    expect(controller.videoId, 'M7lc1UVf-VE');
    expect(controller.title, 'Example video');
    expect(controller.channelTitle, 'Example channel');

    controller.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(fake.pauseCount, 1);

    controller.clear();
    expect(controller.hasVideo, isFalse);
    expect(controller.videoId, isNull);
    expect(fake.closed, isTrue);

    controller.dispose();
  });

  test(
    'automatically plays the next queued video exactly once on ended',
    () async {
      final players = <_FakeYoutubePlayerController>[];
      final controller = YoutubePlaybackController(
        playerFactory: (_) {
          final player = _FakeYoutubePlayerController();
          players.add(player);
          return player;
        },
      );
  
      controller.setQueue(
        ['video-1', 'video-2', 'video-3'],
        ['One', 'Two', 'Three'],
        0,
      );
      await controller.playVideo(
        videoId: 'video-1',
        title: 'One',
        channelTitle: 'Channel',
      );
  
      players.first.emit(PlayerState.ended);
      players.first.emit(PlayerState.ended);
      await Future<void>.delayed(Duration.zero);
  
      expect(controller.videoId, 'video-2');
      expect(controller.queueIndex, 1);
      expect(players, hasLength(2));
      expect(players.first.closed, isTrue);
  
      controller.clear();
      controller.dispose();
    },
  );

  test('stops after the final queued video when repeat is off', () async {
    final fake = _FakeYoutubePlayerController();
    final controller = YoutubePlaybackController(playerFactory: (_) => fake);
    controller.setQueue(['video-1'], ['One'], 0);

    await controller.playVideo(
      videoId: 'video-1',
      title: 'One',
      channelTitle: 'Channel',
    );
    fake.emit(PlayerState.ended);
    await Future<void>.delayed(Duration.zero);

    expect(controller.isPlaying, isFalse);
    expect(controller.videoId, 'video-1');

    controller.clear();
    controller.dispose();
  });

  test('repeat one replays the current item after ended', () async {
    final players = <_FakeYoutubePlayerController>[];
    final controller = YoutubePlaybackController(
      playerFactory: (_) {
        final player = _FakeYoutubePlayerController();
        players.add(player);
        return player;
      },
    );
    controller.setRepeatMode(YoutubeRepeatMode.one);

    await controller.playVideo(
      videoId: 'video-1',
      title: 'One',
      channelTitle: 'Channel',
    );
    players.first.emit(PlayerState.ended);
    await Future<void>.delayed(Duration.zero);

    expect(players, hasLength(2));
    expect(controller.videoId, 'video-1');
    expect(controller.isPlaying, isTrue);

    controller.clear();
    controller.dispose();
  });
}

class _FakeYoutubePlayerController implements YoutubePlayerController {
  final StreamController<YoutubePlayerValue> _events =
      StreamController<YoutubePlayerValue>.broadcast();
  int pauseCount = 0;
  bool closed = false;

  @override
  Stream<YoutubePlayerValue> get stream => _events.stream;

  void emit(PlayerState state) {
    _events.add(YoutubePlayerValue(playerState: state));
  }

  @override
  Future<void> pauseVideo() async {
    pauseCount++;
  }

  @override
  Future<void> close() async {
    closed = true;
    await _events.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
