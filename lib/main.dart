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
        scaffoldBackgroundColor: const Color(0xFF0A0A0C),
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          surface: Color(0xFF1C1C1E),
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
  final String sourceLabel;
  String? youtubeVideoId;

  KMTrack({
    required this.title,
    required this.artist,
    required this.coverUrl,
    required this.isShort,
    this.sourceLabel = 'KM',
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

  List<KMTrack> _recentShorts = [];
  List<KMTrack> _popularShorts = [];
  List<KMTrack> _deezerCharts = [];
  List<KMTrack> _relatedTracks = [];

  bool _isLoading = true;
  bool _isLoadingPlayer = false;
  int _selectedTab = 0; // 0: Início (Apenas Shorts), 1: Charts (Deezer)

  VideoPlayerController? _controller;
  KMTrack? _currentTrack;

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    try {
      // 1. Buscar Charts gratuitos do Deezer
      final response =
          await http.get(Uri.parse('https://api.deezer.com/chart'));
      final List<KMTrack> loadedCharts = [];
      final List<KMTrack> loadedShortsFromChart = [];

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final tracks = data['tracks']?['data'] as List<dynamic>? ?? [];

        for (var i = 0; i < tracks.length; i++) {
          final item = tracks[i];
          final title = (item['title'] ?? 'Faixa').toString();
          final artist = (item['artist']?['name'] ?? 'Artista').toString();
          final cover = (item['album']?['cover_medium'] ?? '').toString();

          loadedCharts.add(
            KMTrack(
              title: title,
              artist: artist,
              coverUrl: cover,
              isShort: false,
              sourceLabel: 'Deezer Chart #${i + 1}',
            ),
          );

          if (i < 8) {
            loadedShortsFromChart.add(
              KMTrack(
                title: title,
                artist: artist,
                coverUrl: cover,
                isShort: true,
                sourceLabel: 'Short • Deezer',
              ),
            );
          }
        }
      }

      // 2. Ligação direta pelo canal @kmmusichits para a aba Início
      final List<KMTrack> loadedChannelShorts = [];
      try {
        final channel = await _yt.channels.getByHandle(_channelHandle);
        final uploads = _yt.channels.getUploads(channel.id);

        await for (final video in uploads.take(16)) {
          if (video.duration == null || video.duration!.inSeconds <= 180) {
            loadedChannelShorts.add(
              KMTrack(
                title: video.title,
                artist: channel.title,
                coverUrl: video.thumbnails.highResUrl,
                isShort: true,
                sourceLabel: channel.title,
                youtubeVideoId: video.id.value,
              ),
            );
          }
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _recentShorts = loadedChannelShorts.isNotEmpty
              ? loadedChannelShorts
              : loadedShortsFromChart;
          _popularShorts = loadedShortsFromChart.isNotEmpty
              ? loadedShortsFromChart
              : loadedChannelShorts;
          _deezerCharts = loadedCharts;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openVideoPlayer(KMTrack track) async {
    setState(() {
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

        await _loadRelatedTracks(track);
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoadingPlayer = false);
    }
  }

  Future<void> _loadRelatedTracks(KMTrack activeTrack) async {
    try {
      final relatedQuery = '${activeTrack.artist} ${activeTrack.title} mix';
      final results = await _yt.search.search(relatedQuery);
      final List<KMTrack> related = [];

      for (final v in results.take(8)) {
        if (v.id.value == activeTrack.youtubeVideoId) continue;
        related.add(
          KMTrack(
            title: v.title,
            artist: v.author,
            coverUrl: v.thumbnails.mediumResUrl,
            isShort: activeTrack.isShort,
            sourceLabel: 'Relacionada',
            youtubeVideoId: v.id.value,
          ),
        );
      }

      if (mounted) {
        setState(() => _relatedTracks = related);
      }
    } catch (_) {}
  }

  void _closePlayer() async {
    await _controller?.dispose();
    if (mounted) {
      setState(() {
        _controller = null;
        _currentTrack = null;
        _relatedTracks = [];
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
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1C1C28), Color(0xFF0A0A0C)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.75),
                  border: const Border(
                    bottom: BorderSide(color: Colors.white12, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    const Text(
                      'KM',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3.0,
                      ),
                    ),
                    const SizedBox(width: 24),
                    _navButton('Início', 0),
                    _navButton('Charts', 1),
                    const Spacer(),
                    Focus(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2C2C2E),
                          foregroundColor: Colors.white,
                          elevation: 2,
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
              if (_currentTrack != null)
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFF121216),
                    border: Border(
                      bottom: BorderSide(color: Colors.white12, width: 1),
                    ),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_currentTrack!.title} • ${_currentTrack!.artist}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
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
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white))
                    : SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_relatedTracks.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 6),
                                child: Text(
                                  'Músicas Relacionadas',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              SizedBox(
                                height: 140,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  itemCount: _relatedTracks.length,
                                  itemBuilder: (context, index) {
                                    final item = _relatedTracks[index];
                                    return _buildRelatedCard(item);
                                  },
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                            if (_selectedTab == 0) ...[
                              _buildShortsCarousel(
                                  'Shorts Recentes', _recentShorts),
                              const SizedBox(height: 24),
                              _buildShortsCarousel(
                                  'Shorts em Destaque', _popularShorts),
                            ],
                            if (_selectedTab == 1) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 6),
                                child: Row(
                                  children: const [
                                    Text(
                                      'Charts',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Chip(
                                      backgroundColor: Color(0xFF2C2C2E),
                                      label: Text(
                                        'Deezer Chart',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 4),
                                child: Text(
                                  'Fonte: Deezer Chart • Seleciona uma música para abrir o vídeo',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14),
                                itemCount: _deezerCharts.length,
                                itemBuilder: (context, index) {
                                  final item = _deezerCharts[index];
                                  return Focus(
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1C1C1E)
                                            .withOpacity(0.9),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                            color: Colors.white12, width: 1),
                                      ),
                                      child: ListTile(
                                        contentPadding: const EdgeInsets.all(8),
                                        leading: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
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
                                          '${item.artist} • ${item.sourceLabel}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 12,
                                          ),
                                        ),
                                        trailing: const Icon(
                                          Icons.play_circle_outline,
                                          color: Colors.white70,
                                        ),
                                        onTap: () => _openVideoPlayer(item),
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
              fontSize: 19,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.4,
            ),
          ),
        ),
        SizedBox(
          height: 225,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Focus(
                child: Container(
                  width: 118,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  child: GestureDetector(
                    onTap: () => _openVideoPlayer(item),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 9 / 16,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: Colors.white24, width: 1),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black54,
                                  blurRadius: 8,
                                  offset: Offset(0, 4),
                                ),
                              ],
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

  Widget _buildRelatedCard(KMTrack item) {
    return Focus(
      child: Container(
        width: 180,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openVideoPlayer(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(12)),
                  child: Image.network(
                    item.coverUrl,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(color: Colors.white10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
            fontSize: 16,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
