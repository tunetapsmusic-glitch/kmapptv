import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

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
        scaffoldBackgroundColor: const Color(0xFF121212),
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: Color(0xFF1DB954),
          surface: Color(0xFF181818),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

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

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _channelHandle = '@kmmusichits';
  static const String _subscribeUrl =
      'https://www.youtube.com/@kmmusichits?sub_confirmation=1';

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<KMTrack> _recentShorts = [];
  List<KMTrack> _popularShorts = [];
  Map<String, List<KMTrack>> _deezerPlaylists = {};
  List<KMTrack> _searchResults = [];

  List<KMTrack> _currentActiveList = [];
  int _currentTrackIndex = -1;

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isLoadingPlayer = false;
  int _selectedTab = 0; // 0: Início, 1: Charts, 2: Pesquisa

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

      final playlistsMap = await _loadDeezerPlaylists();

      if (mounted) {
        setState(() {
          _recentShorts = recentList;
          _popularShorts = popularList;
          _deezerPlaylists = playlistsMap;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<List<KMTrack>> _loadChannelShorts() async {
    final List<KMTrack> results = [];
    final Set<String> seenIds = {};

    try {
      final channel = await _yt.channels.getByHandle(_channelHandle);
      final uploads = _yt.channels.getUploads(channel.id);
      await for (final video in uploads.take(24)) {
        if (video.duration == null || video.duration!.inSeconds <= 180) {
          if (seenIds.add(video.id.value)) {
            results.add(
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
          }
        }
      }
    } catch (_) {}

    if (results.isEmpty) {
      final fallbackQueries = [
        '$_channelHandle short',
        'Kabana Master Music short',
        '$_channelHandle',
      ];
      for (final query in fallbackQueries) {
        try {
          final searchList = await _yt.search.search(query);
          for (final video in searchList.take(12)) {
            if (video.duration == null || video.duration!.inSeconds <= 180) {
              if (seenIds.add(video.id.value)) {
                results.add(
                  KMTrack(
                    title: video.title,
                    artist: 'Kabana Master Music',
                    coverUrl: video.thumbnails.highResUrl,
                    isShort: true,
                    category: 'Shorts',
                    viewCount: video.engagement.viewCount,
                    youtubeVideoId: video.id.value,
                  ),
                );
              }
            }
          }
          if (results.length >= 6) break;
        } catch (_) {}
      }
    }

    return results;
  }

  Future>> _loadDeezerPlaylists() async {
    final Map<String, List<KMTrack>> playlists = {};

    try {
      final chartRes =
          await http.get(Uri.parse('https://api.deezer.com/chart'));
      if (chartRes.statusCode == 200) {
        final data = json.decode(chartRes.body);
        final topTracks = _parseDeezerTracks(
          data['tracks']?['data'] as List<dynamic>? ?? [],
          'Top 50 Global',
        );
        if (topTracks.isNotEmpty) {
          playlists['Top 50 Global'] = topTracks;
        }
      }
    } catch (_) {}

    final extraEndpoints = <String, String>{
      'As Mais Tocadas': 'https://api.deezer.com/chart/0/tracks?limit=15',
      'Pop Hits': 'https://api.deezer.com/search?q=pop&limit=15',
      'Dance & Electronic': 'https://api.deezer.com/search?q=dance&limit=15',
      'Hip-Hop & Rap': 'https://api.deezer.com/search?q=hip+hop&limit=15',
      'Throwbacks & Classics':
          'https://api.deezer.com/search?q=80s+90s+hits&limit=15',
    };

    for (final entry in extraEndpoints.entries) {
      try {
        final res = await http.get(Uri.parse(entry.value));
        if (res.statusCode == 200) {
          final decoded = json.decode(res.body);
          final parsed = _parseDeezerTracks(
            decoded['data'] as List<dynamic>? ?? [],
            entry.key,
          );
          if (parsed.isNotEmpty) {
            playlists[entry.key] = parsed;
          }
        }
      } catch (_) {}
    }

    return playlists;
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
        searchList = _parseDeezerTracks(
          decoded['data'] as List<dynamic>? ?? [],
          'Pesquisa',
        );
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

  Future<void> _playTrackAtIndex(List<KMTrack> trackList, int index) async {
    if (index < 0 || index >= trackList.length) return;

    final track = trackList[index];
    setState(() {
      _currentActiveList = trackList;
      _currentTrackIndex = index;
      _currentTrack = track;
      _isLoadingPlayer = true;
    });

    await _controller?.dispose();
    _controller = null;

    try {
      String? videoId = track.youtubeVideoId;

      if (videoId == null || videoId.isEmpty) {
        final query = track.isShort
            ? '${track.title} ${track.artist} short'
            : '${track.title} ${track.artist} official video';
        final results = await _yt.search.search(query);
        if (results.isNotEmpty) {
          videoId = results.first.id.value;
          track.youtubeVideoId = videoId;
        }
      }

      if (videoId != null && videoId.isNotEmpty) {
        final manifest = await _yt.videos.streamsClient.getManifest(videoId);
        final streamUrl = manifest.muxed.withHighestBitrate().url.toString();

        _controller = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        await _controller!.initialize();
        await _controller!.play();
        await _controller!.setLooping(track.isShort);
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoadingPlayer = false);
    }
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
      });
    }
  }

  Future<void> _openSubscribeLink() async {
    final Uri url = Uri.parse(_subscribeUrl);
    await launchUrl(url, mode: LaunchMode.externalApplication);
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
        ? (isShortPlayer ? 360.0 : 280.0)
        : (isShortPlayer ? 300.0 : 200.0);

    return Scaffold(
      body: Container(
        color: const Color(0xFF121212),
        child: SafeArea(
          child: Column(
            children: [
              // --- TOPO COM MARGEM SEGURA E BOTÃO SUBSCREVER BEM POSICIONADO ---
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                color: Colors.black,
                child: Row(
                  children: [
                    const Text(
                      'KM',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.5,
                      ),
                    ),
                    const SizedBox(width: 24),
                    _navButton('Início', 0),
                    _navButton('Charts', 1),
                    _navButton('Pesquisa', 2),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Focus(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF282828),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: const BorderSide(
                                  color: Colors.white24, width: 1),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                          ),
                          onPressed: _openSubscribeLink,
                          icon: const Icon(Icons.notifications_active_outlined,
                              size: 16, color: Colors.white),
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

              // --- LEITOR COM ANTERIOR / PRÓXIMO ---
              if (_currentTrack != null)
                Container(
                  width: double.infinity,
                  color: const Color(0xFF181818),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 6),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: AspectRatio(
                                aspectRatio: 1 / 1,
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Image.network(
                                    _currentTrack!.coverUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        Container(color: Colors.white10),
                                  ),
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
                            IconButton(
                              icon: const Icon(Icons.skip_previous,
                                  color: Colors.white),
                              onPressed: _currentTrackIndex > 0
                                  ? _playPreviousTrack
                                  : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.skip_next,
                                  color: Colors.white),
                              onPressed: _currentTrackIndex <
                                      _currentActiveList.length - 1
                                  ? _playNextTrack
                                  : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.close,
                                  color: Colors.white70, size: 20),
                              onPressed: _closePlayer,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: playerHeight,
                        child: Center(
                          child: _isLoadingPlayer ||
                                  _controller == null ||
                                  !_controller!.value.isInitialized
                              ? const CircularProgressIndicator(
                                  color: Colors.white)
                              : AspectRatio(
                                  aspectRatio: currentAspectRatio,
                                  child: VideoPlayer(_controller!),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                ),

              // --- CONTEÚDO CENTRADO ---
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white))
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
                                // ABA 0: INÍCIO (SHORTS DO CANAL)
                                if (_selectedTab == 0) ...[
                                  _buildShortsCarousel(
                                      'Shorts Mais Recentes', _recentShorts),
                                  const SizedBox(height: 28),
                                  _buildShortsCarousel(
                                      'Shorts Mais Populares', _popularShorts),
                                ],

                                // ABA 1: CHARTS (CAPAS QUADRADAS 1:1 TIPO DEEZER)
                                if (_selectedTab == 1) ...[
                                  ..._deezerPlaylists.entries.map((entry) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        _buildSquareChartCarousel(
                                            entry.key, entry.value),
                                        const SizedBox(height: 26),
                                      ],
                                    );
                                  }).toList(),
                                ],

                                // ABA 2: PESQUISA (CAPAS QUADRADAS 1:1 TIPO DEEZER)
                                if (_selectedTab == 2) ...[
                                  SizedBox(
                                    width: isTVMode ? 520 : double.infinity,
                                    child: TextField(
                                      controller: _searchController,
                                      style:
                                          const TextStyle(color: Colors.white),
                                      onChanged: _onSearchChanged,
                                      decoration: InputDecoration(
                                        hintText: 'Pesquisar música ou artista',
                                        hintStyle: const TextStyle(
                                            color: Colors.white38),
                                        prefixIcon: const Icon(Icons.search,
                                            color: Colors.white70),
                                        filled: true,
                                        fillColor: const Color(0xFF282828),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(30),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  if (_isSearching)
                                    const Center(
                                      child: Padding(
                                        padding: EdgeInsets.all(20),
                                        child: CircularProgressIndicator(
                                            color: Colors.white),
                                      ),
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
                                            margin: const EdgeInsets.symmetric(
                                                vertical: 5),
                                            decoration: BoxDecoration(
                                              color: isPlaying
                                                  ? const Color(0xFF282828)
                                                  : const Color(0xFF181818),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: isPlaying
                                                    ? const Color(0xFF1DB954)
                                                    : Colors.white12,
                                              ),
                                            ),
                                            child: ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 6),
                                              leading: SizedBox(
                                                width: 56,
                                                height: 56,
                                                child: AspectRatio(
                                                  aspectRatio: 1 / 1,
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    child: Image.network(
                                                      item.coverUrl,
                                                      fit: BoxFit.cover,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              Container(
                                                                  color: Colors
                                                                      .white10),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              title: Text(
                                                item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              subtitle: Text(
                                                item.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              trailing: Icon(
                                                isPlaying
                                                    ? Icons.equalizer
                                                    : Icons.play_circle_outline,
                                                color: isPlaying
                                                    ? const Color(0xFF1DB954)
                                                    : Colors.white70,
                                              ),
                                              onTap: () => _playTrackAtIndex(
                                                  _searchResults, index),
                                            ),
                                          ),
                                        );
                                      },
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

  Widget _buildShortsCarousel(String sectionTitle, List<KMTrack> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          sectionTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'A carregar Shorts do canal...',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          )
        else
          SizedBox(
            height: 225,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final isPlaying = _currentTrack == item;
                return Focus(
                  child: Container(
                    width: 118,
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    child: GestureDetector(
                      onTap: () => _playTrackAtIndex(items, index),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: 9 / 16,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isPlaying
                                      ? const Color(0xFF1DB954)
                                      : Colors.white24,
                                  width: isPlaying ? 2 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Image.network(
                                  item.coverUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      Container(color: Colors.white12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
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
    );
  }

  Widget _buildSquareChartCarousel(String playlistTitle, List<KMTrack> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          playlistTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 205,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final isPlaying = _currentTrack == item;
              return Focus(
                child: Container(
                  width: 150,
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(
                    color: isPlaying
                        ? const Color(0xFF282828)
                        : const Color(0xFF181818),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isPlaying
                          ? const Color(0xFF1DB954)
                          : Colors.white12,
                      width: isPlaying ? 1.5 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _playTrackAtIndex(items, index),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                          child: AspectRatio(
                            aspectRatio: 1 / 1,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                item.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: Colors.white10),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
                          child: Text(
                            item.title,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: Text(
                            item.artist,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                            ),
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
    );
  }

  Widget _navButton(String label, int index) {
    final bool isSelected = _selectedTab == index;
    return Focus(
      child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        onPressed: () => setState(() => _selectedTab = index),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white38,
            fontSize: 15,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
