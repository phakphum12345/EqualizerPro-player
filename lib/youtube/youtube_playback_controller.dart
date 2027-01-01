import 'package:flutter/widgets.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

/// Owns the single official embedded YouTube player used by Studio.
///
/// This controller stores metadata and playback state only. It does not
/// expose the embedded player's audio samples to the local DSP engine.
class YoutubePlaybackController extends ChangeNotifier
    with WidgetsBindingObserver {
  YoutubePlayerController? _playerController;
  String? videoId;
  String? title;
  String? channelTitle;

  YoutubePlaybackController() {
    WidgetsBinding.instance.addObserver(this);
  }

  bool get hasVideo => _playerController != null;
  YoutubePlayerController? get playerController => _playerController;

  void playVideo({
    required String videoId,
    required String title,
    required String channelTitle,
  }) {
    final previous = _playerController;
    _playerController = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        strictRelatedVideos: true,
      ),
    );
    this.videoId = videoId;
    this.title = title;
    this.channelTitle = channelTitle;
    if (previous != null) {
      previous.close();
    }
    notifyListeners();
  }

  void pauseForHiddenPage() {
    _playerController?.pauseVideo();
  }

  void clear() {
    final previous = _playerController;
    _playerController = null;
    videoId = null;
    title = null;
    channelTitle = null;
    previous?.close();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        pauseForHiddenPage();
      case AppLifecycleState.resumed:
        // Do not auto-resume embedded YouTube playback.
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _playerController?.close();
    _playerController = null;
    super.dispose();
  }
}
