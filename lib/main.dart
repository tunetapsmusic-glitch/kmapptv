import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

const Color kPinkPrimary = Color(0xFFFF2E93);
const Color kPinkSoft = Color(0xFFFF79B0);
const Color kBgBlack = Color(0xFF09090C);
const Color kCardDark = Color(0xFF14131A);

class KMTrack {
  final String title;
  final String artist;
  final String coverUrl;
  final bool isShort;
  final String category;
  final int viewCount;
  String? youtubeVideoId;

  KMTrack({
    required this.title,
    required this.artist,
    required this.coverUrl,
    required this.isShort,
    this.category = 'Chart',
    this.viewCount = 0,
    this.youtubeVideoId,
  });
}

BoxDecoration buildKMCoverGlowDecoration({
  required bool active,
  required double radius,
}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: active ? kPinkPrimary : kPinkSoft.withOpacity(0.35),
      width: active ? 2.0 : 1.0,
    ),
    boxShadow: [
      BoxShadow(
        color: kPinkPrimary.withOpacity(active ? 0.55 : 0.22),
        blurRadius: active ? 22 : 14,
        spreadRadius: active ? 1.5 : 0,
      ),
    ],
  );
}

Widget buildKMNavButton({
  required String label,
  required bool isSelected,
  required VoidCallback onPressed,
}) {
  return Focus(
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: isSelected ? kPinkPrimary.withOpacity(0.18) : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected ? kPinkPrimary : Colors.transparent,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: kPinkPrimary.withOpacity(0.35),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        onPressed: onPressed,
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    ),
  );
}

Widget buildKMShortsCarousel({
  required String sectionTitle,
  required List<KMTrack> items,
  required KMTrack? currentTrack,
  required String emptyMessage,
  required void Function(int index) onSelectIndex,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
    decoration: BoxDecoration(
      color: kCardDark,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                sectionTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            if (items.isNotEmpty)
              Text(
                '${items.length} Shorts',
                style: const TextStyle(
                  color: kPinkSoft,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              emptyMessage,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          )
        else
          SizedBox(
            height: 244,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final isPlaying = currentTrack == item;
                return Focus(
                  child: Container(
                    width: 126,
                    margin: const EdgeInsets.only(right: 12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onSelectIndex(index),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 9 / 16,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  decoration: buildKMCoverGlowDecoration(
                                    active: isPlaying,
                                    radius: 12,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(11),
                                    child: Image.network(
                                      item.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          Container(color: Colors.white12),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.72),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isPlaying
                                            ? kPinkPrimary
                                            : Colors.white24,
                                      ),
                                    ),
                                    child: Icon(
                                      isPlaying
                                          ? Icons.equalizer
                                          : Icons.play_arrow_rounded,
                                      size: 14,
                                      color: isPlaying
                                          ? kPinkPrimary
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isPlaying ? kPinkSoft : Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            item.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    ),
  );
}

Widget buildTopTracksSection({
  required String title,
  required String subtitle,
  required List<KMTrack> tracks,
  required KMTrack? currentTrack,
  required void Function(int index) onSelectTrack,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: kCardDark,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$subtitle • ${tracks.length} músicas',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (tracks.isNotEmpty)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPinkPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: () => onSelectTrack(0),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text(
                  'Tocar tudo',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (tracks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Nenhuma música disponível no momento.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              final bool isPlaying = currentTrack == track;
              return Focus(
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: isPlaying
                        ? const Color(0xFF241420)
                        : const Color(0xFF1A1822),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isPlaying ? kPinkPrimary : Colors.white10,
                    ),
                  ),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${index + 1}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isPlaying ? kPinkPrimary : Colors.white38,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 48,
                          height: 48,
                          decoration: buildKMCoverGlowDecoration(
                            active: isPlaying,
                            radius: 8,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Image.network(
                              track.coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  Container(color: Colors.white10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isPlaying ? kPinkSoft : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Icon(
                      isPlaying ? Icons.equalizer : Icons.play_circle_fill,
                      size: 26,
                      color: isPlaying ? kPinkPrimary : kPinkSoft,
                    ),
                    onTap: () => onSelectTrack(index),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const KMApp());
}

class KMApp extends StatelessWidget {
  const KMApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KM',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: kBgBlack,
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: kPinkPrimary,
          surface: kCardDark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _subscribeUrl =
      'https://www.youtube.com/@kmmusichits?sub_confirmation=1';
  static const String _youtubeShortsApiKey = String.fromEnvironment('YT_KEY');

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<KMTrack> _recentShorts = [];
  List<KMTrack> _popularShorts = [];
  List<KMTrack> _topMostListened = [];
  List<KMTrack> _searchResults = [];

  List<KMTrack> _currentActiveList = [];
  int _currentTrackIndex = -1;

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isLoadingPlayer = false;
  bool _isDraggingTimeline = false;
  double _dragPositionMs = 0;
  int _selectedTab = 0;

  VideoPlayerController? _controller;
  KMTrack? _currentTrack;

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    try {
      final channelShorts = await _loadChannelShorts();
      final recentList = List<KMTrack>.from(channelShorts);
      final popularList = List<KMTrack>.from(channelShorts)
        ..sort((a, b) => b.viewCount.compareTo(a.viewCount));

      final topTracks = await _loadTopMostListened();

      if (mounted) {
        setState(() {
          _recentShorts = recentList;
          _popularShorts = popularList;
          _topMostListened = topTracks;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<List<KMTrack>> _loadChannelShorts() async {
    final List<KMTrack> shorts = [];
    final apiKey = _youtubeShortsApiKey.trim();

    if (apiKey.isNotEmpty) {
      try {
        final channelUri = Uri.parse(
          'https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet&forHandle=kmmusichits&key=$apiKey',
        );
        final channelRes = await http.get(channelUri);
        if (channelRes.statusCode == 200) {
          final chJson = json.decode(channelRes.body);
          final chItems = chJson['items'] as List<dynamic>? ?? [];
          if (chItems.isNotEmpty) {
            final uploadsPlaylistId = chItems.first['contentDetails']
                    ?['relatedPlaylists']?['uploads']
                ?.toString();
            final channelTitle =
                (chItems.first['snippet']?['title'] ?? 'Kabana Master Music')
                    .toString();

            if (uploadsPlaylistId != null && uploadsPlaylistId.isNotEmpty) {
              final itemsUri = Uri.parse(
                'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet,contentDetails&playlistId=$uploadsPlaylistId&maxResults=30&key=$apiKey',
              );
              final itemsRes = await http.get(itemsUri);
              if (itemsRes.statusCode == 200) {
                final itemsJson = json.decode(itemsRes.body);
                final rawItems = itemsJson['items'] as List<dynamic>? ?? [];

                final List<String> videoIds = [];
                final Map<String, Map<String, dynamic>> metaById = {};

                for (var i = 0; i < rawItems.length; i++) {
                  final snip = rawItems[i]['snippet'] ?? {};
                  final vidId = snip['resourceId']?['videoId']?.toString();
                  if (vidId != null && vidId.isNotEmpty) {
                    videoIds.add(vidId);
                    metaById[vidId] = {
                      'title': (snip['title'] ?? 'Short').toString(),
                      'thumb': (snip['thumbnails']?['high']?['url'] ??
                              snip['thumbnails']?['medium']?['url'] ??
                              '')
                          .toString(),
                      'order': rawItems.length - i,
                    };
                  }
                }

                if (videoIds.isNotEmpty) {
                  final statsUri = Uri.parse(
                    'https://www.googleapis.com/youtube/v3/videos?part=contentDetails,statistics&id=${videoIds.join(",")}&key=$apiKey',
                  );
                  final statsRes = await http.get(statsUri);
                  if (statsRes.statusCode == 200) {
                    final statsJson = json.decode(statsRes.body);
                    final vidItems = statsJson['items'] as List<dynamic>? ?? [];

                    for (final v in vidItems) {
                      final id = v['id']?.toString() ?? '';
                      final isoDur =
                          v['contentDetails']?['duration']?.toString() ?? '';
                      if (_isShortIsoDuration(isoDur)) {
                        final views = int.tryParse(
                                v['statistics']?['viewCount']?.toString() ??
                                    '0') ??
                            0;
                        final meta = metaById[id] ?? {};
                        shorts.add(
                          KMTrack(
                            title: (meta['title'] ?? 'Short').toString(),
                            artist: channelTitle,
                            coverUrl: (meta['thumb'] ?? '').toString(),
                            isShort: true,
                            category: 'Shorts',
                            viewCount:
                                views > 0 ? views : (meta['order'] as int? ?? 0),
                            youtubeVideoId: id,
                          ),
                        );
                      }
                    }
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (shorts.isNotEmpty) {
      return shorts;
    }

    // Fallback via youtube_explode_dart caso YT_KEY não esteja disponível ou não devolva itens
    try {
      final channel = await _yt.channels.getByHandle('@kmmusichits');
      var count = 0;
      await for (final video in _yt.channels.getUploads(channel.id)) {
        final dur = video.duration;
        if (dur == null || dur.inSeconds <= 180) {
          shorts.add(
            KMTrack(
              title: video.title,
              artist: channel.title,
              coverUrl: video.thumbnails.highResUrl,
              isShort: true,
              category: 'Shorts',
              viewCount: video.engagement.viewCount,
              youtubeVideoId: video.id.value,
            ),
          );
          count++;
          if (count >= 25) break;
        }
      }
    } catch (_) {}

    return shorts;
  }

  bool _isShortIsoDuration(String iso) {
    if (iso.isEmpty) return true;
    if (iso.contains('H')) return false;
    final minMatch = RegExp(r'(\d+)M').firstMatch(iso);
    final secMatch = RegExp(r'(\d+)S').firstMatch(iso);
    final mins = int.tryParse(minMatch?.group(1) ?? '0') ?? 0;
    final secs = int.tryParse(secMatch?.group(1) ?? '0') ?? 0;
    return (mins * 60 + secs) <= 180;
  }

  Future<List<KMTrack>> _loadTopMostListened() async {
    try {
      final res =
          await http.get(Uri.parse('https://api.deezer.com/chart/0/tracks?limit=30'));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final rawData = decoded['data'];
        if (rawData is List) {
          return _parseDeezerTracks(rawData, 'Top Mais Ouvidas');
        }
      }
    } catch (_) {}
    return [];
  }

  List<KMTrack> _parseDeezerTracks(List<dynamic> rawList, String category) {
    final List<KMTrack> tracks = [];
    for (final item in rawList) {
      final title = (item['title'] ?? '').toString().trim();
      final artist = (item['artist']?['name'] ?? 'Artista').toString().trim();
      final cover = (item['album']?['cover_medium'] ??
              item['album']?['cover_big'] ??
              item['album']?['cover'] ??
              '')
          .toString();
      if (title.isNotEmpty) {
        tracks.add(
          KMTrack(
            title: title,
            artist: artist,
            coverUrl: cover,
            isShort: false,
            category: category,
          ),
        );
      }
    }
    return tracks;
  }

  void _onSearchChanged(String query) {
    if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      if (query.trim().isNotEmpty) {
        _performSearch(query.trim());
      } else if (mounted) {
        setState(() => _searchResults = []);
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final encoded = Uri.encodeComponent(query);
      final res = await http
          .get(Uri.parse('https://api.deezer.com/search?q=$encoded&limit=20'));
      List<KMTrack> searchList = [];
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final rawData = decoded['data'];
        if (rawData is List) {
          searchList = _parseDeezerTracks(rawData, 'Pesquisa');
        }
      }
      if (mounted) {
        setState(() {
          _searchResults = searchList;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _attachControllerListener(VideoPlayerController ctrl) {
    ctrl.addListener(() {
      if (!mounted || _controller != ctrl) return;
      if (!_isDraggingTimeline) {
        setState(() {});
      }
    });
  }

  Future<void> _playTrackAtIndex(List<KMTrack> trackList, int index) async {
    if (index < 0 || index >= trackList.length) return;
    final track = trackList[index];
    setState(() {
      _currentActiveList = trackList;
      _currentTrackIndex = index;
      _currentTrack = track;
      _isLoadingPlayer = true;
      _isDraggingTimeline = false;
      _dragPositionMs = 0;
    });

    await _controller?.dispose();
    _controller = null;

    try {
      String? videoId = track.youtubeVideoId;
      if (videoId == null || videoId.isEmpty) {
        final query = '${track.title} ${track.artist} official video';
        final results = await _yt.search.search(query);
        if (results.isNotEmpty) {
          videoId = results.first.id.value;
          track.youtubeVideoId = videoId;
        }
      }

      if (videoId != null && videoId.isNotEmpty) {
        final manifest = await _yt.videos.streamsClient.getManifest(videoId);
        final streamUrl = manifest.muxed.withHighestBitrate().url.toString();
        final newCtrl = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        _controller = newCtrl;
        _attachControllerListener(newCtrl);
        await newCtrl.initialize();
        await newCtrl.play();
        await newCtrl.setLooping(track.isShort);
      }
    } catch (_) {}

    if (mounted) setState(() => _isLoadingPlayer = false);
  }

  Future<void> _togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
    } else {
      await ctrl.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _seekToMilliseconds(double ms) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final target = Duration(milliseconds: ms.round());
    await ctrl.seekTo(target);
    if (mounted) {
      setState(() {
        _isDraggingTimeline = false;
      });
    }
  }

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _playNextTrack() {
    if (_currentActiveList.isNotEmpty &&
        _currentTrackIndex < _currentActiveList.length - 1) {
      _playTrackAtIndex(_currentActiveList, _currentTrackIndex + 1);
    }
  }

  void _playPreviousTrack() {
    if (_currentActiveList.isNotEmpty && _currentTrackIndex > 0) {
      _playTrackAtIndex(_currentActiveList, _currentTrackIndex - 1);
    }
  }

  void _closePlayer() async {
    await _controller?.dispose();
    if (mounted) {
      setState(() {
        _controller = null;
        _currentTrack = null;
        _currentActiveList = [];
        _currentTrackIndex = -1;
        _isLoadingPlayer = false;
        _isDraggingTimeline = false;
      });
    }
  }

  Future<void> _openSubscribeLink() async {
    await launchUrl(Uri.parse(_subscribeUrl),
        mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    _controller?.dispose();
    _yt.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isTVMode = MediaQuery.of(context).size.width > 700;
    final bool isShortPlayer = _currentTrack?.isShort ?? false;
    final double currentAspectRatio = isShortPlayer ? (9 / 16) : (16 / 9);
    final double playerHeight = isTVMode
        ? (isShortPlayer ? 340.0 : 260.0)
        : (isShortPlayer ? 270.0 : 190.0);

    final bool hasInitializedVideo =
        _controller != null && _controller!.value.isInitialized;
    final int durationMs =
        hasInitializedVideo ? _controller!.value.duration.inMilliseconds : 0;
    final int positionMs =
        hasInitializedVideo ? _controller!.value.position.inMilliseconds : 0;
    final double sliderMax = durationMs > 0 ? durationMs.toDouble() : 1.0;
    final double sliderValue = (_isDraggingTimeline
            ? _dragPositionMs
            : positionMs.toDouble())
        .clamp(0.0, sliderMax);

    return Scaffold(
      bottomNavigationBar: isTVMode
          ? null
          : Container(
              decoration: BoxDecoration(
                color: const Color(0xFF070609),
                border: Border(
                  top: BorderSide(
                    color: kPinkPrimary.withOpacity(0.25),
                    width: 1,
                  ),
                ),
              ),
              child: BottomNavigationBar(
                currentIndex: _selectedTab,
                onTap: (index) => setState(() => _selectedTab = index),
                backgroundColor: const Color(0xFF070609),
                selectedItemColor: kPinkPrimary,
                unselectedItemColor: Colors.white54,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                ),
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.home_rounded),
                    label: 'Início',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.leaderboard_rounded),
                    label: 'Charts',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.search_rounded),
                    label: 'Pesquisa',
                  ),
                ],
              ),
            ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1A0A14), kBgBlack],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF070609),
                  border: Border(
                    bottom: BorderSide(
                        color: kPinkPrimary.withOpacity(0.22), width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'KM',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.5,
                        shadows: [
                          Shadow(
                            color: kPinkPrimary.withOpacity(0.55),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                    ),
                    if (isTVMode) ...[
                      const SizedBox(width: 24),
                      buildKMNavButton(
                        label: 'Início',
                        isSelected: _selectedTab == 0,
                        onPressed: () => setState(() => _selectedTab = 0),
                      ),
                      buildKMNavButton(
                        label: 'Charts',
                        isSelected: _selectedTab == 1,
                        onPressed: () => setState(() => _selectedTab = 1),
                      ),
                      buildKMNavButton(
                        label: 'Pesquisa',
                        isSelected: _selectedTab == 2,
                        onPressed: () => setState(() => _selectedTab = 2),
                      ),
                    ],
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Focus(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kPinkPrimary.withOpacity(0.18),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                  color: kPinkPrimary.withOpacity(0.75),
                                  width: 1),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 9),
                          ),
                          onPressed: _openSubscribeLink,
                          icon: const Icon(Icons.notifications_active_outlined,
                              size: 16, color: kPinkSoft),
                          label: const Text(
                            'Subscrever',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_currentTrack != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kCardDark,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: kPinkPrimary.withOpacity(0.4)),
                    boxShadow: [
                      BoxShadow(
                        color: kPinkPrimary.withOpacity(0.22),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: kPinkPrimary.withOpacity(0.45),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                _currentTrack!.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: Colors.white10),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _currentTrack!.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  _currentTrack!.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Anterior',
                                icon: const Icon(Icons.skip_previous,
                                    color: Colors.white),
                                onPressed: _currentTrackIndex > 0
                                    ? _playPreviousTrack
                                    : null,
                              ),
                              IconButton(
                                tooltip: hasInitializedVideo &&
                                        _controller!.value.isPlaying
                                    ? 'Pausar'
                                    : 'Reproduzir',
                                icon: Icon(
                                  hasInitializedVideo &&
                                          _controller!.value.isPlaying
                                      ? Icons.pause_circle_filled
                                      : Icons.play_circle_filled,
                                  color: kPinkPrimary,
                                  size: 30,
                                ),
                                onPressed:
                                    hasInitializedVideo ? _togglePlayPause : null,
                              ),
                              IconButton(
                                tooltip: 'Próximo',
                                icon: const Icon(Icons.skip_next,
                                    color: Colors.white),
                                onPressed: _currentTrackIndex <
                                        _currentActiveList.length - 1
                                    ? _playNextTrack
                                    : null,
                              ),
                              IconButton(
                                tooltip: 'Fechar',
                                icon: const Icon(Icons.close,
                                    color: Colors.white70, size: 20),
                                onPressed: _closePlayer,
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: playerHeight,
                        child: Center(
                          child: _isLoadingPlayer || !hasInitializedVideo
                              ? const CircularProgressIndicator(
                                  color: kPinkPrimary)
                              : Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: kPinkPrimary.withOpacity(0.35),
                                        blurRadius: 20,
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: AspectRatio(
                                      aspectRatio: currentAspectRatio,
                                      child: VideoPlayer(_controller!),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      if (hasInitializedVideo && durationMs > 0) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              _formatDuration(
                                  Duration(milliseconds: sliderValue.round())),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: kPinkPrimary,
                                  inactiveTrackColor: Colors.white16,
                                  thumbColor: kPinkSoft,
                                  overlayColor: kPinkPrimary.withOpacity(0.2),
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6),
                                ),
                                child: Slider(
                                  min: 0,
                                  max: sliderMax,
                                  value: sliderValue,
                                  onChangeStart: (val) {
                                    setState(() {
                                      _isDraggingTimeline = true;
                                      _dragPositionMs = val;
                                    });
                                  },
                                  onChanged: (val) {
                                    setState(() {
                                      _dragPositionMs = val;
                                    });
                                  },
                                  onChangeEnd: _seekToMilliseconds,
                                ),
                              ),
                            ),
                            Text(
                              _formatDuration(
                                  Duration(milliseconds: durationMs)),
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: kPinkPrimary))
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (_selectedTab == 0) ...[
                                  buildKMShortsCarousel(
                                    sectionTitle: 'Shorts Mais Recentes',
                                    items: _recentShorts,
                                    currentTrack: _currentTrack,
                                    emptyMessage:
                                        'Não foi possível carregar os Shorts de @kmmusichits agora.',
                                    onSelectIndex: (idx) =>
                                        _playTrackAtIndex(_recentShorts, idx),
                                  ),
                                  const SizedBox(height: 22),
                                  buildKMShortsCarousel(
                                    sectionTitle: 'Shorts Mais Populares',
                                    items: _popularShorts,
                                    currentTrack: _currentTrack,
                                    emptyMessage:
                                        'Sem Shorts disponíveis para ordenar por popularidade.',
                                    onSelectIndex: (idx) =>
                                        _playTrackAtIndex(_popularShorts, idx),
                                  ),
                                ],
                                if (_selectedTab == 1) ...[
                                  buildTopTracksSection(
                                    title: 'Top Mais Ouvidas',
                                    subtitle: 'Faixas em destaque no chart',
                                    tracks: _topMostListened,
                                    currentTrack: _currentTrack,
                                    onSelectTrack: (idx) => _playTrackAtIndex(
                                        _topMostListened, idx),
                                  ),
                                ],
                                if (_selectedTab == 2) ...[
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: kCardDark,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                          color: kPinkPrimary.withOpacity(0.18)),
                                    ),
                                    child: Column(
                                      children: [
                                        SizedBox(
                                          width:
                                              isTVMode ? 520 : double.infinity,
                                          child: TextField(
                                            controller: _searchController,
                                            style: const TextStyle(
                                                color: Colors.white),
                                            onChanged: _onSearchChanged,
                                            decoration: InputDecoration(
                                              hintText:
                                                  'Pesquisar música ou artista',
                                              hintStyle: const TextStyle(
                                                  color: Colors.white38),
                                              prefixIcon: const Icon(
                                                  Icons.search,
                                                  color: kPinkSoft),
                                              filled: true,
                                              fillColor: const Color(0xFF1F1C29),
                                              focusedBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(30),
                                                borderSide: const BorderSide(
                                                    color: kPinkPrimary),
                                              ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(30),
                                                borderSide: BorderSide(
                                                    color: kPinkPrimary
                                                        .withOpacity(0.25)),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        if (_isSearching)
                                          const Padding(
                                            padding: EdgeInsets.all(20),
                                            child: CircularProgressIndicator(
                                                color: kPinkPrimary),
                                          )
                                        else if (_searchResults.isNotEmpty)
                                          ListView.builder(
                                            shrinkWrap: true,
                                            physics:
                                                const NeverScrollableScrollPhysics(),
                                            itemCount: _searchResults.length,
                                            itemBuilder: (context, index) {
                                              final item = _searchResults[index];
                                              final isPlaying =
                                                  _currentTrack == item;
                                              return Focus(
                                                child: Container(
                                                  margin:
                                                      const EdgeInsets.symmetric(
                                                          vertical: 5),
                                                  decoration: BoxDecoration(
                                                    color: isPlaying
                                                        ? const Color(
                                                            0xFF241420)
                                                        : const Color(
                                                            0xFF1A1822),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                    border: Border.all(
                                                      color: isPlaying
                                                          ? kPinkPrimary
                                                          : Colors.white10,
                                                    ),
                                                  ),
                                                  child: ListTile(
                                                    contentPadding:
                                                        const EdgeInsets
                                                            .symmetric(
                                                            horizontal: 12,
                                                            vertical: 6),
                                                    leading: Container(
                                                      width: 52,
                                                      height: 52,
                                                      decoration:
                                                          buildKMCoverGlowDecoration(
                                                        active: isPlaying,
                                                        radius: 8,
                                                      ),
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(7),
                                                        child: Image.network(
                                                          item.coverUrl,
                                                          fit: BoxFit.cover,
                                                          errorBuilder: (_, __,
                                                                  ___) =>
                                                              Container(
                                                                  color: Colors
                                                                      .white10),
                                                        ),
                                                      ),
                                                    ),
                                                    title: Text(
                                                      item.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                    subtitle: Text(
                                                      item.artist,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: Colors.white54,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                    trailing: Icon(
                                                      isPlaying
                                                          ? Icons.equalizer
                                                          : Icons
                                                              .play_circle_fill,
                                                      size: 26,
                                                      color: isPlaying
                                                          ? kPinkPrimary
                                                          : kPinkSoft,
                                                    ),
                                                    onTap: () =>
                                                        _playTrackAtIndex(
                                                            _searchResults,
                                                            index),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
