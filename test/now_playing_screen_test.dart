import 'package:equalizer_pro/features/player/now_playing_screen.dart';
import 'package:equalizer_pro/studio/studio_controller.dart';
import 'package:equalizer_pro/youtube/youtube_playback_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Now Playing opens', (tester) async {
    final controller = StudioController(audioEnabled: false);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StudioController>.value(value: controller),
          Provider<YoutubePlaybackController?>.value(value: null),
        ],
        child: const MaterialApp(home: Scaffold(body: NowPlayingScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    expect(find.text('Now Playing'), findsOneWidget);
    expect(find.text('Drop a track to begin'), findsOneWidget);

    controller.dispose();
  });
}
