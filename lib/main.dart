import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
        scaffoldBackgroundColor: const Color(0xFF000000),
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          surface: Color(0xFF1C1C1E),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class KMItem {
  final yt.Video video;
  final bool isShort;

  KMItem({required this.video, required this.isShort});
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  List<KMItem> _shorts = [];
  List<KMItem> _playlists = [];
  bool _isLoading = true;
  int _selectedTab = 0;

  VideoPlayerController? _controller;
  KMItem? _currentItem;

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  Future<void> _loadContent() async {
    try {
      final shortsResults = await _yt.search.search('@kmmusichits shorts');
      final loadedShorts =
          shortsResults.map((v) => KMItem(video: v, isShort: true)).toList();

      final playlistResults =
          await _yt.search.search('Kabana Master Music playlist');
      final loadedPlaylists = playlistResults
          .map((v) => KMItem(video: v, isShort: false))
          .toList();

      setState(() {
        _shorts = loadedShorts;
        _playlists = loadedPlaylists;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _playMedia(KMItem item) async {
    setState(() => _currentItem = item);
    await _controller?.dispose();
    _controller = null;

    try {
      final manifest =
          await _yt.videos.streamsClient.getManifest(item.video.id.value);
      final streamUrl = manifest.muxed.withHighestBitrate().url.toString();

      _controller = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
      await _controller!.initialize();
      _controller!.play();
      _controller!.setLooping(item.isShort);
      setState(() {});
    } catch (_) {}
  }

  Future<void> _openSubscribeLink() async {
    final Uri url =
        Uri.parse('https://www.youtube.com/@kmmusichits?sub_confirmation=1');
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
    final double currentAspectRatio =
        (_currentItem?.isShort ?? false) ? (9 / 16) : (16 / 9);
    final double playerHeight = isTVMode
        ? ((_currentItem?.isShort ?? false) ? 380.0 : 300.0)
        : ((_currentItem?.isShort ?? false) ? 320.0 : 210.0);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              color: Colors.black.withOpacity(0.85),
              child: Row(
                children: [
                  const Text(
                    'KM',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(width: 24),
                  _navButton('Início', 0),
                  _navButton('Shorts', 1),
                  _navButton('Playlists', 2),
                  const Spacer(),
                  Focus(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2C2C2E),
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
            if (_controller != null && _controller!.value.isInitialized)
              Container(
                height: playerHeight,
                width: double.infinity,
                color: Colors.black,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: currentAspectRatio,
                    child: VideoPlayer(_controller!),
                  ),
                ),
              ),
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
                          if (_selectedTab == 0 || _selectedTab == 1) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 8),
                              child: Text(
                                'Shorts em Destaque',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            SizedBox(
                              height: 200,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                itemCount: _shorts.length,
                                itemBuilder: (context, index) {
                                  final item = _shorts[index];
                                  return Focus(
                                    child: Container(
                                      width: 112,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: GestureDetector(
                                        onTap: () => _playMedia(item),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            AspectRatio(
                                              aspectRatio: 9 / 16,
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                child: Image.network(
                                                  item.video.thumbnails
                                                      .mediumResUrl,
                                                  fit: BoxFit.cover,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              item.video.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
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
                          if (_selectedTab == 0 || _selectedTab == 2) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
                              child: Text(
                                'Playlists & Músicas',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              itemCount: _playlists.length,
                              itemBuilder: (context, index) {
                                final item = _playlists[index];
                                return Focus(
                                  child: Container(
                                    margin:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1C1C1E),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: ListTile(
                                      contentPadding: const EdgeInsets.all(8),
                                      leading: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: AspectRatio(
                                          aspectRatio: 16 / 9,
                                          child: Image.network(
                                            item.video.thumbnails.mediumResUrl,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        item.video.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        item.video.author,
                                        style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 12),
                                      ),
                                      onTap: () => _playMedia(item),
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
    );
  }

  Widget _navButton(String label, int index) {
    final bool isSelected = _selectedTab == index;
    return Focus(
      child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onPressed: () => setState(() => _selectedTab = index),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white38,
            fontSize: 15,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
