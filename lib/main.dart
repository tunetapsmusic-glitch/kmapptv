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
        scaffoldBackgroundColor: const Color(0xFF121212), // Preto Spotify
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: Color(0xFF1DB954), // Accent Verde Spotify discreto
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
    this.category = 'KM',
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
      // 1. Shorts do canal @kmmusichits
      List<KMTrack> channelShorts = [];
      try {
        final channel = await _yt.channels.getByHandle(_channelHandle);
        final uploads = _yt.channels.getUploads(channel.id);

        await for (final video in uploads.take(24)) {
          if (video.duration == null || video.duration!.inSeconds <= 180) {
            channelShorts.add(
              KMTrack(
                title: video.title,
                artist: channel.title,
                coverUrl: video.thumbnails.highResUrl,
                isShort: true,
                viewCount: video.engagement.viewCount,
                youtubeVideoId: video.id.value,
              ),
            );
          }
        }
      } catch (_) {}

      final recentList = List<KMTrack>.from(channelShorts);
      final popularList = List<KMTrack>.from(channelShorts)
        ..sort((a, b) => b.viewCount.compareTo(a.viewCount));

      // 2. Playlists do Deezer em formato vídeo
      final Map<String, List<KMTrack>> playlistsMap = {};
      try {
        final chartResponse =
            await http.get(Uri.parse('https://api.deezer.com/chart'));
        if (chartResponse.statusCode == 200) {
          final data = json.decode(chartResponse.body);
          
          final topTracksData = data['tracks']?['data'] as List<dynamic>? ?? [];
          final List<KMTrack> topTracks = [];
          for (var item in topTracksData) {
            topTracks.add(KMTrack(
              title: (item['title'] ?? 'Música').toString(),
              artist: (item['artist']?['name'] ?? 'Artista').toString(),
              coverUrl: (item['album']?['cover_medium'] ?? '').toString(),
              isShort: false,
              category: 'Top 50 Global',
            ));
          }
          if (topTracks.isNotEmpty) playlistsMap['Top 50 Global'] = topTracks;

          final popResponse = await http
              .get(Uri.parse('https://api.deezer.com/chart/0/tracks?limit=20'));
          if (popResponse.statusCode == 200) {
            final popData = json.decode(popResponse.body);
            final popList = popData['data'] as List<dynamic>? ?? [];
            final List<KMTrack> portugalTracks = [];
            for (var item in popList) {
              portugalTracks.add(KMTrack(
                title: (item['title'] ?? 'Música').toString(),
                artist: (item['artist']?['name'] ?? 'Artista').toString(),
                coverUrl: (item['album']?['cover_medium'] ?? '').toString(),
                isShort: false,
                category: 'As Mais Tocadas',
              ));
            }
            if (portugalTracks.isNotEmpty) {
              playlistsMap['As Mais Tocadas'] = portugalTracks;
            }
          }
        }
      } catch (_) {}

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

  void _onSearchChanged(String query) {
    if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 600), () {
      if (query.trim().isNotEmpty) {
        _performSearch(query.trim());
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final results = await _yt.search.search(query);
      final List<KMTrack> searchList = [];

      for (var v in results.take(15)) {
        searchList.add(
          KMTrack(
            title: v.title,
            artist: v.author,
            coverUrl: v.thumbnails.mediumResUrl,
            isShort: false,
            category: 'Pesquisa',
            youtubeVideoId: v.id.value,
          ),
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

  Future<void> _playTrackAtIndex(
      List<KMTrack> trackList, int index) async {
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
              // --- NAVEGAÇÃO SUPERIOR ESTILO SPOTIFY / APPLE TV ---
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
                    const SizedBox(width: 20),
                    _navButton('Início', 0),
                    _navButton('Charts', 1),
                    _navButton('Pesquisa', 2),
                    const Spacer(),
                    Focus(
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
                              horizontal: 14, vertical: 10),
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
                  ],
                ),
              ),

              // --- LEITOR EM REPRODUÇÃO (SPOTIFY NOW PLAYING) ---
              if (_currentTrack != null)
                Container(
                  width: double.infinity,
                  color: const Color(0xFF181818),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Image.network(
                                _currentTrack!.coverUrl,
                                width: 36,
                                height: 36,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: Colors.white10),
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

              // --- CONTEÚDO DAS ABAS ---
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white))
                    : SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ABA 0: INÍCIO (EXCLUSIVAMENTE SHORTS DO CANAL)
                            if (_selectedTab == 0) ...[
                              _buildShortsCarousel(
                                  'Shorts Mais Recentes', _recentShorts),
                              const SizedBox(height: 24),
                              _buildShortsCarousel(
                                  'Shorts Mais Populares', _popularShorts),
                            ],

                            // ABA 1: CHARTS (PLAYLISTS DEEZER SEM REFERÊNCIAS À APP)
                            if (_selectedTab == 1) ...[
                              ..._deezerPlaylists.entries.map((entry) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 20, vertical: 8),
                                      child: Text(
                                        entry.key,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    ListView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      itemCount: entry.value.length,
                                      itemBuilder: (context, index) {
                                        final item = entry.value[index];
                                        final isPlaying =
                                            _currentTrack == item;
                                        return Focus(
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(
                                                vertical: 4),
                                            decoration: BoxDecoration(
                                              color: isPlaying
                                                  ? const Color(0xFF282828)
                                                  : const Color(0xFF181818),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: ListTile(
                                              contentPadding:
                                                  const EdgeInsets.all(8),
                                              leading: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                child: AspectRatio(
                                                  aspectRatio: 16 / 9,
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
                                                  entry.value, index),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 18),
                                  ],
                                );
                              }).toList(),
                            ],

                            // ABA 2: PESQUISA INSTANTÂNEA
                            if (_selectedTab == 2) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                child: TextField(
                                  controller: _searchController,
                                  style: const TextStyle(color: Colors.white),
                                  onChanged: _onSearchChanged,
                                  decoration: InputDecoration(
                                    hintText: 'O que queres ouvir?',
                                    hintStyle: const TextStyle(
                                        color: Colors.white38),
                                    prefixIcon: const Icon(Icons.search,
                                        color: Colors.white70),
                                    filled: true,
                                    fillColor: const Color(0xFF282828),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(30),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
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
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  itemCount: _searchResults.length,
                                  itemBuilder: (context, index) {
                                    final item = _searchResults[index];
                                    final isPlaying = _currentTrack == item;
                                    return Focus(
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(
                                            vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isPlaying
                                              ? const Color(0xFF282828)
                                              : const Color(0xFF181818),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: ListTile(
                                          contentPadding:
                                              const EdgeInsets.all(8),
                                          leading: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: AspectRatio(
                                              aspectRatio: 16 / 9,
                                              child: Image.network(
                                                item.coverUrl,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    Container(
                                                        color: Colors.white10),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShortsCarousel(String sectionTitle, List<KMTrack> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(
            sectionTitle,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(
          height: 220,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Focus(
                child: Container(
                  width: 115,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  child: GestureDetector(
                    onTap: () => _playTrackAtIndex(items, index),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 9 / 16,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              item.coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  Container(color: Colors.white12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title,
                          maxLines: 1,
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
