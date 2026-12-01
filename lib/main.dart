import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models/km_track.dart';
import 'widgets/km_cards.dart';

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

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _channelHandle = '@kmmusichits';
  static const String _subscribeUrl =
      'https://www.youtube.com/@kmmusichits?sub_confirmation=1';
  static const String _youtubeApiKey = String.fromEnvironment('YOUTUBE_API_KEY');

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<KMTrack> _recentShorts = [];
  List<KMTrack> _popularShorts = [];
  List<KMPlaylist> _playlists = [];
  KMPlaylist? _selectedPlaylist;
  List<KMTrack> _searchResults = [];

  List<KMTrack> _currentActiveList = [];
  int _currentTrackIndex = -1;

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isLoadingPlayer = false;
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

      final loadedPlaylists = await _loadDeezerPlaylists();

      if (mounted) {
        setState(() {
          _recentShorts = recentList;
          _popularShorts = popularList;
          _playlists = loadedPlaylists;
          _selectedPlaylist =
              loadedPlaylists.isNotEmpty ? loadedPlaylists.first : null;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<List<KMTrack>> _loadChannelShorts() async {
    // Se tiveres YOUTUBE_API_KEY configurada, usa a YouTube Data API v3 para o canal @kmmusichits
    if (_youtubeApiKey.isNotEmpty) {
      try {
        final channelRes = await http.get(
          Uri.parse(
            'https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet&forHandle=kmmusichits&key=$_youtubeApiKey',
          ),
        );
        if (channelRes.statusCode == 200) {
          final chData = json.decode(channelRes.body);
          final items = chData['items'] as List<dynamic>? ?? [];
          if (items.isNotEmpty) {
            final uploadsPlaylistId = items.first['contentDetails']
                    ?['relatedPlaylists']?['uploads']
                ?.toString();
            final channelTitle =
                (items.first['snippet']?['title'] ?? 'Kabana Master Music')
                    .toString();

            if (uploadsPlaylistId != null && uploadsPlaylistId.isNotEmpty) {
              final plRes = await http.get(
                Uri.parse(
                  'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet,contentDetails&playlistId=$uploadsPlaylistId&maxResults=25&key=$_youtubeApiKey',
                ),
              );
              if (plRes.statusCode == 200) {
                final plData = json.decode(plRes.body);
                final plItems = plData['items'] as List<dynamic>? ?? [];
                final List<KMTrack> apiShorts = [];
                for (var i = 0; i < plItems.length; i++) {
                  final snip = plItems[i]['snippet'] ?? {};
                  final vidId = snip['resourceId']?['videoId']?.toString();
                  final title = (snip['title'] ?? 'Short').toString();
                  final thumb = (snip['thumbnails']?['high']?['url'] ??
                          snip['thumbnails']?['medium']?['url'] ??
                          '')
                      .toString();
                  if (vidId != null && vidId.isNotEmpty) {
                    apiShorts.add(
                      KMTrack(
                        title: title,
                        artist: channelTitle,
                        coverUrl: thumb,
                        isShort: true,
                        category: 'Shorts',
                        viewCount: plItems.length - i,
                        youtubeVideoId: vidId,
                      ),
                    );
                  }
                }
                return apiShorts;
              }
            }
          }
        }
      } catch (_) {}
    }

    // Sem API key: lê apenas os uploads diretos do canal pelo handle @kmmusichits
    final List<KMTrack> results = [];
    try {
      final channel = await _yt.channels.getByHandle(_channelHandle);
      final uploads = _yt.channels.getUploads(channel.id);
      await for (final video in uploads.take(24)) {
        if (video.duration == null || video.duration!.inSeconds <= 180) {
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
    } catch (_) {}
    return results;
  }

  Future<List<KMPlaylist>> _loadDeezerPlaylists() async {
    final List<KMPlaylist> result = [];

    final sources = >[
      {
        'id': 'top_global',
        'name': 'Top 50 Global',
        'subtitle': 'Destaques internacionais',
        'url': 'https://api.deezer.com/chart',
        'path': 'tracks_data',
      },
      {
        'id': 'most_played',
        'name': 'As Mais Tocadas',
        'subtitle': 'Sucessos em rotação',
        'url': 'https://api.deezer.com/chart/0/tracks?limit=15',
        'path': 'data',
      },
      {
        'id': 'pop_hits',
        'name': 'Pop Hits',
        'subtitle': 'Singles pop em destaque',
        'url': 'https://api.deezer.com/search?q=pop&limit=15',
        'path': 'data',
      },
      {
        'id': 'dance_elec',
        'name': 'Dance & Electronic',
        'subtitle': 'Batidas e eletrónica',
        'url': 'https://api.deezer.com/search?q=dance&limit=15',
        'path': 'data',
      },
      {
        'id': 'hip_hop',
        'name': 'Hip-Hop & Rap',
        'subtitle': 'Faixas urbanas',
        'url': 'https://api.deezer.com/search?q=hip+hop&limit=15',
        'path': 'data',
      },
      {
        'id': 'classics',
        'name': 'Throwbacks & Classics',
        'subtitle': 'Clássicos intemporais',
        'url': 'https://api.deezer.com/search?q=80s+90s+hits&limit=15',
        'path': 'data',
      },
    ];

    for (final src in sources) {
      try {
        final res = await http.get(Uri.parse(src['url']!));
        if (res.statusCode == 200) {
          final decoded = json.decode(res.body);
          final rawList = src['path'] == 'tracks_data'
              ? decoded['tracks']?['data']
              : decoded['data'];
          if (rawList is List) {
            final tracks = _parseDeezerTracks(rawList, src['name']!);
            if (tracks.isNotEmpty) {
              result.add(
                KMPlaylist(
                  id: src['id']!,
                  name: src['name']!,
                  subtitle: src['subtitle']!,
                  coverUrl: tracks.first.coverUrl,
                  tracks: tracks,
                ),
              );
            }
          }
        }
      } catch (_) {}
    }

    return result;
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

    if (mounted) setState(() => _isLoadingPlayer = false);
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
        ? (isShortPlayer ? 360.0 : 280.0)
        : (isShortPlayer ? 300.0 : 200.0);

    return Scaffold(
      body: Container(
        color: const Color(0xFF121212),
        child: SafeArea(
          child: Column(
            children: [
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
                                if (_selectedTab == 0) ...[
                                  buildKMShortsCarousel(
                                    sectionTitle: 'Shorts Mais Recentes',
                                    items: _recentShorts,
                                    currentTrack: _currentTrack,
                                    emptyMessage:
                                        'Não foi possível obter os Shorts de @kmmusichits neste momento.',
                                    onSelectIndex: (idx) =>
                                        _playTrackAtIndex(_recentShorts, idx),
                                  ),
                                  const SizedBox(height: 28),
                                  buildKMShortsCarousel(
                                    sectionTitle: 'Shorts Mais Populares',
                                    items: _popularShorts,
                                    currentTrack: _currentTrack,
                                    emptyMessage:
                                        'Sem Shorts do canal disponíveis para ordenar por popularidade.',
                                    onSelectIndex: (idx) =>
                                        _playTrackAtIndex(_popularShorts, idx),
                                  ),
                                ],
                                if (_selectedTab == 1) ...[
                                  buildSpotifyPlaylistGrid(
                                    playlists: _playlists,
                                    selectedPlaylist: _selectedPlaylist,
                                    onSelectPlaylist: (pl) =>
                                        setState(() => _selectedPlaylist = pl),
                                  ),
                                  if (_selectedPlaylist != null) ...[
                                    const SizedBox(height: 28),
                                    buildPlaylistTracksList(
                                      playlist: _selectedPlaylist!,
                                      currentTrack: _currentTrack,
                                      onSelectTrack: (idx) => _playTrackAtIndex(
                                          _selectedPlaylist!.tracks, idx),
                                    ),
                                  ],
                                ],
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
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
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
}
