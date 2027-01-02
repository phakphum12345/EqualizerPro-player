import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

typedef YoutubePlayerControllerFactory =
    YoutubePlayerController Function(String videoId);

/// Owns the single official embedded YouTube player used by Studio.
///
/// This controller stores metadata and playback state only. It does not
/// expose the embedded player's audio samples to the local DSP engine.
class YoutubePlaybackController extends ChangeNotifier
    with WidgetsBindingObserver {
  YoutubePlaybackController({YoutubePlayerControllerFactory? playerFactory})
    : _playerFactory = playerFactory ?? _createPlayer {
    WidgetsBinding.instance.addObserver(this);
  }

  final YoutubePlayerControllerFactory _playerFactory;
  YoutubePlayerController? _playerController;
  int _playRequestGeneration = 0;
  String? videoId;
  String? title;
  String? channelTitle;
  String? channelId;
  String? channelThumbnailUrl;
  String? publishedAt;
  List<String> tags = const [];
  int? viewCount;
  int? likeCount;
  int? subscriberCount;
  List<String> queueIds = const [];
  List<String> queueTitles = const [];
  int queueIndex = -1;
  bool shuffle = false;
  bool isPlaying = false;

  static YoutubePlayerController _createPlayer(String videoId) {
    return YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        strictRelatedVideos: true,
      ),
    );
  }

  bool get hasVideo => _playerController != null;
  YoutubePlayerController? get playerController => _playerController;

  Future<void> playVideo({
    required String videoId,
    required String title,
    required String channelTitle,
    String? channelId,
    String? channelThumbnailUrl,
    String? publishedAt,
    List<String> tags = const [],
    int? viewCount,
    int? likeCount,
    int? subscriberCount,
  }) async {
    // A newer selection or clear() invalidates any in-flight player teardown.
    final requestGeneration = ++_playRequestGeneration;
    final previous = _playerController;
    _playerController = null;
    isPlaying = false;
    if (previous != null) {
      try {
        await previous.close();
      } catch (_) {
        // A failed teardown must not prevent selecting the next video.
      }
    }
    if (requestGeneration != _playRequestGeneration) return;

    final next = _playerFactory(videoId);
    if (requestGeneration != _playRequestGeneration) {
      await next.close();
      return;
    }
    _playerController = next;
    this.videoId = videoId;
    this.title = title;
    this.channelTitle = channelTitle;
    this.channelId = channelId;
    this.channelThumbnailUrl = channelThumbnailUrl;
    this.publishedAt = publishedAt;
    this.tags = List.unmodifiable(tags);
    this.viewCount = viewCount;
    this.likeCount = likeCount;
    this.subscriberCount = subscriberCount;
    isPlaying = true;
    notifyListeners();
  }

  void setQueue(List<String> ids, List<String> titles, int index) {
    queueIds = List.unmodifiable(ids);
    queueTitles = List.unmodifiable(titles);
    queueIndex = ids.isEmpty || index < 0
        ? -1
        : index.clamp(0, ids.length - 1).toInt();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    final player = _playerController;
    if (player == null) return;
    final shouldPlay = !isPlaying;
    if (shouldPlay) {
      await player.playVideo();
    } else {
      await player.pauseVideo();
    }
    if (!identical(player, _playerController)) return;
    isPlaying = shouldPlay;
    notifyListeners();
  }

  Future<void> playNext() => _playOffset(1);

  Future<void> playPrevious() => _playOffset(-1);

  Future<void> _playOffset(int offset) async {
    if (queueIds.isEmpty || queueTitles.length != queueIds.length) return;
    final next = shuffle
        ? math.Random().nextInt(queueIds.length)
        : (queueIndex + offset) % queueIds.length;
    queueIndex = next < 0 ? next + queueIds.length : next;
    await playVideo(
      videoId: queueIds[queueIndex],
      title: queueTitles[queueIndex],
      channelTitle: 'YouTube',
    );
  }

  void pauseForHiddenPage() {
    final player = _playerController;
    if (player != null) unawaited(player.pauseVideo());
  }

  void clear() {
    ++_playRequestGeneration;
    final previous = _playerController;
    _playerController = null;
    videoId = null;
    title = null;
    channelTitle = null;
    channelId = null;
    channelThumbnailUrl = null;
    publishedAt = null;
    tags = const [];
    viewCount = null;
    likeCount = null;
    subscriberCount = null;
    isPlaying = false;
    if (previous != null) unawaited(previous.close());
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
    ++_playRequestGeneration;
    final player = _playerController;
    _playerController = null;
    if (player != null) unawaited(player.close());
    super.dispose();
  }
}
