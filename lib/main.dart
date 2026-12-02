import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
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
const String kChannelLogoAsset = 'assets/images/km_logo.png';
const String kSubscribeUrl =
    'https://www.youtube.com/@kmmusichits?sub_confirmation=1';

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

  String get favoriteKey =>
      '${title.toLowerCase().trim()}__${artist.toLowerCase().trim()}';

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        'coverUrl': coverUrl,
        'isShort': isShort,
        'category': category,
        'viewCount': viewCount,
        'youtubeVideoId': youtubeVideoId,
      };

  factory KMTrack.fromJson(Map<String, dynamic> json) => KMTrack(
        title: (json['title'] ?? '').toString(),
        artist: (json['artist'] ?? '').toString(),
        coverUrl: (json['coverUrl'] ?? '').toString(),
        isShort: json['isShort'] == true,
        category: (json['category'] ?? 'Chart').toString(),
        viewCount: int.tryParse(json['viewCount']?.toString() ?? '0') ?? 0,
        youtubeVideoId: json['youtubeVideoId']?.toString(),
      );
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

  String get favoriteKey =>
      '${type.name}__${id.trim()}__${title.toLowerCase().trim()}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'coverUrl': coverUrl,
        'type': type.name,
        'tracklistUrl': tracklistUrl,
      };

  factory KMCollectionItem.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? 'playlist').toString();
    final type = KMCollectionType.values.firstWhere(
      (t) => t.name == rawType,
      orElse: () => KMCollectionType.playlist,
    );
    return KMCollectionItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      coverUrl: (json['coverUrl'] ?? '').toString(),
      type: type,
      tracklistUrl: json['tracklistUrl']?.toString(),
    );
  }
}

class KMGenreSection {
  final String id;
  final String name;
  final List<KMCollectionItem> recommendations;
  final List<KMTrack> topTracks;

  KMGenreSection({
    required this.id,
    required this.name,
    required this.recommendations,
    required this.topTracks,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'recommendations': recommendations.map((e) => e.toJson()).toList(),
        'topTracks': topTracks.map((e) => e.toJson()).toList(),
      };

  factory KMGenreSection.fromJson(Map<String, dynamic> json) => KMGenreSection(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        recommendations: (json['recommendations'] as List? ?? [])
            .whereType()
            .map((e) => KMCollectionItem.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.title.isNotEmpty)
            .toList(),
        topTracks: (json['topTracks'] as List? ?? [])
            .whereType()
            .map((e) => KMTrack.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.title.isNotEmpty)
            .toList(),
      );
}

class _AppCache {
  static Map<String, dynamic> _mem = {};

  Future<File?> _file() async {
    try {
      final dir = Directory('${Directory.systemTemp.path}/km_music_cache');
      if (!await dir.exists()) await dir.create(recursive: true);
      return File('${dir.path}/km_cache_store.json');
    } catch (_) {
      return null;
    }
  }

  Future> read() async {
    try {
      final f = await _file();
      if (f != null && await f.exists()) {
        final raw = await f.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = json.decode(raw);
          if (decoded is Map) {
            _mem = Map<String, dynamic>.from(decoded);
            return Map<String, dynamic>.from(_mem);
          }
        }
      }
    } catch (_) {}
    return Map<String, dynamic>.from(_mem);
  }

  Future<void> writePatch(Map<String, dynamic> patch) async {
    final current = await read()..addAll(patch);
    _mem = Map<String, dynamic>.from(current);
    try {
      final f = await _file();
      if (f != null) await f.writeAsString(json.encode(current), flush: true);
    } catch (_) {}
  }
}

List<Color> _paletteForSeed(String seed) {
  const palettes = <List<Color>>[
    [Color(0xFFFF2E93), Color(0xFF5B185C), Color(0xFF1D0C24)],
    [Color(0xFF8A2387), Color(0xFFE94057), Color(0xFF2B122C)],
    [Color(0xFF3A1C71), Color(0xFFD76D77), Color(0xFF1A112B)],
    [Color(0xFF5614B0), Color(0xFFFF2E93), Color(0xFF180D29)],
  ];
  if (seed.trim().isEmpty) return palettes.first;
  var hash = 0;
  for (final c in seed.codeUnits) {
    hash = (hash * 31 + c) & 0x7fffffff;
  }
  return palettes[hash % palettes.length];
}

Widget _buildKMEmblem({double size = 42, String? avatarUrl}) {
  final cleanUrl = (avatarUrl ?? '').trim();
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF12100E),
      border: Border.all(color: const Color(0xFFD7B36A), width: 1.5),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFFD7B36A).withOpacity(0.25),
          blurRadius: 12,
        ),
      ],
    ),
    child: ClipOval(
      child: Image.asset(
        kChannelLogoAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          if (cleanUrl.isNotEmpty) {
            return Image.network(
              cleanUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallbackBadge(size),
            );
          }
          return _fallbackBadge(size);
        },
      ),
    ),
  );
}

Widget _fallbackBadge(double size) => Container(
      color: const Color(0xFF1A150E),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'KM',
            style: TextStyle(
              color: const Color(0xFFF3D58D),
              fontSize: size * 0.30,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
          Text(
            'MUSIC',
            style: TextStyle(
              color: Colors.white70,
              fontSize: size * 0.11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              height: 1.1,
            ),
          ),
        ],
      ),
    );

class _DynamicBg extends StatelessWidget {
  final List<Color> palette;
  final Animation<double> motion;
  final Widget child;

  const _DynamicBg({
    required this.palette,
    required this.motion,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c1 = palette.isNotEmpty ? palette[0] : kPinkPrimary;
    final c2 = palette.length > 1 ? palette[1] : const Color(0xFF5B185C);
    final c3 = palette.length > 2 ? palette[2] : const Color(0xFF1A0A14);

    return AnimatedBuilder(
      animation: motion,
      builder: (_, __) {
        final angle = motion.value * 2 * math.pi;
        return Container(
          color: kBgBlack,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 900),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c3.withOpacity(0.75), kBgBlack],
                      stops: const [0.0, 0.72],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment(
                        0.45 * math.cos(angle), -0.55 + 0.25 * math.sin(angle)),
                    child: Container(
                      width: 500,
                      height: 500,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [c1.withOpacity(0.26), c1.withOpacity(0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment(-0.45 * math.sin(angle * 0.8),
                        0.25 * math.cos(angle * 0.8)),
                    child: Container(
                      width: 540,
                      height: 540,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [c2.withOpacity(0.24), c2.withOpacity(0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        );
      },
    );
  }
}

class _FocusableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool isSelected;
  final double radius;
  final bool autofocus;

  const _FocusableCard({
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.radius = 18,
    this.autofocus = false,
  });

  @override
  State<_FocusableCard> createState() => _FocusableCardState();
}

class _FocusableCardState extends State<_FocusableCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f && mounted) {
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 150),
            alignment: 0.35,
          );
        }
      },
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedScale(
        scale: _focused ? 1.04 : 1.0,
        duration: const Duration(milliseconds: 140),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: _focused
                    ? kPinkSoft
                    : (widget.isSelected
                        ? kPinkPrimary
                        : kPinkSoft.withOpacity(0.22)),
                width: _focused ? 2.4 : (widget.isSelected ? 2.0 : 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: kPinkPrimary.withOpacity(_focused ? 0.55 : 0.12),
                  blurRadius: _focused ? 22 : 12,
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

Widget _heartBtn(bool fav, VoidCallback onTap, {double size = 22}) =>
    _FocusableCard(
      radius: 20,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          shape: BoxShape.circle,
        ),
        child: Icon(
          fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: size,
          color: fav ? kPinkPrimary : Colors.white70,
        ),
      ),
    );

Widget _subscribeBtn(VoidCallback onTap, {bool compact = false}) => Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 15, vertical: compact ? 7 : 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [kPinkPrimary.withOpacity(0.32), const Color(0xFF281024)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: kPinkSoft.withOpacity(0.65), width: 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 20 : 22,
                height: compact ? 15 : 16,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [kPinkPrimary, kPinkSoft]),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    size: 13, color: Colors.white),
              ),
              const SizedBox(width: 7),
              Text(
                'Subscreve',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 12.5 : 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );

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
  const KMApp({super.key});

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
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const _ytKey = String.fromEnvironment('YT_KEY');
  static const _batchSize = 8;
  static const _genres = [
    {'id': 'pop', 'name': 'Pop', 'q': 'pop'},
    {'id': 'dance', 'name': 'Dance & Eletrónica', 'q': 'dance electronic'},
    {'id': 'rock', 'name': 'Rock', 'q': 'rock'},
    {'id': 'hiphop', 'name': 'Hip-Hop & Rap', 'q': 'hip hop'},
    {'id': 'latina', 'name': 'Latina & Urban', 'q': 'reggaeton latin'},
  ];

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final _cache = _AppCache();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  late final AnimationController _bgCtrl;
  Timer? _searchTimer;

  String _channelAvatar = '';
  String _genreFilter = 'all';

  List<KMTrack> _allShorts = [];
  List<KMTrack> _visibleShorts = [];
  List<KMCollectionItem> _playlists = [];
  List<KMCollectionItem> _artists = [];
  List<KMCollectionItem> _albums = [];
  List<KMTrack> _topTracks = [];
  List<KMGenreSection> _genreSections = [];
  List<KMTrack> _searchTracks = [];
  List<KMCollectionItem> _searchAlbums = [];

  final List<KMTrack> _favTracks = [];
  final List<KMCollectionItem> _favAlbums = [];

  List<KMTrack> _queue = [];
  int _queueIdx = -1;
  String _queueTitle = '';

  bool _loading = true;
  bool _refreshingCharts = false;
  bool _loadingMoreShorts = false;
  bool _searching = false;
  bool _loadingPlayer = false;
  bool _dragging = false;
  bool _minimized = false;
  bool _expanded = false;
  double _dragMs = 0;
  int _tab = 0;

  VideoPlayerController? _vc;
  KMTrack? _current;

  @override
  void initState() {
    super.initState();
    _bgCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    _scrollCtrl.addListener(_onScroll);
    _initData();
  }

  Future<void> _initData() async {
    final saved = await _cache.read();
    if (saved.isNotEmpty && mounted) {
      setState(() {
        _channelAvatar = (saved['avatar'] ?? '').toString();
        _favTracks
          ..clear()
          ..addAll(((saved['favTracks'] as List?) ?? [])
              .whereType()
              .map((e) => KMTrack.fromJson(Map<String, dynamic>.from(e))));
        _favAlbums
          ..clear()
          ..addAll(((saved['favAlbums'] as List?) ?? [])
              .whereType()
              .map((e) =>
                  KMCollectionItem.fromJson(Map<String, dynamic>.from(e))));
        final shorts = ((saved['shorts'] as List?) ?? [])
            .whereType()
            .map((e) => KMTrack.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (shorts.isNotEmpty) {
          _allShorts = shorts;
          _visibleShorts =
              shorts.sublist(0, shorts.length < _batchSize ? shorts.length : _batchSize);
        }
        _playlists = ((saved['playlists'] as List?) ?? [])
            .whereType()
            .map((e) => KMCollectionItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _artists = ((saved['artists'] as List?) ?? [])
            .whereType()
            .map((e) => KMCollectionItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _albums = ((saved['albums'] as List?) ?? [])
            .whereType()
            .map((e) => KMCollectionItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _topTracks = ((saved['topTracks'] as List?) ?? [])
            .whereType()
            .map((e) => KMTrack.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _genreSections = ((saved['genres'] as List?) ?? [])
            .whereType()
            .map((e) => KMGenreSection.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });
    }
    await _refreshAll(showLoader: _visibleShorts.isEmpty && _playlists.isEmpty);
  }

  Future<void> _refreshAll({bool showLoader = false}) async {
    if (showLoader && mounted) setState(() => _loading = true);
    final shorts = await _loadShorts();
    await _refreshCharts(persist: false);
    if (!mounted) return;
    setState(() {
      if (shorts.isNotEmpty) {
        _allShorts = shorts;
        _visibleShorts = shorts.sublist(
            0, shorts.length < _batchSize ? shorts.length : _batchSize);
      }
      _loading = false;
    });
    await _saveCatalog();
  }

  Future<void> _refreshCharts({bool persist = true}) async {
    if (_refreshingCharts) return;
    if (mounted) setState(() => _refreshingCharts = true);
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final res = await http.get(
        Uri.parse('https://api.deezer.com/chart?limit=20&_=$ts'),
        headers: const {'Cache-Control': 'no-cache'},
      );
      List<KMCollectionItem> pl = _playlists;
      List<KMCollectionItem> ar = _artists;
      List<KMCollectionItem> al = _albums;
      List<KMTrack> tt = _topTracks;

      if (res.statusCode == 200) {
        final d = json.decode(res.body);
        final rawTracks = d['tracks']?['data'];
        if (rawTracks is List) {
          tt = _parseTracks(rawTracks, 'Top Mais Ouvidas');
        }
        final rawPl = d['playlists']?['data'];
        if (rawPl is List) {
          pl = rawPl
              .where((e) => (e['title'] ?? '').toString().trim().isNotEmpty)
              .map((e) => KMCollectionItem(
                    id: '${e['id'] ?? ''}',
                    title: '${e['title']}'.trim(),
                    subtitle: '${e['user']?['name'] ?? 'Deezer'}',
                    coverUrl:
                        '${e['picture_medium'] ?? e['picture_big'] ?? ''}',
                    type: KMCollectionType.playlist,
                    tracklistUrl: e['tracklist']?.toString(),
                  ))
              .toList();
        }
        final rawAr = d['artists']?['data'];
        if (rawAr is List) {
          ar = rawAr
              .where((e) => (e['name'] ?? '').toString().trim().isNotEmpty)
              .map((e) => KMCollectionItem(
                    id: '${e['id'] ?? ''}',
                    title: '${e['name']}'.trim(),
                    subtitle: 'Artista',
                    coverUrl:
                        '${e['picture_medium'] ?? e['picture_big'] ?? ''}',
                    type: KMCollectionType.artist,
                    tracklistUrl: e['tracklist']?.toString(),
                  ))
              .toList();
        }
        final rawAl = d['albums']?['data'];
        if (rawAl is List) {
          al = rawAl
              .where((e) => (e['title'] ?? '').toString().trim().isNotEmpty)
              .map((e) => KMCollectionItem(
                    id: '${e['id'] ?? ''}',
                    title: '${e['title']}'.trim(),
                    subtitle: '${e['artist']?['name'] ?? 'Álbum'}'.trim(),
                    coverUrl: '${e['cover_medium'] ?? e['cover_big'] ?? ''}',
                    type: KMCollectionType.album,
                    tracklistUrl: e['tracklist']?.toString(),
                  ))
              .toList();
        }
      }

      final sections = await Future.wait(_genres.map((g) async {
        final q = Uri.encodeComponent(g['q']!);
        final name = g['name']!;
        List<KMTrack> tracks = [];
        final recs = <KMCollectionItem>[];
        try {
          final r1 = await http.get(Uri.parse(
              'https://api.deezer.com/search?q=$q&order=RANKING&limit=8&_=$ts'));
          if (r1.statusCode == 200) {
            final d1 = json.decode(r1.body);
            if (d1['data'] is List) {
              tracks = _parseTracks(d1['data'], 'Mais Tocadas · $name');
            }
          }
          final r2 = await http.get(Uri.parse(
              'https://api.deezer.com/search/album?q=$q&limit=6&_=$ts'));
          if (r2.statusCode == 200) {
            final d2 = json.decode(r2.body);
            if (d2['data'] is List) {
              for (final item in d2['data']) {
                final title = '${item['title'] ?? ''}'.trim();
                if (title.isEmpty) continue;
                recs.add(KMCollectionItem(
                  id: '${item['id'] ?? ''}',
                  title: title,
                  subtitle: '${item['artist']?['name'] ?? name}'.trim(),
                  coverUrl:
                      '${item['cover_medium'] ?? item['cover_big'] ?? ''}',
                  type: KMCollectionType.album,
                  tracklistUrl: item['tracklist']?.toString(),
                ));
              }
            }
          }
        } catch (_) {}
        return KMGenreSection(
            id: g['id']!, name: name, recommendations: recs, topTracks: tracks);
      }));

      if (mounted) {
        setState(() {
          _playlists = pl;
          _artists = ar;
          _albums = al;
          _topTracks = tt;
          _genreSections = sections;
          _refreshingCharts = false;
        });
      }
      if (persist) await _saveCatalog();
    } catch (_) {
      if (mounted) setState(() => _refreshingCharts = false);
    }
  }

  Future<void> _saveCatalog() => _cache.writePatch({
        'avatar': _channelAvatar,
        'shorts': _allShorts.map((e) => e.toJson()).toList(),
        'playlists': _playlists.map((e) => e.toJson()).toList(),
        'artists': _artists.map((e) => e.toJson()).toList(),
        'albums': _albums.map((e) => e.toJson()).toList(),
        'topTracks': _topTracks.map((e) => e.toJson()).toList(),
        'genres': _genreSections.map((e) => e.toJson()).toList(),
      });

  Future<void> _saveFavs() => _cache.writePatch({
        'favTracks': _favTracks.map((e) => e.toJson()).toList(),
        'favAlbums': _favAlbums.map((e) => e.toJson()).toList(),
      });

  bool _isFavTrack(KMTrack t) =>
      _favTracks.any((x) => x.favoriteKey == t.favoriteKey);

  void _toggleFavTrack(KMTrack t) {
    setState(() {
      final i = _favTracks.indexWhere((x) => x.favoriteKey == t.favoriteKey);
      if (i >= 0) {
        _favTracks.removeAt(i);
      } else {
        _favTracks.insert(0, t);
      }
    });
    _saveFavs();
  }

  bool _isFavAlbum(KMCollectionItem a) =>
      _favAlbums.any((x) => x.favoriteKey == a.favoriteKey);

  void _toggleFavAlbum(KMCollectionItem a) {
    setState(() {
      final i = _favAlbums.indexWhere((x) => x.favoriteKey == a.favoriteKey);
      if (i >= 0) {
        _favAlbums.removeAt(i);
      } else {
        _favAlbums.insert(0, a);
      }
    });
    _saveFavs();
  }

  void _onScroll() {
    if (_tab != 0 || !_scrollCtrl.hasClients || _loadingMoreShorts) return;
    if (_scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 240 &&
        _visibleShorts.length < _allShorts.length) {
      setState(() {
        _loadingMoreShorts = true;
        final next =
            (_visibleShorts.length + _batchSize).clamp(0, _allShorts.length);
        _visibleShorts = _allShorts.sublist(0, next);
        _loadingMoreShorts = false;
      });
    }
  }

  void _selectTab(int idx) {
    setState(() {
      _tab = idx;
      if (_current != null) {
        _minimized = true;
        _expanded = false;
      }
    });
    if (idx == 1) _refreshCharts();
  }

  Future<List<KMTrack>> _loadShorts() async {
    final list = <KMTrack>[];
    if (_ytKey.trim().isNotEmpty) {
      try {
        final chRes = await http.get(Uri.parse(
            'https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet&forHandle=kmmusichits&key=${_ytKey.trim()}'));
        if (chRes.statusCode == 200) {
          final items = json.decode(chRes.body)['items'] as List? ?? [];
          if (items.isNotEmpty) {
            final av = items.first['snippet']?['thumbnails']?['high']?['url']
                ?.toString();
            if (av != null && av.isNotEmpty && mounted) {
              setState(() => _channelAvatar = av);
            }
            final upId = items.first['contentDetails']?['relatedPlaylists']
                    ?['uploads']
                ?.toString();
            if (upId != null && upId.isNotEmpty) {
              final plRes = await http.get(Uri.parse(
                  'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$upId&maxResults=25&key=${_ytKey.trim()}'));
              if (plRes.statusCode == 200) {
                for (final it in (json.decode(plRes.body)['items'] as List? ?? [])) {
                  final snip = it['snippet'] ?? {};
                  final vid = snip['resourceId']?['videoId']?.toString() ?? '';
                  if (vid.length == 11) {
                    list.add(KMTrack(
                      title: '${snip['title'] ?? vid}'.trim(),
                      artist: 'Kabana Master Music',
                      coverUrl:
                          '${snip['thumbnails']?['high']?['url'] ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg'}',
                      isShort: true,
                      category: 'Shorts',
                      youtubeVideoId: vid,
                    ));
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (list.isEmpty) {
      try {
        final ch = await _yt.channels.getByHandle('@kmmusichits');
        if (ch.thumbnails.isNotEmpty && mounted) {
          setState(() => _channelAvatar = ch.thumbnails.first.url);
        }
        var n = 0;
        await for (final v in _yt.channels.getUploads(ch.id)) {
          n++;
          if ((v.duration?.inSeconds ?? 0) <= 180) {
            list.add(KMTrack(
              title: v.title.trim().isNotEmpty ? v.title.trim() : v.id.value,
              artist: ch.title,
              coverUrl: v.thumbnails.highResUrl,
              isShort: true,
              category: 'Shorts',
              viewCount: v.engagement.viewCount,
              youtubeVideoId: v.id.value,
            ));
          }
          if (n >= 25) break;
        }
      } catch (_) {}
    }

    if (list.isEmpty) {
      final seen = <String>{};
      try {
        final res = await http.get(
          Uri.parse('https://www.youtube.com/@kmmusichits/shorts'),
          headers: const {'Accept-Language': 'pt-PT,pt;q=0.9'},
        );
        if (res.statusCode == 200) {
          for (final m in RegExp(r'/shorts/([A-Za-z0-9_-]{11})')
              .allMatches(res.body)) {
            final id = m.group(1) ?? '';
            if (id.length == 11 && seen.add(id)) {
              list.add(KMTrack(
                title: id,
                artist: 'Kabana Master Music',
                coverUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
                isShort: true,
                category: 'Shorts',
                youtubeVideoId: id,
              ));
              if (list.length >= 20) break;
            }
          }
        }
      } catch (_) {}
    }
    return list;
  }

  List<KMTrack> _parseTracks(List raw, String cat) => raw
      .where((e) => '${e['title'] ?? ''}'.trim().isNotEmpty)
      .map((e) => KMTrack(
            title: '${e['title']}'.trim(),
            artist: '${e['artist']?['name'] ?? 'Artista'}'.trim(),
            coverUrl:
                '${e['album']?['cover_medium'] ?? e['album']?['cover_big'] ?? ''}',
            isShort: false,
            category: cat,
          ))
      .toList();

  Future<void> _openCollection(KMCollectionItem item) async {
    List<KMTrack> tracks = [];
    try {
      final url = (item.tracklistUrl != null && item.tracklistUrl!.isNotEmpty)
          ? item.tracklistUrl!
          : (item.type == KMCollectionType.playlist
              ? 'https://api.deezer.com/playlist/${item.id}/tracks?limit=25'
              : item.type == KMCollectionType.artist
                  ? 'https://api.deezer.com/artist/${item.id}/top?limit=25'
                  : 'https://api.deezer.com/album/${item.id}/tracks?limit=25');
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final data = json.decode(res.body)['data'];
        if (data is List) {
          tracks = data
              .where((r) => '${r['title'] ?? ''}'.trim().isNotEmpty)
              .map((r) => KMTrack(
                    title: '${r['title']}'.trim(),
                    artist:
                        '${r['artist']?['name'] ?? (item.type == KMCollectionType.artist ? item.title : item.subtitle)}'
                            .trim(),
                    coverUrl:
                        '${r['album']?['cover_medium'] ?? r['album']?['cover_big'] ?? item.coverUrl}',
                    isShort: false,
                    category: item.title,
                  ))
              .toList();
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
    await _playAt(tracks, 0, title: item.title);
  }

  void _onSearchChanged(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 450), () async {
      final clean = q.trim();
      if (clean.isEmpty) {
        if (mounted) {
          setState(() {
            _searchTracks = [];
            _searchAlbums = [];
          });
        }
        return;
      }
      setState(() => _searching = true);
      try {
        final enc = Uri.encodeComponent(clean);
        final r = await Future.wait([
          http.get(Uri.parse('https://api.deezer.com/search?q=$enc&limit=20')),
          http.get(
              Uri.parse('https://api.deezer.com/search/album?q=$enc&limit=15')),
        ]);
        if (!mounted) return;
        setState(() {
          _searchTracks = r[0].statusCode == 200 &&
                  json.decode(r[0].body)['data'] is List
              ? _parseTracks(json.decode(r[0].body)['data'], 'Pesquisa')
              : [];
          _searchAlbums = r[1].statusCode == 200 &&
                  json.decode(r[1].body)['data'] is List
              ? (json.decode(r[1].body)['data'] as List)
                  .where((e) => '${e['title'] ?? ''}'.trim().isNotEmpty)
                  .map((e) => KMCollectionItem(
                        id: '${e['id'] ?? ''}',
                        title: '${e['title']}'.trim(),
                        subtitle: '${e['artist']?['name'] ?? 'Álbum'}'.trim(),
                        coverUrl:
                            '${e['cover_medium'] ?? e['cover_big'] ?? ''}',
                        type: KMCollectionType.album,
                        tracklistUrl: e['tracklist']?.toString(),
                      ))
                  .toList()
              : [];
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _playAt(List<KMTrack> list, int idx, {String? title}) async {
    if (idx < 0 || idx >= list.length) return;
    final t = list[idx];
    setState(() {
      _queue = list;
      _queueIdx = idx;
      _current = t;
      if (title != null && title.isNotEmpty) _queueTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _expanded = false;
      _dragMs = 0;
    });

    await _vc?.dispose();
    _vc = null;

    try {
      var vid = t.youtubeVideoId;
      if (vid == null || vid.isEmpty) {
        final res = await _yt.search.search('${t.title} ${t.artist} official');
        if (res.isNotEmpty) {
          vid = res.first.id.value;
          t.youtubeVideoId = vid;
        }
      }
      if (vid != null && vid.isNotEmpty) {
        final man = await _yt.videos.streamsClient.getManifest(vid);
        final ctrl = VideoPlayerController.networkUrl(
            Uri.parse(man.muxed.withHighestBitrate().url.toString()));
        _vc = ctrl;
        ctrl.addListener(() {
          if (mounted && _vc == ctrl && !_dragging) setState(() {});
        });
        await ctrl.initialize();
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingPlayer = false);
  }

  void _closePlayer() async {
    await _vc?.dispose();
    if (mounted) {
      setState(() {
        _vc = null;
        _current = null;
        _queue = [];
        _queueIdx = -1;
        _queueTitle = '';
        _loadingPlayer = false;
        _minimized = false;
        _expanded = false;
      });
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _bgCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    _vc?.dispose();
    _yt.close();
    super.dispose();
  }

  Widget _shelfRow({
    required String title,
    required List<KMCollectionItem> items,
    required bool tv,
    bool circle = false,
    bool favAlbum = false,
    bool autofocusFirst = false,
  }) {
    final w = tv ? 192.0 : 146.0;
    final art = tv ? 172.0 : 130.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Row(
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 20 : 17.5,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: Colors.white54, size: 22),
            ],
          ),
        ),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(16)),
            child: const Text('A carregar...',
                style: TextStyle(color: Colors.white54, fontSize: 13)),
          )
        else
          SizedBox(
            height: art + 62,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 16),
                  child: Column(
                    crossAxisAlignment: circle
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: art,
                        height: art,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _FocusableCard(
                                autofocus: autofocusFirst && i == 0,
                                radius: circle ? art / 2 : 16,
                                onTap: () => _openCollection(it),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      circle ? art / 2 : 15),
                                  child: Image.network(
                                    it.coverUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: const Color(0xFF1E1B29),
                                      child: const Icon(
                                          Icons.music_note_rounded,
                                          color: kPinkSoft,
                                          size: 34),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (favAlbum && it.type == KMCollectionType.album)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: _heartBtn(
                                  _isFavAlbum(it),
                                  () => _toggleFavAlbum(it),
                                  size: 18,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              circle ? TextAlign.center : TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                      if (it.subtitle.isNotEmpty)
                        Text(it.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign:
                                circle ? TextAlign.center : TextAlign.start,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 11)),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _trackList({
    required String title,
    required List<KMTrack> tracks,
    required bool tv,
    required String queueTitle,
    bool compact = false,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? (tv ? 18 : 16) : (tv ? 21 : 18.5),
                            fontWeight: FontWeight.w800)),
                    Text('${tracks.length} músicas',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ),
              if (tracks.isNotEmpty)
                _FocusableCard(
                  radius: 24,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                        color: kPinkPrimary,
                        borderRadius: BorderRadius.circular(24)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_arrow_rounded,
                            color: Colors.white, size: 18),
                        SizedBox(width: 4),
                        Text('Tocar tudo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (tracks.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: kCardDark, borderRadius: BorderRadius.circular(16)),
              child: const Text('Sem músicas disponíveis.',
                  style: TextStyle(color: Colors.white54, fontSize: 13)),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (_, i) {
                final t = tracks[i];
                final playing = _current == t;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _FocusableCard(
                    radius: 14,
                    isSelected: playing,
                    onTap: () => _playAt(tracks, i, title: queueTitle),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: playing ? const Color(0xFF241420) : kCardDark,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text('${i + 1}',
                                style: TextStyle(
                                    color:
                                        playing ? kPinkPrimary : Colors.white38,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13)),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(t.coverUrl,
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                    width: 50,
                                    height: 50,
                                    color: Colors.white12)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: playing ? kPinkSoft : Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14)),
                                Text(t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                              ],
                            ),
                          ),
                          _heartBtn(_isFavTrack(t), () => _toggleFavTrack(t)),
                          const SizedBox(width: 8),
                          Icon(
                            playing
                                ? Icons.equalizer_rounded
                                : Icons.play_circle_fill_rounded,
                            size: 26,
                            color: playing ? kPinkPrimary : kPinkSoft,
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

  Widget _chartsView(bool tv) {
    final visible = _genreFilter == 'all'
        ? _genreSections
        : _genreSections.where((g) => g.id == _genreFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshingCharts)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(
                minHeight: 2,
                color: kPinkPrimary,
                backgroundColor: Colors.white12),
          ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final chip in [
                {'id': 'all', 'name': 'Todos os Géneros'},
                ..._genres,
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FocusableCard(
                    autofocus: tv && chip['id'] == 'all',
                    radius: 20,
                    isSelected: _genreFilter == chip['id'],
                    onTap: () =>
                        setState(() => _genreFilter = chip['id']!),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: _genreFilter == chip['id']
                            ? kPinkPrimary
                            : kCardDark,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(chip['name']!,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _shelfRow(
            title: 'Recomendações · Playlists',
            items: _playlists,
            tv: tv),
        const SizedBox(height: 24),
        _shelfRow(
            title: 'Artistas em Alta',
            items: _artists,
            tv: tv,
            circle: true),
        const SizedBox(height: 24),
        _shelfRow(
            title: 'Álbuns Recomendados',
            items: _albums,
            tv: tv,
            favAlbum: true),
        if (visible.isEmpty) ...[
          const SizedBox(height: 26),
          _trackList(
              title: 'Mais Tocadas',
              tracks: _topTracks,
              tv: tv,
              queueTitle: 'Mais Tocadas'),
        ] else
          for (final g in visible)
            Container(
              margin: const EdgeInsets.only(top: 26),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kCardDark.withOpacity(0.88),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kPinkSoft.withOpacity(0.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                          width: 4,
                          height: 20,
                          decoration: BoxDecoration(
                              color: kPinkPrimary,
                              borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 10),
                      Text(g.name,
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: tv ? 20 : 18,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _shelfRow(
                      title: 'Recomendações · ${g.name}',
                      items: g.recommendations,
                      tv: tv,
                      favAlbum: true),
                  const SizedBox(height: 18),
                  _trackList(
                      title: 'Mais Tocadas · ${g.name}',
                      tracks: g.topTracks,
                      tv: tv,
                      queueTitle: 'Mais Tocadas · ${g.name}',
                      compact: true),
                ],
              ),
            ),
      ],
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs, double h, double ar) {
    final t = _current!;
    final effH = _expanded
        ? (MediaQuery.of(ctx).size.height * 0.56).clamp(280.0, 560.0)
        : h;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _FocusableCard(
                autofocus: tv,
                radius: 20,
                onTap: () => setState(() => _minimized = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.minimize_rounded,
                          color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text('Diminuir',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    _queueTitle.isNotEmpty ? _queueTitle : t.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ),
              _FocusableCard(
                radius: 20,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color:
                          _expanded ? kPinkPrimary.withOpacity(0.28) : kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(_expanded ? 'Normal' : 'Expandir',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                  height: effH,
                  child: Center(
                    child: _loadingPlayer || !ready
                        ? const CircularProgressIndicator(color: kPinkPrimary)
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: AspectRatio(
                                aspectRatio: ar, child: VideoPlayer(_vc!)),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(t.coverUrl,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                              width: 44, height: 44, color: Colors.white12)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14)),
                          Text(t.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                        ],
                      ),
                    ),
                    _heartBtn(_isFavTrack(t), () => _toggleFavTrack(t)),
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded,
                          color: Colors.white),
                      onPressed: _queueIdx > 0
                          ? () => _playAt(_queue, _queueIdx - 1)
                          : null,
                    ),
                    IconButton(
                      icon: Icon(
                        ready && _vc!.value.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        color: kPinkPrimary,
                        size: 34,
                      ),
                      onPressed: !ready
                          ? null
                          : () async {
                              if (_vc!.value.isPlaying) {
                                await _vc!.pause();
                              } else {
                                await _vc!.play();
                              }
                              if (mounted) setState(() {});
                            },
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next_rounded,
                          color: Colors.white),
                      onPressed: _queueIdx < _queue.length - 1
                          ? () => _playAt(_queue, _queueIdx + 1)
                          : null,
                    ),
                  ],
                ),
                if (ready && durMs > 0)
                  Row(
                    children: [
                      Text(_fmt(Duration(milliseconds: posMs.round())),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11)),
                      Expanded(
                        child: Slider(
                          activeColor: kPinkPrimary,
                          inactiveColor: Colors.white24,
                          min: 0,
                          max: maxMs,
                          value: posMs,
                          onChangeStart: (v) => setState(() {
                            _dragging = true;
                            _dragMs = v;
                          }),
                          onChanged: (v) => setState(() => _dragMs = v),
                          onChangeEnd: (v) async {
                            await _vc!.seekTo(Duration(milliseconds: v.round()));
                            if (mounted) setState(() => _dragging = false);
                          },
                        ),
                      ),
                      Text(_fmt(Duration(milliseconds: durMs)),
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 11)),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView.builder(
              itemCount: _queue.length,
              itemBuilder: (_, i) {
                final item = _queue[i];
                final act = i == _queueIdx;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _FocusableCard(
                    radius: 14,
                    isSelected: act,
                    onTap: () => _playAt(_queue, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: act ? const Color(0xFF241420) : kCardDark,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                              width: 24,
                              child: Text('${i + 1}',
                                  style: TextStyle(
                                      color:
                                          act ? kPinkPrimary : Colors.white38,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: act ? kPinkSoft : Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5)),
                          ),
                          Icon(
                              act
                                  ? Icons.equalizer_rounded
                                  : Icons.play_arrow_rounded,
                              color: act ? kPinkPrimary : kPinkSoft),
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

  Widget _miniPlayer(bool tv, bool ready, int durMs, double maxMs, double posMs,
      double ar) {
    final t = _current!;
    final playing = ready && _vc!.value.isPlaying;
    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 28 : 14, 4, tv ? 28 : 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1A1422).withOpacity(0.95),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kPinkPrimary.withOpacity(0.42)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: SizedBox(
                          width: t.isShort ? 44 : 70,
                          height: 48,
                          child: !_loadingPlayer && ready
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                      width: ar * 48,
                                      height: 48,
                                      child: VideoPlayer(_vc!)),
                                )
                              : Image.network(t.coverUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _minimized = false),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 11.5)),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kPinkSoft),
                        onPressed: !ready
                            ? null
                            : () async {
                                if (_vc!.value.isPlaying) {
                                  await _vc!.pause();
                                } else {
                                  await _vc!.play();
                                }
                                if (mounted) setState(() {});
                              },
                      ),
                      IconButton(
                        icon: const Icon(Icons.open_in_full_rounded,
                            color: Colors.white, size: 18),
                        onPressed: () => setState(() {
                          _minimized = false;
                          _expanded = true;
                        }),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white60, size: 18),
                        onPressed: _closePlayer,
                      ),
                    ],
                  ),
                ),
                LinearProgressIndicator(
                  value: durMs > 0 ? (posMs / maxMs).clamp(0.0, 1.0) : 0.0,
                  minHeight: 3,
                  backgroundColor: Colors.white12,
                  valueColor: const AlwaysStoppedAnimation<Color>(kPinkPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tv = MediaQuery.of(context).size.width > 700;
    final short = _current?.isShort ?? false;
    final ar = short ? 9 / 16 : 16 / 9;
    final h = tv ? (short ? 320.0 : 250.0) : (short ? 230.0 : 185.0);
    final ready = _vc != null && _vc!.value.isInitialized;
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final palette = _current != null
        ? _paletteForSeed('${_current!.title}__${_current!.artist}')
        : (_tab == 0 && _visibleShorts.isNotEmpty)
            ? _paletteForSeed(
                '${_visibleShorts.first.title}__${_visibleShorts.first.artist}')
            : _paletteForSeed('km_tab_$_tab');

    return Scaffold(
      bottomNavigationBar: tv
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _tab,
              onTap: _selectTab,
              backgroundColor: const Color(0xFF070609),
              selectedItemColor: kPinkPrimary,
              unselectedItemColor: Colors.white54,
              items: const [
                BottomNavigationBarItem(
                    icon: Icon(Icons.home_rounded), label: 'Início'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.leaderboard_rounded), label: 'Charts'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.search_rounded), label: 'Pesquisa'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.favorite_rounded), label: 'Favoritos'),
              ],
            ),
      body: _DynamicBg(
        palette: palette,
        motion: _bgCtrl,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    EdgeInsets.fromLTRB(24, tv ? 18 : 14, 24, tv ? 10 : 12),
                child: tv
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildKMEmblem(
                                    size: 48, avatarUrl: _channelAvatar),
                                const SizedBox(width: 10),
                                Text('MUSIC · SHORTS · LYRICS',
                                    style: TextStyle(
                                        color: kPinkSoft.withOpacity(0.76),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.5)),
                              ],
                            ),
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: kGlassPill,
                                  borderRadius: BorderRadius.circular(32),
                                  border: Border.all(
                                      color: kPinkSoft.withOpacity(0.22)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final e in [
                                      'Início',
                                      'Charts',
                                      'Pesquisa',
                                      'Favoritos'
                                    ].asMap().entries)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 3),
                                        child: _FocusableCard(
                                          radius: 24,
                                          isSelected: _tab == e.key,
                                          onTap: () => _selectTab(e.key),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: _tab == e.key
                                                  ? kPinkPrimary.withOpacity(0.24)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                            ),
                                            child: Text(e.value,
                                                style: TextStyle(
                                                    color: _tab == e.key
                                                        ? Colors.white
                                                        : Colors.white70,
                                                    fontSize: 13.5,
                                                    fontWeight: _tab == e.key
                                                        ? FontWeight.w700
                                                        : FontWeight.w500)),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 6),
                                    _subscribeBtn(() => launchUrl(
                                        Uri.parse(kSubscribeUrl),
                                        mode: LaunchMode.externalApplication)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          _buildKMEmblem(size: 42, avatarUrl: _channelAvatar),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('MUSIC · SHORTS · LYRICS',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: kPinkSoft.withOpacity(0.76),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5)),
                          ),
                          _subscribeBtn(
                              () => launchUrl(Uri.parse(kSubscribeUrl),
                                  mode: LaunchMode.externalApplication),
                              compact: true),
                        ],
                      ),
              ),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: kPinkPrimary))
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1280),
                          child: (_current != null && !_minimized)
                              ? _playerView(
                                  context, tv, ready, durMs, maxMs, posMs, h, ar)
                              : SingleChildScrollView(
                                  controller: _scrollCtrl,
                                  physics: const BouncingScrollPhysics(),
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 12, 24, 28),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_tab == 0) ...[
                                        Text(
                                            'Shorts Mais Recentes (${_visibleShorts.length})',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: tv ? 22 : 19,
                                                fontWeight: FontWeight.w800)),
                                        const SizedBox(height: 14),
                                        GridView.builder(
                                          shrinkWrap: true,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          itemCount: _visibleShorts.length,
                                          gridDelegate:
                                              SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: tv ? 4 : 2,
                                            crossAxisSpacing: 14,
                                            mainAxisSpacing: 16,
                                            childAspectRatio: tv ? 0.72 : 0.68,
                                          ),
                                          itemBuilder: (_, i) {
                                            final s = _visibleShorts[i];
                                            final play = _current == s;
                                            return _FocusableCard(
                                              autofocus: tv && i == 0,
                                              radius: 18,
                                              isSelected: play,
                                              onTap: () => _playAt(
                                                  _visibleShorts, i,
                                                  title: 'Shorts Mais Recentes'),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(17),
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    Image.network(s.coverUrl,
                                                        fit: BoxFit.cover,
                                                        errorBuilder: (_, __,
                                                                ___) =>
                                                            Container(
                                                                color:
                                                                    kCardDark)),
                                                    Container(
                                                      decoration: BoxDecoration(
                                                        gradient: LinearGradient(
                                                          begin: Alignment
                                                              .topCenter,
                                                          end: Alignment
                                                              .bottomCenter,
                                                          colors: [
                                                            Colors.transparent,
                                                            Colors.black
                                                                .withOpacity(
                                                                    0.86),
                                                          ],
                                                          stops: const [
                                                            0.45,
                                                            1.0
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    Positioned(
                                                      left: 12,
                                                      right: 12,
                                                      bottom: 12,
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(s.title,
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800)),
                                                          Text(s.artist,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: const TextStyle(
                                                                  color: Colors
                                                                      .white70,
                                                                  fontSize:
                                                                      11)),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                      if (_tab == 1) _chartsView(tv),
                                      if (_tab == 2)
                                        Container(
                                          padding: const EdgeInsets.all(20),
                                          decoration: BoxDecoration(
                                              color: kCardDark,
                                              borderRadius:
                                                  BorderRadius.circular(18)),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              TextField(
                                                autofocus: tv,
                                                controller: _searchCtrl,
                                                style: const TextStyle(
                                                    color: Colors.white),
                                                onChanged: _onSearchChanged,
                                                decoration: InputDecoration(
                                                  hintText:
                                                      'Pesquisar música, artista ou álbum',
                                                  prefixIcon: const Icon(
                                                      Icons.search,
                                                      color: kPinkSoft),
                                                  filled: true,
                                                  fillColor:
                                                      const Color(0xFF1F1C29),
                                                  border: OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              30),
                                                      borderSide:
                                                          BorderSide.none),
                                                ),
                                              ),
                                              if (_searching)
                                                const Padding(
                                                  padding: EdgeInsets.all(20),
                                                  child: Center(
                                                      child:
                                                          CircularProgressIndicator(
                                                              color:
                                                                  kPinkPrimary)),
                                                )
                                              else ...[
                                                if (_searchAlbums.isNotEmpty) ...[
                                                  const SizedBox(height: 20),
                                                  _shelfRow(
                                                      title: 'Álbuns',
                                                      items: _searchAlbums,
                                                      tv: tv,
                                                      favAlbum: true),
                                                ],
                                                if (_searchTracks
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 22),
                                                  _trackList(
                                                      title: 'Músicas',
                                                      tracks: _searchTracks,
                                                      tv: tv,
                                                      queueTitle: 'Pesquisa'),
                                                ],
                                              ],
                                            ],
                                          ),
                                        ),
                                      if (_tab == 3) ...[
                                        _shelfRow(
                                            title: 'Álbuns Favoritos',
                                            items: _favAlbums,
                                            tv: tv,
                                            favAlbum: true,
                                            autofocusFirst:
                                                tv && _favAlbums.isNotEmpty),
                                        const SizedBox(height: 24),
                                        _trackList(
                                            title: 'Músicas Favoritas',
                                            tracks: _favTracks,
                                            tv: tv,
                                            queueTitle: 'Favoritos'),
                                      ],
                                    ],
                                  ),
                                ),
                        ),
                      ),
              ),
              if (_current != null && _minimized)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: _miniPlayer(tv, ready, durMs, maxMs, posMs, ar),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
