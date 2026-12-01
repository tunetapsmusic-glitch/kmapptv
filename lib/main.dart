import 'dart:async';
import 'dart:convert';
import 'dart:ui';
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
const Color kGlassPill = Color(0xCC1B1924);

enum KMCollectionType { playlist, artist, album }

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

class KMCollectionItem {
  final String id;
  final String title;
  final String subtitle;
  final String coverUrl;
  final KMCollectionType type;
  final String? tracklistUrl;

  KMCollectionItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.type,
    this.tracklistUrl,
  });
}

class _DeezerChartBundle {
  final List<KMCollectionItem> playlists;
  final List<KMCollectionItem> artists;
  final List<KMCollectionItem> albums;
  final List<KMTrack> topTracks;

  _DeezerChartBundle({
    required this.playlists,
    required this.artists,
    required this.albums,
    required this.topTracks,
  });
}

class _TVFocusableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool isSelected;
  final double borderRadius;

  const _TVFocusableCard({
    Key? key,
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.borderRadius = 18,
  }) : super(key: key);

  @override
  State<_TVFocusableCard> createState() => _TVFocusableCardState();
}

class _TVFocusableCardState extends State<_TVFocusableCard> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) => setState(() => _hasFocus = focused),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedScale(
        scale: _hasFocus ? 1.04 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: _hasFocus
                    ? Colors.white
                    : (widget.isSelected
                        ? kPinkPrimary
                        : kPinkSoft.withOpacity(0.26)),
                width: _hasFocus ? 2.5 : (widget.isSelected ? 2.0 : 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: _hasFocus
                      ? kPinkPrimary.withOpacity(0.55)
                      : kPinkPrimary
                          .withOpacity(widget.isSelected ? 0.45 : 0.14),
                  blurRadius: _hasFocus ? 24 : 14,
                  spreadRadius: _hasFocus ? 2 : 0,
                ),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

Widget buildTVTopCapsuleNav({
  required int selectedTab,
  required ValueChanged<int> onSelectTab,
  required VoidCallback onSubscribe,
}) {
  final items = ['Início', 'Charts', 'Pesquisa'];
  return ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: kGlassPill,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: Colors.white12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.45),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...List.generate(items.length, (index) {
              final active = selectedTab == index;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: _TVFocusableCard(
                  borderRadius: 24,
                  isSelected: active,
                  onTap: () => onSelectTab(index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white.withOpacity(0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      items[index],
                      style: TextStyle(
                        color: active ? Colors.white : Colors.white70,
                        fontSize: 14,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(width: 6),
            _TVFocusableCard(
              borderRadius: 24,
              onTap: onSubscribe,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: kPinkPrimary.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notifications_active_outlined,
                        size: 15, color: kPinkSoft),
                    SizedBox(width: 6),
                    Text(
                      'Subscrever',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildSpotifyShelfRow({
  required String sectionTitle,
  required List<KMCollectionItem> items,
  required bool isTVMode,
  required bool isCircleItems,
  required void Function(KMCollectionItem item) onSelectItem,
}) {
  final double cardWidth = isTVMode ? 196.0 : 148.0;
  final double artSize = isTVMode ? 176.0 : 132.0;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Row(
          children: [
            Text(
              sectionTitle,
              style: TextStyle(
                color: Colors.white,
                fontSize: isTVMode ? 21 : 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                color: Colors.white54, size: 22),
          ],
        ),
      ),
      if (items.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: kCardDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: const Text(
            'A carregar catálogo do Deezer...',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        )
      else
        SizedBox(
          height: artSize + 62,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Container(
                width: cardWidth,
                margin: const EdgeInsets.only(right: 16),
                child: Column(
                  crossAxisAlignment: isCircleItems
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: artSize,
                      height: artSize,
                      child: _TVFocusableCard(
                        borderRadius: isCircleItems ? artSize / 2 : 16,
                        onTap: () => onSelectItem(item),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                              isCircleItems ? artSize / 2 : 15),
                          child: Image.network(
                            item.coverUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: const Color(0xFF1E1B29),
                                child: const Icon(Icons.music_note_rounded,
                                    color: kPinkSoft, size: 36),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign:
                          isCircleItems ? TextAlign.center : TextAlign.start,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.subtitle.isNotEmpty)
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign:
                            isCircleItems ? TextAlign.center : TextAlign.start,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
    ],
  );
}

Widget buildFeaturedShortsHeroRow({
  required String sectionTitle,
  required List<KMTrack> items,
  required KMTrack? currentTrack,
  required String emptyMessage,
  required bool isTVMode,
  required void Function(int index) onSelectIndex,
}) {
  final cardWidth = isTVMode ? 216.0 : 158.0;
  final cardHeight = isTVMode ? 276.0 : 218.0;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Row(
          children: [
            Text(
              sectionTitle,
              style: TextStyle(
                color: Colors.white,
                fontSize: isTVMode ? 22 : 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                color: Colors.white54, size: 22),
          ],
        ),
      ),
      if (items.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: kCardDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Text(
            emptyMessage,
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        )
      else
        SizedBox(
          height: cardHeight + 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final isPlaying = currentTrack == item;
              return Container(
                width: cardWidth,
                margin: const EdgeInsets.only(right: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: cardHeight,
                      width: cardWidth,
                      child: _TVFocusableCard(
                        borderRadius: 18,
                        isSelected: isPlaying,
                        onTap: () => onSelectIndex(index),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(17),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                item.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Color(0xFF3A1335),
                                          Color(0xFF14131A),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withOpacity(0.84),
                                    ],
                                    stops: const [0.45, 1.0],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 10,
                                right: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.68),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isPlaying
                                          ? kPinkPrimary
                                          : Colors.white24,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isPlaying
                                            ? Icons.equalizer_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 14,
                                        color: isPlaying
                                            ? kPinkPrimary
                                            : Colors.white,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        isPlaying ? 'A tocar' : 'Short',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 12,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        height: 1.15,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      item.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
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
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
    ],
  );
}

Widget buildTopMostListenedSection({
  required List<KMTrack> tracks,
  required KMTrack? currentTrack,
  required bool isTVMode,
  required void Function(int index) onSelectTrack,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Top Mais Ouvidas',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isTVMode ? 22 : 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${tracks.length} músicas em destaque',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          if (tracks.isNotEmpty)
            _TVFocusableCard(
              borderRadius: 24,
              onTap: () => onSelectTrack(0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: kPinkPrimary,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 18),
                    SizedBox(width: 6),
                    Text(
                      'Tocar tudo',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      if (tracks.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: kCardDark,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white10),
          ),
          child: const Text(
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
            final isPlaying = currentTrack == track;
            return Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              child: _TVFocusableCard(
                borderRadius: 14,
                isSelected: isPlaying,
                onTap: () => onSelectTrack(index),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isPlaying ? const Color(0xFF241420) : kCardDark,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: isPlaying ? kPinkPrimary : Colors.white38,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          track.coverUrl,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: 52,
                              height: 52,
                              color: Colors.white12,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isPlaying ? kPinkSoft : Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        isPlaying
                            ? Icons.equalizer_rounded
                            : Icons.play_circle_fill_rounded,
                        size: 28,
                        color: isPlaying ? kPinkPrimary : kPinkSoft,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
    ],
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
  List<KMCollectionItem> _featuredPlaylists = [];
  List<KMCollectionItem> _featuredArtists = [];
  List<KMCollectionItem> _featuredAlbums = [];
  List<KMTrack> _topMostListened = [];
  List<KMTrack> _searchResults = [];

  List<KMTrack> _currentActiveList = [];
  int _currentTrackIndex = -1;
  String _activeCollectionTitle = '';

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isLoadingPlayer = false;
  bool _isDraggingTimeline = false;
  bool _isShortExpanded = false;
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
      final recentList = await _loadChannelShorts(popularOrder: false);
      final popularList = await _loadChannelShorts(popularOrder: true);
      final chartBundle = await _loadDeezerChartBundle();

      if (mounted) {
        setState(() {
          _recentShorts = recentList;
          _popularShorts = popularList;
          _featuredPlaylists = chartBundle.playlists;
          _featuredArtists = chartBundle.artists;
          _featuredAlbums = chartBundle.albums;
          _topMostListened = chartBundle.topTracks;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<_DeezerChartBundle> _loadDeezerChartBundle() async {
    final List<KMCollectionItem> playlists = [];
    final List<KMCollectionItem> artists = [];
    final List<KMCollectionItem> albums = [];
    List<KMTrack> topTracks = [];

    try {
      final res =
          await http.get(Uri.parse('https://api.deezer.com/chart?limit=20'));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);

        final rawTracks = decoded['tracks']?['data'];
        if (rawTracks is List) {
          topTracks = _parseDeezerTracks(rawTracks, 'Top Mais Ouvidas');
        }

        final rawPlaylists = decoded['playlists']?['data'];
        if (rawPlaylists is List) {
          for (final item in rawPlaylists) {
            final title = (item['title'] ?? '').toString().trim();
            if (title.isEmpty) continue;
            playlists.add(
              KMCollectionItem(
                id: (item['id'] ?? '').toString(),
                title: title,
                subtitle: (item['user']?['name'] ?? 'Deezer').toString(),
                coverUrl: (item['picture_medium'] ??
                        item['picture_big'] ??
                        item['picture'] ??
                        '')
                    .toString(),
                type: KMCollectionType.playlist,
                tracklistUrl: item['tracklist']?.toString(),
              ),
            );
          }
        }

        final rawArtists = decoded['artists']?['data'];
        if (rawArtists is List) {
          for (final item in rawArtists) {
            final name = (item['name'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            artists.add(
              KMCollectionItem(
                id: (item['id'] ?? '').toString(),
                title: name,
                subtitle: 'Artista',
                coverUrl: (item['picture_medium'] ??
                        item['picture_big'] ??
                        item['picture'] ??
                        '')
                    .toString(),
                type: KMCollectionType.artist,
                tracklistUrl: item['tracklist']?.toString(),
              ),
            );
          }
        }

        final rawAlbums = decoded['albums']?['data'];
        if (rawAlbums is List) {
          for (final item in rawAlbums) {
            final title = (item['title'] ?? '').toString().trim();
            if (title.isEmpty) continue;
            albums.add(
              KMCollectionItem(
                id: (item['id'] ?? '').toString(),
                title: title,
                subtitle: (item['artist']?['name'] ?? 'Álbum').toString().trim(),
                coverUrl: (item['cover_medium'] ??
                        item['cover_big'] ??
                        item['cover'] ??
                        '')
                    .toString(),
                type: KMCollectionType.album,
                tracklistUrl: item['tracklist']?.toString(),
              ),
            );
          }
        }
      }
    } catch (_) {}

    return _DeezerChartBundle(
      playlists: playlists,
      artists: artists,
      albums: albums,
      topTracks: topTracks,
    );
  }

  Future<void> _onSelectDeezerCollection(KMCollectionItem item) async {
    List<KMTrack> tracks = [];
    try {
      String endpoint = '';
      if (item.tracklistUrl != null && item.tracklistUrl!.isNotEmpty) {
        endpoint = item.tracklistUrl!;
      } else if (item.type == KMCollectionType.playlist) {
        endpoint = 'https://api.deezer.com/playlist/${item.id}/tracks?limit=25';
      } else if (item.type == KMCollectionType.artist) {
        endpoint = 'https://api.deezer.com/artist/${item.id}/top?limit=25';
      } else if (item.type == KMCollectionType.album) {
        endpoint = 'https://api.deezer.com/album/${item.id}/tracks?limit=25';
      }

      if (endpoint.isNotEmpty) {
        final res = await http.get(Uri.parse(endpoint));
        if (res.statusCode == 200) {
          final decoded = json.decode(res.body);
          final rawData = decoded['data'];
          if (rawData is List) {
            for (final raw in rawData) {
              final title = (raw['title'] ?? '').toString().trim();
              if (title.isEmpty) continue;
              final artist = (raw['artist']?['name'] ??
                      (item.type == KMCollectionType.artist
                          ? item.title
                          : item.subtitle))
                  .toString()
                  .trim();
              final cover = (raw['album']?['cover_medium'] ??
                      raw['album']?['cover_big'] ??
                      item.coverUrl)
                  .toString();
              tracks.add(
                KMTrack(
                  title: title,
                  artist: artist,
                  coverUrl: cover,
                  isShort: false,
                  category: item.title,
                ),
              );
            }
          }
        }
      }
    } catch (_) {}

    if (tracks.isEmpty) {
      tracks = [
        KMTrack(
          title: item.title,
          artist: item.subtitle,
          coverUrl: item.coverUrl,
          isShort: false,
          category: item.title,
        ),
      ];
    }

    await _playTrackAtIndex(tracks, 0, listTitle: item.title);
  }

  Future<List<KMTrack>> _loadChannelShorts({required bool popularOrder}) async {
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
                'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet,contentDetails&playlistId=$uploadsPlaylistId&maxResults=35&key=$apiKey',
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
                      'title': (snip['title'] ?? '').toString().trim(),
                      'thumb': (snip['thumbnails']?['high']?['url'] ??
                              snip['thumbnails']?['medium']?['url'] ??
                              'https://i.ytimg.com/vi/$vidId/hqdefault.jpg')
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
                        final rawTitle = (meta['title'] ?? '').toString().trim();
                        shorts.add(
                          KMTrack(
                            title:
                                rawTitle.isNotEmpty ? rawTitle : 'Short ($id)',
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
      if (popularOrder) {
        shorts.sort((a, b) => b.viewCount.compareTo(a.viewCount));
      }
      return shorts;
    }

    try {
      final channel = await _yt.channels.getByHandle('@kmmusichits');
      var count = 0;
      await for (final video in _yt.channels.getUploads(channel.id)) {
        final dur = video.duration;
        if (dur == null || dur.inSeconds <= 180) {
          final cleanTitle = video.title.trim();
          shorts.add(
            KMTrack(
              title: cleanTitle.isNotEmpty ? cleanTitle : video.id.value,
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

    if (shorts.isNotEmpty) {
      if (popularOrder) {
        shorts.sort((a, b) => b.viewCount.compareTo(a.viewCount));
      }
      return shorts;
    }

    return _scrapeChannelShortsHtml(popularOrder: popularOrder);
  }

  Future<List<KMTrack>> _scrapeChannelShortsHtml(
      {required bool popularOrder}) async {
    final List<KMTrack> results = [];
    final Set<String> seenIds = {};
    final urls = popularOrder
        ? [
            'https://www.youtube.com/@kmmusichits/shorts?view=0&sort=p',
            'https://www.youtube.com/@kmmusichits/shorts',
          ]
        : [
            'https://www.youtube.com/@kmmusichits/shorts',
            'https://www.youtube.com/@kmmusichits',
          ];

    for (final url in urls) {
      try {
        final res = await http.get(
          Uri.parse(url),
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
            'Accept-Language': 'pt-PT,pt;q=0.9,en;q=0.8',
          },
        );
        if (res.statusCode == 200 && res.body.isNotEmpty) {
          final body = res.body;
          final Map<String, String> titlesById = _extractTitlesByVideoId(body);

          final shortMatches =
              RegExp(r'/shorts/([A-Za-z0-9_-]{11})').allMatches(body);
          for (final m in shortMatches) {
            final id = m.group(1) ?? '';
            if (id.length == 11 && seenIds.add(id)) {
              final extractedTitle = titlesById[id] ?? '';
              results.add(
                KMTrack(
                  title: extractedTitle.isNotEmpty ? extractedTitle : id,
                  artist: 'Kabana Master Music',
                  coverUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
                  isShort: true,
                  category: 'Shorts',
                  viewCount: 1000 - results.length,
                  youtubeVideoId: id,
                ),
              );
              if (results.length >= 25) break;
            }
          }

          if (results.isEmpty) {
            final vidMatches =
                RegExp(r'"videoId"\s*:\s*"([A-Za-z0-9_-]{11})"')
                    .allMatches(body);
            for (final m in vidMatches) {
              final id = m.group(1) ?? '';
              if (id.length == 11 && seenIds.add(id)) {
                final extractedTitle = titlesById[id] ?? '';
                results.add(
                  KMTrack(
                    title: extractedTitle.isNotEmpty ? extractedTitle : id,
                    artist: 'Kabana Master Music',
                    coverUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
                    isShort: true,
                    category: 'Shorts',
                    viewCount: 1000 - results.length,
                    youtubeVideoId: id,
                  ),
                );
                if (results.length >= 20) break;
              }
            }
          }
        }
      } catch (_) {}
      if (results.isNotEmpty) break;
    }

    for (var i = 0; i < results.length; i++) {
      final track = results[i];
      final id = track.youtubeVideoId;
      if (id != null &&
          id.isNotEmpty &&
          (track.title == id || track.title.isEmpty)) {
        final fetched = await _fetchSingleVideoTitle(id);
        if (fetched != null && fetched.isNotEmpty) {
          results[i] = KMTrack(
            title: fetched,
            artist: track.artist,
            coverUrl: track.coverUrl,
            isShort: true,
            category: track.category,
            viewCount: track.viewCount,
            youtubeVideoId: id,
          );
        }
      }
    }

    return results;
  }

  Map<String, String> _extractTitlesByVideoId(String html) {
    final Map<String, String> map = {};

    final patternA = RegExp(
      r'"videoId"\s*:\s*"([A-Za-z0-9_-]{11})"[\s\S]{0,600}?"title"\s*:\s*\{\s*"runs"\s*:\s*\[\s*\{\s*"text"\s*:\s*"([^"]+)"',
    );
    for (final m in patternA.allMatches(html)) {
      final id = m.group(1) ?? '';
      final rawTitle = _unescapeYtText(m.group(2) ?? '');
      if (id.length == 11 && rawTitle.isNotEmpty && !map.containsKey(id)) {
        map[id] = rawTitle;
      }
    }

    final patternB = RegExp(
      r'"videoId"\s*:\s*"([A-Za-z0-9_-]{11})"[\s\S]{0,600}?"title"\s*:\s*\{\s*"simpleText"\s*:\s*"([^"]+)"',
    );
    for (final m in patternB.allMatches(html)) {
      final id = m.group(1) ?? '';
      final rawTitle = _unescapeYtText(m.group(2) ?? '');
      if (id.length == 11 && rawTitle.isNotEmpty && !map.containsKey(id)) {
        map[id] = rawTitle;
      }
    }

    final patternC = RegExp(
      r'"headline"\s*:\s*"([^"]+)"[\s\S]{0,400}?"videoId"\s*:\s*"([A-Za-z0-9_-]{11})"',
    );
    for (final m in patternC.allMatches(html)) {
      final rawTitle = _unescapeYtText(m.group(1) ?? '');
      final id = m.group(2) ?? '';
      if (id.length == 11 && rawTitle.isNotEmpty && !map.containsKey(id)) {
        map[id] = rawTitle;
      }
    }

    return map;
  }

  String _unescapeYtText(String input) {
    return input
        .replaceAll(r'\u0026', '&')
        .replaceAll(r'\u003c', '<')
        .replaceAll(r'\u003e', '>')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/')
        .trim();
  }

  Future<String?> _fetchSingleVideoTitle(String videoId) async {
    try {
      final uri = Uri.parse(
        'https://www.youtube.com/oembed?url=https://www.youtube.com/shorts/$videoId&format=json',
      );
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final title = (decoded['title'] ?? '').toString().trim();
        if (title.isNotEmpty) return title;
      }
    } catch (_) {}
    return null;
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

  Future<void> _playTrackAtIndex(
    List<KMTrack> trackList,
    int index, {
    String? listTitle,
  }) async {
    if (index < 0 || index >= trackList.length) return;
    final track = trackList[index];
    setState(() {
      _currentActiveList = trackList;
      _currentTrackIndex = index;
      _currentTrack = track;
      if (listTitle != null && listTitle.isNotEmpty) {
        _activeCollectionTitle = listTitle;
      } else if (_activeCollectionTitle.isEmpty) {
        _activeCollectionTitle = track.category;
      }
      _isLoadingPlayer = true;
      _isDraggingTimeline = false;
      _isShortExpanded = false;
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
    await ctrl.seekTo(Duration(milliseconds: ms.round()));
    if (mounted) {
      setState(() => _isDraggingTimeline = false);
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
        _activeCollectionTitle = '';
        _isLoadingPlayer = false;
        _isDraggingTimeline = false;
        _isShortExpanded = false;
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

  Widget _buildTopPlayerAndQueueView({
    required BuildContext context,
    required bool isTVMode,
    required bool hasInitializedVideo,
    required int durationMs,
    required double sliderMax,
    required double sliderValue,
    required double playerHeight,
    required double currentAspectRatio,
  }) {
    final track = _currentTrack!;
    final bool showExpandButton = track.isShort;
    final double effectivePlayerHeight =
        (track.isShort && _isShortExpanded)
            ? (MediaQuery.of(context).size.height * 0.56)
                .clamp(280.0, 560.0)
            : playerHeight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _TVFocusableCard(
                borderRadius: 20,
                onTap: _closePlayer,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: kCardDark,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back_rounded,
                          color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Voltar',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  _activeCollectionTitle.isNotEmpty
                      ? _activeCollectionTitle
                      : track.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (showExpandButton)
                _TVFocusableCard(
                  borderRadius: 20,
                  onTap: () =>
                      setState(() => _isShortExpanded = !_isShortExpanded),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _isShortExpanded
                          ? kPinkPrimary.withOpacity(0.28)
                          : kCardDark,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isShortExpanded
                              ? Icons.close_fullscreen_rounded
                              : Icons.open_in_full_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isShortExpanded ? 'Reduzir' : 'Expandir',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kCardDark,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kPinkPrimary.withOpacity(0.35)),
            ),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: effectivePlayerHeight,
                  child: Center(
                    child: _isLoadingPlayer || !hasInitializedVideo
                        ? const CircularProgressIndicator(color: kPinkPrimary)
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: AspectRatio(
                              aspectRatio: currentAspectRatio,
                              child: VideoPlayer(_controller!),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        track.coverUrl,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 44,
                            height: 44,
                            color: Colors.white12,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Anterior',
                      icon: const Icon(Icons.skip_previous_rounded,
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
                        hasInitializedVideo && _controller!.value.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        color: kPinkPrimary,
                        size: 34,
                      ),
                      onPressed: hasInitializedVideo ? _togglePlayPause : null,
                    ),
                    IconButton(
                      tooltip: 'Próximo',
                      icon: const Icon(Icons.skip_next_rounded,
                          color: Colors.white),
                      onPressed:
                          _currentTrackIndex < _currentActiveList.length - 1
                              ? _playNextTrack
                              : null,
                    ),
                  ],
                ),
                if (hasInitializedVideo && durationMs > 0) ...[
                  const SizedBox(height: 4),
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
                            inactiveTrackColor: Colors.white24,
                            thumbColor: Colors.white,
                            overlayColor: kPinkPrimary.withOpacity(0.25),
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
                        _formatDuration(Duration(milliseconds: durationMs)),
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
          const SizedBox(height: 16),
          Text(
            'Músicas (${_currentActiveList.length})',
            style: TextStyle(
              color: Colors.white,
              fontSize: isTVMode ? 19 : 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              itemCount: _currentActiveList.length,
              itemBuilder: (context, index) {
                final item = _currentActiveList[index];
                final isPlaying = index == _currentTrackIndex;
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  child: _TVFocusableCard(
                    borderRadius: 14,
                    isSelected: isPlaying,
                    onTap: () => _playTrackAtIndex(_currentActiveList, index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isPlaying ? const Color(0xFF241420) : kCardDark,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 26,
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                color:
                                    isPlaying ? kPinkPrimary : Colors.white38,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              item.coverUrl,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  width: 48,
                                  height: 48,
                                  color: Colors.white12,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isPlaying ? kPinkSoft : Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  item.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            isPlaying
                                ? Icons.equalizer_rounded
                                : Icons.play_circle_fill_rounded,
                            size: 26,
                            color: isPlaying ? kPinkPrimary : kPinkSoft,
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

  @override
  Widget build(BuildContext context) {
    final bool isTVMode = MediaQuery.of(context).size.width > 700;
    final bool isShortPlayer = _currentTrack?.isShort ?? false;
    final double currentAspectRatio = isShortPlayer ? (9 / 16) : (16 / 9);
    final double playerHeight = isTVMode
        ? (isShortPlayer ? 320.0 : 250.0)
        : (isShortPlayer ? 230.0 : 185.0);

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
              Padding(
                padding: EdgeInsets.fromLTRB(
                    24, isTVMode ? 18 : 14, 24, isTVMode ? 10 : 12),
                child: isTVMode
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'KM',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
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
                          ),
                          buildTVTopCapsuleNav(
                            selectedTab: _selectedTab,
                            onSelectTab: (tab) =>
                                setState(() => _selectedTab = tab),
                            onSubscribe: _openSubscribeLink,
                          ),
                        ],
                      )
                    : Row(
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
                          const Spacer(),
                          ElevatedButton.icon(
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
                        ],
                      ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: kPinkPrimary))
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1280),
                          child: _currentTrack != null
                              ? _buildTopPlayerAndQueueView(
                                  context: context,
                                  isTVMode: isTVMode,
                                  hasInitializedVideo: hasInitializedVideo,
                                  durationMs: durationMs,
                                  sliderMax: sliderMax,
                                  sliderValue: sliderValue,
                                  playerHeight: playerHeight,
                                  currentAspectRatio: currentAspectRatio,
                                )
                              : SingleChildScrollView(
                                  physics: const BouncingScrollPhysics(),
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 12, 24, 28),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_selectedTab == 0) ...[
                                        buildFeaturedShortsHeroRow(
                                          sectionTitle: 'Shorts Mais Recentes',
                                          items: _recentShorts,
                                          currentTrack: _currentTrack,
                                          emptyMessage:
                                              'Sem Shorts recentes encontrados.',
                                          isTVMode: isTVMode,
                                          onSelectIndex: (idx) =>
                                              _playTrackAtIndex(
                                                  _recentShorts, idx,
                                                  listTitle:
                                                      'Shorts Mais Recentes'),
                                        ),
                                        const SizedBox(height: 26),
                                        buildFeaturedShortsHeroRow(
                                          sectionTitle: 'Shorts Mais Populares',
                                          items: _popularShorts,
                                          currentTrack: _currentTrack,
                                          emptyMessage:
                                              'Sem Shorts populares carregados do canal.',
                                          isTVMode: isTVMode,
                                          onSelectIndex: (idx) =>
                                              _playTrackAtIndex(
                                                  _popularShorts, idx,
                                                  listTitle:
                                                      'Shorts Mais Populares'),
                                        ),
                                      ],
                                      if (_selectedTab == 1) ...[
                                        buildSpotifyShelfRow(
                                          sectionTitle: 'Playlists em Destaque',
                                          items: _featuredPlaylists,
                                          isTVMode: isTVMode,
                                          isCircleItems: false,
                                          onSelectItem:
                                              _onSelectDeezerCollection,
                                        ),
                                        const SizedBox(height: 24),
                                        buildSpotifyShelfRow(
                                          sectionTitle: 'Artistas Populares',
                                          items: _featuredArtists,
                                          isTVMode: isTVMode,
                                          isCircleItems: true,
                                          onSelectItem:
                                              _onSelectDeezerCollection,
                                        ),
                                        const SizedBox(height: 24),
                                        buildSpotifyShelfRow(
                                          sectionTitle: 'Álbuns em Destaque',
                                          items: _featuredAlbums,
                                          isTVMode: isTVMode,
                                          isCircleItems: false,
                                          onSelectItem:
                                              _onSelectDeezerCollection,
                                        ),
                                        const SizedBox(height: 26),
                                        buildTopMostListenedSection(
                                          tracks: _topMostListened,
                                          currentTrack: _currentTrack,
                                          isTVMode: isTVMode,
                                          onSelectTrack: (idx) =>
                                              _playTrackAtIndex(
                                                  _topMostListened, idx,
                                                  listTitle: 'Top Mais Ouvidas'),
                                        ),
                                      ],
                                      if (_selectedTab == 2) ...[
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(20),
                                          decoration: BoxDecoration(
                                            color: kCardDark,
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            border: Border.all(
                                                color: kPinkPrimary
                                                    .withOpacity(0.18)),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              SizedBox(
                                                width: isTVMode
                                                    ? 520
                                                    : double.infinity,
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
                                                    fillColor:
                                                        const Color(0xFF1F1C29),
                                                    focusedBorder:
                                                        OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              30),
                                                      borderSide:
                                                          const BorderSide(
                                                              color:
                                                                  kPinkPrimary),
                                                    ),
                                                    enabledBorder:
                                                        OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              30),
                                                      borderSide: BorderSide(
                                                          color: kPinkPrimary
                                                              .withOpacity(
                                                                  0.25)),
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
                                                  itemCount:
                                                      _searchResults.length,
                                                  itemBuilder: (context, index) {
                                                    final item =
                                                        _searchResults[index];
                                                    final isPlaying =
                                                        _currentTrack == item;
                                                    return Container(
                                                      margin: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 5),
                                                      child: _TVFocusableCard(
                                                        borderRadius: 12,
                                                        isSelected: isPlaying,
                                                        onTap: () =>
                                                            _playTrackAtIndex(
                                                                _searchResults,
                                                                index,
                                                                listTitle:
                                                                    'Pesquisa'),
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      12,
                                                                  vertical: 8),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: isPlaying
                                                                ? const Color(
                                                                    0xFF241420)
                                                                : const Color(
                                                                    0xFF1A1822),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        11),
                                                          ),
                                                          child: Row(
                                                            children: [
                                                              ClipRRect(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            8),
                                                                child: Image
                                                                    .network(
                                                                  item.coverUrl,
                                                                  width: 50,
                                                                  height: 50,
                                                                  fit: BoxFit
                                                                      .cover,
                                                                  errorBuilder:
                                                                      (context,
                                                                          error,
                                                                          stackTrace) {
                                                                    return Container(
                                                                        width:
                                                                            50,
                                                                        height:
                                                                            50,
                                                                        color: Colors
                                                                            .white10);
                                                                  },
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  width: 12),
                                                              Expanded(
                                                                child: Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: [
                                                                    Text(
                                                                      item.title,
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          const TextStyle(
                                                                        color: Colors
                                                                            .white,
                                                                        fontWeight:
                                                                            FontWeight.bold,
                                                                        fontSize:
                                                                            14,
                                                                      ),
                                                                    ),
                                                                    Text(
                                                                      item.artist,
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          const TextStyle(
                                                                        color: Colors
                                                                            .white54,
                                                                        fontSize:
                                                                            12,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                              Icon(
                                                                isPlaying
                                                                    ? Icons
                                                                        .equalizer
                                                                    : Icons
                                                                        .play_circle_fill,
                                                                size: 26,
                                                                color: isPlaying
                                                                    ? kPinkPrimary
                                                                    : kPinkSoft,
                                                              ),
                                                            ],
                                                          ),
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
