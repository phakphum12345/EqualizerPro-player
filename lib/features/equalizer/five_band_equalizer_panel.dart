// dart format off
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../studio/studio_controller.dart';
import '../../youtube/youtube_playback_controller.dart';

class FiveBandEqualizerPanel extends StatelessWidget {
  const FiveBandEqualizerPanel({super.key});

  static const _bands = [
    _BandSpec('60', [0, 1]),
    _BandSpec('230', [2, 3]),
    _BandSpec('910', [4, 5]),
    _BandSpec('3.6K', [6, 7]),
    _BandSpec('14K', [8, 9]),
  ];

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<StudioController>();
    final youtube = context.watch<YoutubePlaybackController?>();
    final youtubeActive = youtube?.hasVideo ?? false;
    final status = youtubeActive
        ? 'NOT ROUTED'
        : controller.isLocalDspLive
        ? 'DSP LIVE'
        : controller.dspFiltersReady
        ? 'DSP READY'
        : 'DSP IDLE';
    final statusColor = youtubeActive
        ? AppColors.pink
        : controller.isLocalDspLive
        ? AppColors.cyan
        : AppColors.subText;

    return Card(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Equalizer',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: controller.equalizerEnabled,
                  onChanged: youtubeActive
                      ? null
                      : (_) => controller.toggleEqualizer(),
                ),
              ],
            ),
            if (youtubeActive)
              const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 12),
                child: Text(
                  'YouTube embedded audio is not available to the local DSP. '
                  'EQ controls are disabled for this source.',
                  style: TextStyle(color: AppColors.subText, fontSize: 12),
                ),
              ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppColors.primaryLight,
                inactiveTrackColor: AppColors.track,
                thumbColor: AppColors.cyan,
                overlayColor: AppColors.primary.withValues(alpha: 0.16),
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 9,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final band in _bands)
                    Expanded(
                      child: _VerticalEqBand(
                        label: band.label,
                        value: _bandValue(controller, band),
                        onChanged: youtubeActive
                            ? null
                            : (value) => controller.updateBandGroup(
                                band.indices,
                                value,
                              ),
                      ),
                    ),
                  Expanded(
                    child: _VerticalEqBand(
                      label: 'Pre',
                      value: controller.preampDb,
                      onChanged: youtubeActive
                          ? null
                          : controller.setPreampDb,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Five-band controls map to the real ten-band DSP engine. '
              'Preamp is applied to the output gain stage.',
              style: TextStyle(color: AppColors.subText, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  double _bandValue(StudioController controller, _BandSpec band) {
    final total = band.indices.fold<double>(
      0,
      (sum, index) => sum + controller.bands[index].gain,
    );
    return total / band.indices.length;
  }
}

class _BandSpec {
  const _BandSpec(this.label, this.indices);

  final String label;
  final List<int> indices;
}

class _VerticalEqBand extends StatelessWidget {
  const _VerticalEqBand({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${value.toStringAsFixed(1)} dB',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
        ),
        SizedBox(
          height: 116,
          child: Center(
            child: RotatedBox(
              quarterTurns: 3,
              child: SizedBox(
                width: 104,
                child: Slider(
                  value: value.clamp(-12, 12).toDouble(),
                  min: -12,
                  max: 12,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.subText,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
// dart format on
