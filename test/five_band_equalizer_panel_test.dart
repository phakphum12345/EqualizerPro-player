// dart format off
import 'package:equalizer_pro/features/equalizer/five_band_equalizer_panel.dart';
import 'package:equalizer_pro/studio/studio_controller.dart';
import 'package:equalizer_pro/youtube/youtube_playback_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('shows five real EQ bands and a preamp control', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = StudioController(audioEnabled: false);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<StudioController>.value(value: controller),
          Provider<YoutubePlaybackController?>.value(value: null),
        ],
        child: const MaterialApp(
          home: Scaffold(body: FiveBandEqualizerPanel()),
        ),
      ),
    );

    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(find.text('230'), findsOneWidget);
    expect(find.text('910'), findsOneWidget);
    expect(find.text('3.6K'), findsOneWidget);
    expect(find.text('14K'), findsOneWidget);
    expect(find.text('Pre'), findsOneWidget);
    expect(find.text('DSP IDLE'), findsOneWidget);

    controller.dispose();
  });

  test(
    'groups five-band adjustments into real DSP bands and clamps preamp',
    () async {
      SharedPreferences.setMockInitialValues({});
      final controller = StudioController(audioEnabled: false);
      final untouchedBandGain = controller.bands[2].gain;

      controller.updateBandGroup([0, 1], 7);
      controller.setPreampDb(18);

      expect(controller.bands[0].gain, 7);
      expect(controller.bands[1].gain, 7);
      expect(controller.bands[2].gain, untouchedBandGain);
      expect(controller.preampDb, 12);

      await Future<void>.delayed(Duration.zero);
      controller.dispose();
    },
  );
}
// dart format on
