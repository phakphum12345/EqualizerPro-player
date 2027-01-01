import 'package:equalizer_pro/studio/studio_controller.dart';
import 'package:equalizer_pro/studio/studio_pages.dart';
import 'package:equalizer_pro/youtube/youtube_playback_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

// Diagnostics widget must remain truthful without a decoded local voice.
void main() {
  testWidgets('no source never reports DSP live', (tester) async {
    final controller = StudioController(audioEnabled: false);
    final youtube = YoutubePlaybackController(
      playerFactory: (_) => _FakeYoutubePlayerController(),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StudioController>.value(value: controller),
          ChangeNotifierProvider<YoutubePlaybackController>.value(
            value: youtube,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AudioDiagnosticsPanel()),
        ),
      ),
    );

    expect(find.text('DSP IDLE'), findsOneWidget);
    expect(find.text('No local source'), findsOneWidget);
    expect(find.text('Waiting for decoder'), findsOneWidget);
    expect(
      find.textContaining('YouTube embedded playback is separate'),
      findsOneWidget,
    );

    controller.dispose();
    youtube.dispose();
  });

  testWidgets('YouTube diagnostics never claim local DSP', (tester) async {
    final controller = StudioController(audioEnabled: false);
    final youtube = YoutubePlaybackController(
      playerFactory: (_) => _FakeYoutubePlayerController(),
    );
    await youtube.playVideo(
      videoId: 'M7lc1UVf-VE',
      title: 'Example video',
      channelTitle: 'Example channel',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StudioController>.value(value: controller),
          ChangeNotifierProvider<YoutubePlaybackController>.value(
            value: youtube,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AudioDiagnosticsPanel()),
        ),
      ),
    );

    expect(find.text('YOUTUBE · DSP OFF'), findsOneWidget);
    expect(find.text('YouTube embedded'), findsOneWidget);
    expect(find.text('PCM not exposed'), findsOneWidget);
    expect(find.text('Not routed'), findsOneWidget);

    controller.dispose();
    youtube.dispose();
  });
}

class _FakeYoutubePlayerController implements YoutubePlayerController {
  @override
  Future<void> close() async {}

  @override
  Future<void> pauseVideo() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
