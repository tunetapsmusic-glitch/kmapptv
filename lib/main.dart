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

const Color kBluePrimary = Color(0xFF00A8FF);
const Color kBlueSoft = Color(0xFF66D1FF);
const Color kBlueDeep = Color(0xFF004E92);
const Color kAmoledBlack = Color(0xFF000000);
const Color kCardDark = Color(0xFF090C12);
const Color kGlassPill = Color(0xCC0B1320);
const String kSubscribeUrl =
    'https://www.youtube.com/@kmmusichits?sub_confirmation=1';

enum KMCollectionType { playlist, artist, album }

class KMTrack {
  final String title;
  final String artist;
  final String coverUrl;
  final bool isShort;
  final String category;
  String? youtubeVideoId;

  KMTrack({
    required this.title,
    required this.artist,
    required this.coverUrl,
    required this.isShort,
    this.category = 'Chart',
    this.youtubeVideoId,
  });

  String get favKey =>
      '${title.toLowerCase().trim()}__${artist.toLowerCase().trim()}';

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        'coverUrl': coverUrl,
        'isShort': isShort,
        'category': category,
        'youtubeVideoId': youtubeVideoId,
      };

  factory KMTrack.fromJson(Map j) => KMTrack(
        title: (j['title'] ?? '').toString(),
        artist: (j['artist'] ?? '').toString(),
        coverUrl: (j['coverUrl'] ?? '').toString(),
        isShort: j['isShort'] == true,
        category: (j['category'] ?? 'Chart').toString(),
        youtubeVideoId: j['youtubeVideoId']?.toString(),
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

  String get favKey =>
      '${type.name}__${id.trim()}__${title.toLowerCase().trim()}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'coverUrl': coverUrl,
        'type': type.name,
        'tracklistUrl': tracklistUrl,
      };

  factory KMCollectionItem.fromJson(Map j) {
    final raw = (j['type'] ?? 'playlist').toString();
    final t = KMCollectionType.values.firstWhere(
      (x) => x.name == raw,
      orElse: () => KMCollectionType.playlist,
    );
    return KMCollectionItem(
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      subtitle: (j['subtitle'] ?? '').toString(),
      coverUrl: (j['coverUrl'] ?? '').toString(),
      type: t,
      tracklistUrl: j['tracklistUrl']?.toString(),
    );
  }
}

class KMTopicBlock {
  final String id;
  final String name;
  final List<KMTrack> tracks;
  final List<KMCollectionItem> collections;

  KMTopicBlock({
    required this.id,
    required this.name,
    required this.tracks,
    required this.collections,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'tracks': tracks.map((e) => e.toJson()).toList(),
        'collections': collections.map((e) => e.toJson()).toList(),
      };

  factory KMTopicBlock.fromJson(Map j) => KMTopicBlock(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        tracks: ((j['tracks'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTrack.fromJson(e))
            .toList(),
        collections: ((j['collections'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMCollectionItem.fromJson(e))
            .toList(),
      );
}

class _Cache {
  static Map<String, dynamic> _mem = {};
  static Future<void> _ioQueue = Future.value();

  Future<File?> _file() async {
    try {
      final d = Directory('${Directory.systemTemp.path}/km_cache');
      if (!await d.exists()) await d.create(recursive: true);
      return File('${d.path}/store.json');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> read() async {
    if (_mem.isNotEmpty) {
      return Map<String, dynamic>.from(_mem);
    }
    try {
      final f = await _file();
      if (f != null && await f.exists()) {
        final txt = await f.readAsString();
        if (txt.trim().isNotEmpty) {
          final dec = json.decode(txt);
          if (dec is Map) {
            _mem = Map<String, dynamic>.from(dec);
            return Map<String, dynamic>.from(_mem);
          }
        }
      }
    } catch (_) {}
    return Map<String, dynamic>.from(_mem);
  }

  Future<void> write(Map<String, dynamic> patch) {
    _mem.addAll(patch);
    final snapshot = Map<String, dynamic>.from(_mem);
    _ioQueue = _ioQueue.then((_) async {
      try {
        final f = await _file();
        if (f != null) {
          await f.writeAsString(json.encode(snapshot), flush: true);
        }
      } catch (_) {}
    });
    return _ioQueue;
  }
}

List<Color> _bluePalette(String seed) {
  const list = [
    [Color(0xFF00A8FF), Color(0xFF0052D4), Color(0xFF041326)],
    [Color(0xFF00C6FF), Color(0xFF0072FF), Color(0xFF031021)],
    [Color(0xFF38BDF8), Color(0xFF1D4ED8), Color(0xFF051229)],
    [Color(0xFF0284C7), Color(0xFF0F172A), Color(0xFF000814)],
  ];
  if (seed.trim().isEmpty) return list.first;
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return list[h % list.length];
}

class _AudioWaveBars extends StatelessWidget {
  final Animation<double> anim;
  final bool playing;
  final int bars;
  final double height;

  const _AudioWaveBars({
    required this.anim,
    required this.playing,
    this.bars = 5,
    this.height = 18,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      builder: (_, __) {
        final phase = anim.value * 2 * math.pi * 3;
        return SizedBox(
          height: height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(bars, (i) {
              final factor = playing
                  ? (0.32 + 0.68 * ((math.sin(phase + i * 0.9) + 1) / 2))
                  : 0.25;
              return Container(
                width: 3,
                height: (height * factor).clamp(4.0, height),
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [kBlueDeep, kBluePrimary, kBlueSoft],
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

class _TopCenterStatus extends StatelessWidget {
  final int stage;
  final String greetingText;

  const _TopCenterStatus({
    required this.stage,
    required this.greetingText,
  });

  @override
  Widget build(BuildContext context) {
    final text = stage == 0
        ? greetingText
        : (stage == 1 ? 'O que vais ouvir hoje?' : '');
    if (text.isEmpty) return const SizedBox.shrink();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: Text(
        text,
        key: ValueKey('intro_stage_$stage'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: stage == 0 ? Colors.white : kBlueSoft,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Widget _logoBadge({double size = 42}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: kAmoledBlack,
      border: Border.all(color: kBlueSoft.withOpacity(0.75), width: 1.5),
      boxShadow: [
        BoxShadow(
          color: kBluePrimary.withOpacity(0.35),
          blurRadius: 12,
        ),
      ],
    ),
    child: Center(
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [Colors.white, Color(0xFFD9F3FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bounds),
        child: Text(
          'KM',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.38,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            shadows: [
              Shadow(
                color: kBluePrimary.withOpacity(0.85),
                blurRadius: 8,
                offset: Offset.zero,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _AmoledBlueBg extends StatelessWidget {
  final List<Color> colors;
  final Animation<double> anim;
  final Widget child;
  const _AmoledBlueBg(
      {required this.colors, required this.anim, required this.child});

  @override
  Widget build(BuildContext context) {
    final c1 = colors.isNotEmpty ? colors[0] : kBluePrimary;
    final c2 = colors.length > 1 ? colors[1] : kBlueDeep;
    final c3 = colors.length > 2 ? colors[2] : const Color(0xFF041326);
    return AnimatedBuilder(
      animation: anim,
      builder: (_, __) {
        final a = anim.value * 2 * math.pi;
        return Container(
          color: kAmoledBlack,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c3.withOpacity(0.78), kAmoledBlack],
                      stops: const [0.0, 0.68],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment(
                        0.45 * math.cos(a), -0.55 + 0.25 * math.sin(a)),
                    child: Container(
                      width: 500,
                      height: 500,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                            colors: [c1.withOpacity(0.24), Colors.transparent]),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment(
                        -0.45 * math.sin(a * 0.8), 0.25 * math.cos(a * 0.8)),
                    child: Container(
                      width: 520,
                      height: 520,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                            colors: [c2.withOpacity(0.26), Colors.transparent]),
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

class _CardBtn extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool active;
  final double radius;
  final bool autofocus;

  const _CardBtn({
    required this.child,
    required this.onTap,
    this.active = false,
    this.radius = 16,
    this.autofocus = false,
  });

  @override
  State<_CardBtn> createState() => _CardBtnState();
}

class _CardBtnState extends State<_CardBtn> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focus = f);
        if (f && mounted) {
          Scrollable.ensureVisible(context,
              duration: const Duration(milliseconds: 140), alignment: 0.35);
        }
      },
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent &&
            (ev.logicalKey == LogicalKeyboardKey.select ||
                ev.logicalKey == LogicalKeyboardKey.enter ||
                ev.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedScale(
        scale: _focus ? 1.03 : 1.0,
        duration: const Duration(milliseconds: 130),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: _focus
                    ? kBlueSoft
                    : (widget.active
                        ? kBluePrimary
                        : kBlueSoft.withOpacity(0.2)),
                width: _focus ? 2.2 : (widget.active ? 1.8 : 1.0),
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

Widget _heart(bool fav, VoidCallback onTap, {double size = 20}) => _CardBtn(
      radius: 20,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: kAmoledBlack.withOpacity(0.65), shape: BoxShape.circle),
        child: Icon(
          fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: size,
          color: fav ? kBluePrimary : Colors.white70,
        ),
      ),
    );

Widget _subBtn(VoidCallback onTap, {bool compact = false}) => Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 11 : 14, vertical: compact ? 6 : 8),
          decoration: BoxDecoration(
            gradient:
                const LinearGradient(colors: [kBlueDeep, Color(0xFF091B36)]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: kBlueSoft.withOpacity(0.65)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 18 : 22,
                height: compact ? 14 : 16,
                decoration: BoxDecoration(
                  gradient:
                      const LinearGradient(colors: [kBluePrimary, kBlueSoft]),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    size: 12, color: kAmoledBlack),
              ),
              const SizedBox(width: 6),
              Text('Subscreve',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 12 : 13,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );

Widget _tvExitBtn(VoidCallback onTap) => _CardBtn(
      radius: 22,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: kCardDark,
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.power_settings_new_rounded,
                color: kBlueSoft, size: 16),
            SizedBox(width: 5),
            Text('Sair',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ],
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
        scaffoldBackgroundColor: kAmoledBlack,
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: kBluePrimary,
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
  static const _batch = 8;

  // Playlists oficiais do YouTube Music (usadas em "Músicas em Alta")
  static const _officialTopPlaylistId =
      'RDCLAK5uy_nhWPsiJmKTuV7R_p1N3I9Xzs82i4GHTpY';
  static const _officialTrendingPlaylistId =
      'RDCLAK5uy_lBNUteBRencHzKelu5iDHwLF6mYqjL-JU';

  // Playlists pesquisadas diretamente na API pública do Deezer.
  static const _chartSections = [
    {'id':'global50','name':'Top 50 Global','query':'Top 50 Global'},
    {'id':'portugal50','name':'Top 50 Portugal','query':'Top 50 Portugal'},
    {'id':'viralglobal','name':'Viral 50 Global','query':'Viral 50'},
    {'id':'todayhits','name':"Today's Top Hits",'query':"Today's Top Hits"},
    {'id':'newmusic','name':'New Music Friday','query':'New Music Friday'},
    {'id':'pop','name':'Pop Rising','query':'Pop Rising'},
    {'id':'dance','name':'Dance & Electronic','query':'Dance Electronic Hits'},
    {'id':'hiphop','name':'Hip-Hop','query':'Rap Hip Hop Hits'},
  ];

  // Aba Início: playlists do YouTube Music por pesquisa
  static const _homeSections = [
    {'id': 'new', 'name': 'Novos Lançamentos', 'q': 'new releases'},
    {'id': 'pop', 'name': 'Êxitos Pop', 'q': 'pop hits'},
    {'id': '80s', 'name': 'Anos 80', 'q': '80s hits'},
    {'id': '90s', 'name': 'Anos 90', 'q': '90s hits'},
  ];

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final _cache = _Cache();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  late final AnimationController _anim;
  Timer? _searchTimer;
  Timer? _stageTimer;

  final Map<String, String> _idCache = {};
  final Map<String, String> _streamCache = {};
  final List<KMTrack> _heardTracks = [];

  List<KMTrack> _allShorts = [];
  List<KMTrack> _shorts = [];
  List<KMTrack> _trendingTracks = [];
  List<KMCollectionItem> _featuredPlaylists = [];
  List<KMCollectionItem> _featuredArtists = [];
  List<KMTopicBlock> _blocks = [];
  List<KMTopicBlock> _homeBlocks = [];
  List<KMCollectionItem> _homeAlbums = [];
  List<KMTrack> _searchTracks = [];
  List<KMCollectionItem> _searchAlbums = [];

  final List<KMTrack> _favTracks = [];
  final List<KMCollectionItem> _favAlbums = [];

  List<KMTrack> _queue = [];
  KMCollectionItem? _activeCollection;
  int _qIdx = -1;
  String _qTitle = '';
  int _playSeq = 0;

  int _introStage = 0;
  late String _greetingText;

  bool _loading = true;
  bool _refreshing = false;
  bool _homeLoading = false;
  bool _loadingMore = false;
  bool _searching = false;
  bool _loadingPlayer = false;
  bool _dragging = false;
  bool _minimized = false;
  bool _fullscreenMode = false;
  double _dragMs = 0;
  int _tab = 0;

  VideoPlayerController? _vc;
  KMTrack? _cur;

  @override
  void initState() {
    super.initState();
    _greetingText = _computeLocalGreeting();
    _stageTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      setState(() => _introStage = 1);
      _stageTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _introStage = 2);
      });
    });
    _anim = AnimationController(
        vsync: this, duration: const Duration(seconds: 12))
      ..repeat();
    _scrollCtrl.addListener(_onScroll);
    _boot();
  }

  String _computeLocalGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Bom dia!';
    return 'Boa noite!';
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  String _cleanShortTitle(String rawTitle, String fallbackArtist, int index) {
    final t = _decodeHtmlEntities(rawTitle).trim();
    final looksLikeId = RegExp(r'^[A-Za-z0-9_-]{10,12}$').hasMatch(t);
    if (t.isEmpty || looksLikeId) {
      return '$fallbackArtist · Short #${index + 1}';
    }
    return t;
  }

  String _cleanVideoTitle(String rawTitle) {
    return _decodeHtmlEntities(rawTitle).trim();
  }

  String _splitArtistFromTitle(String rawTitle, String fallbackAuthor) {
    final clean = _cleanVideoTitle(rawTitle);
    for (final sep in [' - ', ' – ', ' — ', ' | ']) {
      final idx = clean.indexOf(sep);
      if (idx > 0 && idx < clean.length - 1) {
        final left = clean.substring(0, idx).trim();
        if (left.isNotEmpty) return left;
      }
    }
    final author = _decodeHtmlEntities(fallbackAuthor).trim();
    return author.isNotEmpty ? author : 'YouTube';
  }

  Future<void> _boot() async {
    final s = await _cache.read();
    final hasCachedData = s.isNotEmpty;
    if (hasCachedData && mounted) {
      setState(() {
        _favTracks
          ..clear()
          ..addAll(((s['favTracks'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => KMTrack.fromJson(e)));
        _favAlbums
          ..clear()
          ..addAll(((s['favAlbums'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => KMCollectionItem.fromJson(e)));
        _heardTracks
          ..clear()
          ..addAll(((s['heardTracks'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => KMTrack.fromJson(e)));
        if (s['idCache'] is Map) {
          for (final entry in (s['idCache'] as Map).entries) {
            final k = entry.key?.toString() ?? '';
            final v = entry.value?.toString() ?? '';
            if (k.isNotEmpty && v.isNotEmpty) _idCache[k] = v;
          }
        }
        if (s['streamCache'] is Map) {
          for (final entry in (s['streamCache'] as Map).entries) {
            final k = entry.key?.toString() ?? '';
            final v = entry.value?.toString() ?? '';
            if (k.isNotEmpty && v.isNotEmpty) _streamCache[k] = v;
          }
        }
        final sh = ((s['shorts'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTrack.fromJson(e))
            .toList();
        if (sh.isNotEmpty) {
          _allShorts = sh;
          _shorts = sh.sublist(0, sh.length < _batch ? sh.length : _batch);
        }
        _featuredPlaylists = ((s['playlists'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMCollectionItem.fromJson(e))
            .toList();
        _featuredArtists = ((s['artists'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMCollectionItem.fromJson(e))
            .toList();
        _trendingTracks = ((s['trending'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTrack.fromJson(e))
            .toList();
        _blocks = ((s['blocks'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTopicBlock.fromJson(e))
            .toList();
        _homeBlocks = ((s['homeBlocks'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTopicBlock.fromJson(e))
            .toList();
        _homeAlbums = ((s['homeAlbums'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMCollectionItem.fromJson(e))
            .toList();
        _loading = false;
      });
    }
    await _loadAll(showSpin: !hasCachedData);
  }

  Future<void> _loadAll({bool showSpin = false}) async {
    if (showSpin && mounted) setState(() => _loading = true);
    try {
      final shorts = await _fetchShorts().timeout(
        const Duration(seconds: 15), onTimeout: () => <KMTrack>[]);
      await _fetchCharts(save: false).timeout(
        const Duration(seconds: 25), onTimeout: () {});
      if (!mounted) return;
      setState(() {
        if (shorts.isNotEmpty) {
          _allShorts = shorts;
          _shorts = shorts.sublist(0, shorts.length < _batch ? shorts.length : _batch);
        }
        _loading = false;
        _refreshing = false;
      });
      await _saveCatalog();
    } catch (_) {
      if (mounted) setState(() { _loading = false; _refreshing = false; });
    }
  }

  Future<void> _fetchHome() async {
    if (_homeLoading) return;
    if (mounted) setState(() => _homeLoading = true);
    try {
      final blocks = await Future.wait(_homeSections.map((sec) async {
        var cols = <KMCollectionItem>[];
        try {
          cols = await _searchYtMusicCollections(
              sec['q']!, KMCollectionType.playlist,
              limit: 14);
          // remove artistas (UC...) e álbuns (MPREb...) que venham misturados
          cols = cols
              .where((c) =>
                  !c.id.startsWith('UC') && !c.id.startsWith('MPREb'))
              .take(10)
              .toList();
        } catch (_) {}
        return KMTopicBlock(
            id: sec['id']!, name: sec['name']!, tracks: [], collections: cols);
      }));

      var albums = <KMCollectionItem>[];
      try {
        albums = await _searchYtMusicCollections(
            'top albums', KMCollectionType.album,
            limit: 12);
      } catch (_) {}

      if (mounted) {
        setState(() {
          final ok = blocks.where((b) => b.collections.isNotEmpty).toList();
          if (ok.isNotEmpty) _homeBlocks = ok;
          if (albums.isNotEmpty) _homeAlbums = albums;
          _homeLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  Future<List<KMTrack>> _fetchYtPlaylistTracks(
    String playlistId,
    String category, {
    int limit = 12,
  }) async {
    final cleanId = playlistId.trim();
    if (cleanId.isEmpty) return [];

    if (_ytKey.trim().isNotEmpty) {
      try {
        final pr = await http
            .get(Uri.parse(
                'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$cleanId&maxResults=$limit&key=${_ytKey.trim()}'))
            .timeout(const Duration(seconds: 5));
        if (pr.statusCode == 200) {
          final items = (json.decode(pr.body)['items'] as List?) ?? [];
          final list = <KMTrack>[];
          for (final it in items) {
            final sn = (it['snippet'] as Map?) ?? {};
            final vid = sn['resourceId']?['videoId']?.toString().trim() ?? '';
            final rawTitle = '${sn['title'] ?? ''}'.trim();
            if (vid.length != 11 ||
                rawTitle.isEmpty ||
                rawTitle.toLowerCase() == 'private video' ||
                rawTitle.toLowerCase() == 'deleted video') {
              continue;
            }
            final owner =
                '${sn['videoOwnerChannelTitle'] ?? sn['channelTitle'] ?? 'YouTube Music'}'
                    .trim();
            final thumbs = (sn['thumbnails'] as Map?) ?? {};
            final cover =
                '${thumbs['high']?['url'] ?? thumbs['medium']?['url'] ?? thumbs['default']?['url'] ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg'}';
            list.add(KMTrack(
              title: _cleanVideoTitle(rawTitle),
              artist: _splitArtistFromTitle(rawTitle, owner),
              coverUrl: cover,
              isShort: false,
              category: category,
              youtubeVideoId: vid,
            ));
          }
          if (list.isNotEmpty) return list;
        }
      } catch (_) {}
    }

    try {
      final list = <KMTrack>[];
      await for (final v in _yt.playlists
          .getVideos(cleanId)
          .timeout(const Duration(seconds: 6), onTimeout: (s) => s.close())) {
        final vid = v.id.value.trim();
        final rawTitle = v.title.trim();
        if (vid.length != 11 || rawTitle.isEmpty) continue;
        final cover = v.thumbnails.highResUrl.isNotEmpty
            ? v.thumbnails.highResUrl
            : (v.thumbnails.mediumResUrl.isNotEmpty
                ? v.thumbnails.mediumResUrl
                : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg');
        list.add(KMTrack(
          title: _cleanVideoTitle(rawTitle),
          artist: _splitArtistFromTitle(rawTitle, v.author),
          coverUrl: cover,
          isShort: false,
          category: category,
          youtubeVideoId: vid,
        ));
        if (list.length >= limit) break;
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<KMCollectionItem>> _searchYtMusicCollections(
    String query,
    KMCollectionType type, {
    int limit = 6,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    // Consulta direta ao YouTube Music (music.youtube.com) para obter playlists, artistas ou álbuns
    try {
      final suffix = type == KMCollectionType.artist
          ? 'artist'
          : (type == KMCollectionType.album ? 'album' : 'playlist');
      final res = await http
          .post(
            Uri.parse('https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
            },
            body: json.encode({
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': '1.20240101.01.00',
                  'hl': 'pt',
                  'gl': 'PT',
                }
              },
              'query': '$cleanQuery $suffix',
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final out = <KMCollectionItem>[];
        final seenIds = <String>{};

        void walk(dynamic node) {
          if (out.length >= limit) return;
          if (node is Map) {
            final flexCols = node['flexColumns'];
            final navEndpoint = node['navigationEndpoint'];
            final browseEndpoint =
                navEndpoint is Map ? navEndpoint['browseEndpoint'] : null;
            final browseId = browseEndpoint is Map
                ? (browseEndpoint['browseId']?.toString().trim() ?? '')
                : '';

            if (flexCols is List && flexCols.isNotEmpty && browseId.isNotEmpty) {
              String title = '';
              String subtitle = '';
              final firstCol = flexCols[0];
              final firstRenderer = firstCol is Map ? firstCol['musicResponsiveListItemRenderer'] : null;
              final firstFlex = firstRenderer is Map ? firstRenderer['flexColumnOne'] : null;
              final firstText = firstFlex is Map ? firstFlex['text'] : null;
              final firstRun = firstText is Map ? firstText['runs'] : null;
              if (firstRun is List && firstRun.isNotEmpty) {
                title = firstRun.map((r) => r is Map ? '${r['text'] ?? ''}' : '').join().trim();
              }
              if (flexCols.length > 1 && flexCols[1] is Map) {
                final secondRenderer = flexCols[1]['musicResponsiveListItemRenderer'];
                final secondFlex = secondRenderer is Map ? secondRenderer['flexColumnTwo'] : null;
                final secondText = secondFlex is Map ? secondFlex['text'] : null;
                final subRun = secondText is Map ? secondText['runs'] : null;
                if (subRun is List && subRun.isNotEmpty) {
                  subtitle = subRun.map((r) => r is Map ? '${r['text'] ?? ''}' : '').join().trim();
                }
              }
              String cover = '';
              final thumbnail = node['thumbnail'];
              final musicThumbnail = thumbnail is Map ? thumbnail['musicThumbnailRenderer'] : null;
              final thumbnailData = musicThumbnail is Map ? musicThumbnail['thumbnail'] : null;
              final thumbRoot = thumbnailData is Map ? thumbnailData['thumbnails'] : null;
              if (thumbRoot is List && thumbRoot.isNotEmpty) {
                final lastThumb = thumbRoot.last;
                if (lastThumb is Map) {
                  cover = lastThumb['url']?.toString().trim() ?? '';
                }
              }

              final normalizedId =
                  browseId.startsWith('VL') ? browseId.substring(2) : browseId;
              if (title.isNotEmpty &&
                  normalizedId.isNotEmpty &&
                  seenIds.add(normalizedId)) {
                out.add(KMCollectionItem(
                  id: normalizedId,
                  title: _cleanVideoTitle(title),
                  subtitle: subtitle.isNotEmpty
                      ? _cleanVideoTitle(subtitle)
                      : 'YouTube Music',
                  coverUrl: cover,
                  type: type,
                ));
              }
            }

            for (final v in node.values) {
              walk(v);
            }
          } else if (node is List) {
            for (final item in node) {
              walk(item);
            }
          }
        }

        walk(decoded);
        if (out.isNotEmpty) return out;
      }
    } catch (_) {}

    final suffix = type == KMCollectionType.artist
        ? 'artist'
        : (type == KMCollectionType.album ? 'album' : 'playlist');

    // Fallback rápido via YoutubeExplode playlists
    try {
      final res = await _yt.search
          .search('$cleanQuery $suffix', filter: yt.TypeFilters.playlist)
          .timeout(const Duration(seconds: 5));
      final out = <KMCollectionItem>[];
      for (final item in res) {
        if (item is yt.SearchPlaylist) {
          final pid = item.id.value.trim();
          final title = _cleanVideoTitle(item.title);
          if (pid.isEmpty || title.isEmpty) continue;
          final cover = item.thumbnails.highResUrl.isNotEmpty
              ? item.thumbnails.highResUrl
              : (item.thumbnails.mediumResUrl.isNotEmpty
                  ? item.thumbnails.mediumResUrl
                  : item.thumbnails.lowResUrl);
          out.add(KMCollectionItem(
            id: pid,
            title: title,
            subtitle: item.author.trim().isNotEmpty
                ? item.author.trim()
                : 'YouTube Music',
            coverUrl: cover,
            type: type,
          ));
          if (out.length >= limit) break;
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<List<KMTrack>> _searchYtMusicTracks(
    String query, {
    int limit = 12,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];
    try {
      final res = await _yt.search
          .search(cleanQuery)
          .timeout(const Duration(seconds: 5));
      final out = <KMTrack>[];
      for (final v in res) {
        final vid = v.id.value.trim();
        final rawTitle = v.title.trim();
        if (vid.length != 11 || rawTitle.isEmpty) continue;
        final cover = v.thumbnails.highResUrl.isNotEmpty
            ? v.thumbnails.highResUrl
            : (v.thumbnails.mediumResUrl.isNotEmpty
                ? v.thumbnails.mediumResUrl
                : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg');
        out.add(KMTrack(
          title: _cleanVideoTitle(rawTitle),
          artist: _splitArtistFromTitle(rawTitle, v.author),
          coverUrl: cover,
          isShort: false,
          category: 'YouTube Music',
          youtubeVideoId: vid,
        ));
        if (out.length >= limit) break;
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> _deezerGet(
    String path, {Map<String, String>? query}) async {
    try {
      final uri = Uri.https('api.deezer.com', '/$path', query);
      final response = await http.get(uri, headers: const {
        'Accept': 'application/json',
        'User-Agent': 'KM Music/1.0',
      }).timeout(const Duration(seconds: 9));
      if (response.statusCode != 200) return null;
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic> && decoded['error'] == null) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  Future<List<KMCollectionItem>> _searchDeezerPlaylists(
    String query, {int limit = 8}) async {
    final data = await _deezerGet('search/playlist',
        query: {'q': query, 'limit': '$limit'});
    final rows = (data?['data'] as List?) ?? const [];
    final out = <KMCollectionItem>[];
    for (final raw in rows) {
      if (raw is! Map) continue;
      final id = '${raw['id'] ?? ''}';
      final title = '${raw['title'] ?? ''}'.trim();
      if (id.isEmpty || title.isEmpty) continue;
      final creator = (raw['user'] as Map?) ?? const {};
      final cover = '${raw['picture_xl'] ?? raw['picture_big'] ?? raw['picture_medium'] ?? ''}';
      final tracklist = '${raw['tracklist'] ?? 'https://api.deezer.com/playlist/$id/tracks'}';
      out.add(KMCollectionItem(
        id: id,
        title: title,
        subtitle: '${creator['name'] ?? 'Deezer'}',
        coverUrl: cover,
        type: KMCollectionType.playlist,
        tracklistUrl: tracklist,
      ));
    }
    return out;
  }

  Future<List<KMTrack>> _fetchDeezerPlaylistTracks(
    KMCollectionItem item, {int limit = 40}) async {
    final data = await _deezerGet('playlist/${item.id}/tracks',
        query: {'limit': '$limit'});
    final rows = (data?['data'] as List?) ?? const [];
    final out = <KMTrack>[];
    for (final raw in rows) {
      if (raw is! Map || raw['readable'] == false) continue;
      final artist = (raw['artist'] as Map?) ?? const {};
      final album = (raw['album'] as Map?) ?? const {};
      final title = '${raw['title'] ?? ''}'.trim();
      final artistName = '${artist['name'] ?? ''}'.trim();
      if (title.isEmpty) continue;
      final cover = '${album['cover_xl'] ?? album['cover_big'] ?? album['cover_medium'] ?? item.coverUrl}';
      out.add(KMTrack(
        title: title,
        artist: artistName.isEmpty ? item.subtitle : artistName,
        coverUrl: cover,
        isShort: false,
        category: item.title,
      ));
    }
    return out;
  }

  Future<void> _fetchCharts({bool save = true}) async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    try {
      final results = await Future.wait(
        _chartSections.map((section) => _searchDeezerPlaylists(
          section['query']!, limit: 8)),
      );
      final chartData = await _deezerGet('chart/0/tracks',
          query: {'limit': '30'});
      final chartRows = (chartData?['data'] as List?) ?? const [];
      final topTracks = <KMTrack>[];
      for (final raw in chartRows) {
        if (raw is! Map) continue;
        final artist = (raw['artist'] as Map?) ?? const {};
        final album = (raw['album'] as Map?) ?? const {};
        final title = '${raw['title'] ?? ''}'.trim();
        if (title.isEmpty) continue;
        topTracks.add(KMTrack(
          title: title,
          artist: '${artist['name'] ?? 'Deezer'}',
          coverUrl: '${album['cover_xl'] ?? album['cover_big'] ?? album['cover_medium'] ?? ''}',
          isShort: false,
          category: 'Deezer Charts',
        ));
      }

      final blocks = <KMTopicBlock>[];
      final allPlaylists = <KMCollectionItem>[];
      for (var i = 0; i < _chartSections.length; i++) {
        final items = results[i];
        allPlaylists.addAll(items);
        blocks.add(KMTopicBlock(
          id: _chartSections[i]['id']!,
          name: _chartSections[i]['name']!,
          tracks: i == 0 ? topTracks : <KMTrack>[],
          collections: items,
        ));
      }
      final uniquePlaylists = <KMCollectionItem>[];
      final seen = <String>{};
      for (final item in allPlaylists) {
        if (seen.add(item.id)) uniquePlaylists.add(item);
      }
      if (mounted) {
        setState(() {
          _blocks = blocks;
          if (uniquePlaylists.isNotEmpty) _featuredPlaylists = uniquePlaylists;
          if (topTracks.isNotEmpty) _trendingTracks = topTracks;
          _refreshing = false;
        });
      }
      if (save) await _saveCatalog();
    } catch (_) {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _saveCatalog() => _cache.write({
        'shorts': _allShorts.map((e) => e.toJson()).toList(),
        'playlists': _featuredPlaylists.map((e) => e.toJson()).toList(),
        'artists': _featuredArtists.map((e) => e.toJson()).toList(),
        'trending': _trendingTracks.map((e) => e.toJson()).toList(),
        'blocks': _blocks.map((e) => e.toJson()).toList(),
        'homeBlocks': _homeBlocks.map((e) => e.toJson()).toList(),
        'homeAlbums': _homeAlbums.map((e) => e.toJson()).toList(),
      });

  Future<void> _saveFavs() => _cache.write({
        'favTracks': _favTracks.map((e) => e.toJson()).toList(),
        'favAlbums': _favAlbums.map((e) => e.toJson()).toList(),
      });

  Future<void> _savePlaybackCache() => _cache.write({
        'idCache': _idCache,
        'streamCache': _streamCache,
        'heardTracks': _heardTracks.take(40).map((e) => e.toJson()).toList(),
      });

  void _recordHeardTrack(KMTrack t) {
    _heardTracks.removeWhere((x) => x.favKey == t.favKey);
    _heardTracks.insert(0, t);
    if (_heardTracks.length > 40) {
      _heardTracks.removeRange(40, _heardTracks.length);
    }
    unawaited(_savePlaybackCache());
  }

  bool _isFavTrack(KMTrack t) => _favTracks.any((x) => x.favKey == t.favKey);

  void _toggleFavTrack(KMTrack t) {
    setState(() {
      final i = _favTracks.indexWhere((x) => x.favKey == t.favKey);
      if (i >= 0) {
        _favTracks.removeAt(i);
      } else {
        _favTracks.insert(0, t);
      }
    });
    _saveFavs();
  }

  bool _isFavAlbum(KMCollectionItem a) =>
      _favAlbums.any((x) => x.favKey == a.favKey);

  void _toggleFavAlbum(KMCollectionItem a) {
    setState(() {
      final i = _favAlbums.indexWhere((x) => x.favKey == a.favKey);
      if (i >= 0) {
        _favAlbums.removeAt(i);
      } else {
        _favAlbums.insert(0, a);
      }
    });
    _saveFavs();
  }

  void _onScroll() {
    if (_tab != 0 || !_scrollCtrl.hasClients || _loadingMore) return;
    if (_scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 240 &&
        _shorts.length < _allShorts.length) {
      setState(() {
        _loadingMore = true;
        final next = (_shorts.length + _batch).clamp(0, _allShorts.length);
        _shorts = _allShorts.sublist(0, next);
        _loadingMore = false;
      });
    }
  }

  void _selectTab(int idx) {
    setState(() {
      _tab = idx;
      _fullscreenMode = false;
      if (_cur != null) {
        _minimized = true;
      }
    });
    if (idx == 1) _fetchCharts();
  }

  Future<String> _fetchShortTitleFromWatch(String videoId) async {
    try {
      final res = await http
          .get(
            Uri.parse('https://www.youtube.com/watch?v=$videoId'),
            headers: const {'Accept-Language': 'pt-PT,pt;q=0.9,en;q=0.8'},
          )
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final ogMatch = RegExp(
          r'''<meta\s+property=["']og:title["']\s+content=["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(res.body);
        if (ogMatch != null) {
          final cand = _decodeHtmlEntities(ogMatch.group(1) ?? '').trim();
          if (cand.isNotEmpty && cand.toLowerCase() != 'youtube') {
            return cand;
          }
        }
        final titleMatch = RegExp(
          r'<title>([^<]+)</title>',
          caseSensitive: false,
        ).firstMatch(res.body);
        if (titleMatch != null) {
          var cand = _decodeHtmlEntities(titleMatch.group(1) ?? '').trim();
          cand = cand.replaceAll(
              RegExp(r'\s*-\s*YouTube$', caseSensitive: false), '');
          if (cand.isNotEmpty && cand.toLowerCase() != 'youtube') {
            return cand;
          }
        }
      }
    } catch (_) {}
    return '';
  }

  Future<List<KMTrack>> _fetchShorts() async {
    final out = <KMTrack>[];
    if (_ytKey.trim().isNotEmpty) {
      try {
        final r = await http
            .get(Uri.parse(
                'https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet&forHandle=kmmusichits&key=${_ytKey.trim()}'))
            .timeout(const Duration(seconds: 5));
        if (r.statusCode == 200) {
          final items = json.decode(r.body)['items'] as List? ?? [];
          if (items.isNotEmpty) {
            final up = items.first['contentDetails']?['relatedPlaylists']
                    ?['uploads']
                ?.toString();
            if (up != null && up.isNotEmpty) {
              final pr = await http
                  .get(Uri.parse(
                      'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$up&maxResults=25&key=${_ytKey.trim()}'))
                  .timeout(const Duration(seconds: 5));
              if (pr.statusCode == 200) {
                for (final it
                    in (json.decode(pr.body)['items'] as List? ?? [])) {
                  final sn = it['snippet'] ?? {};
                  final vid = sn['resourceId']?['videoId']?.toString() ?? '';
                  if (vid.length == 11) {
                    const artist = 'Kabana Master Music';
                    out.add(KMTrack(
                      title: _cleanShortTitle(
                          '${sn['title'] ?? ''}', artist, out.length),
                      artist: artist,
                      coverUrl:
                          '${sn['thumbnails']?['high']?['url'] ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg'}',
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

    if (out.isEmpty) {
      try {
        final ch = await _yt.channels
            .getByHandle('@kmmusichits')
            .timeout(const Duration(seconds: 5));
        var n = 0;
        await for (final v in _yt.channels.getUploads(ch.id)) {
          n++;
          if ((v.duration?.inSeconds ?? 0) <= 180) {
            out.add(KMTrack(
              title: _cleanShortTitle(v.title, ch.title, out.length),
              artist: ch.title,
              coverUrl: v.thumbnails.highResUrl,
              isShort: true,
              category: 'Shorts',
              youtubeVideoId: v.id.value,
            ));
          }
          if (n >= 25) break;
        }
      } catch (_) {}
    }

    if (out.isEmpty) {
      final seen = <String>{};
      final ids = <String>[];
      try {
        final r = await http
            .get(
              Uri.parse('https://www.youtube.com/@kmmusichits/shorts'),
              headers: const {'Accept-Language': 'pt-PT,pt;q=0.9'},
            )
            .timeout(const Duration(seconds: 5));
        if (r.statusCode == 200) {
          for (final m
              in RegExp(r'/shorts/([A-Za-z0-9_-]{11})').allMatches(r.body)) {
            final id = m.group(1) ?? '';
            if (id.length == 11 && seen.add(id)) {
              ids.add(id);
              if (ids.length >= 20) break;
            }
          }
        }
      } catch (_) {}

      const artist = 'Kabana Master Music';
      final titles = await Future.wait(ids.map((id) async {
        try {
          final meta = await _yt.videos
              .get(id)
              .timeout(const Duration(seconds: 3));
          if (meta.title.trim().isNotEmpty) return meta.title.trim();
        } catch (_) {}
        return _fetchShortTitleFromWatch(id);
      }));

      for (var i = 0; i < ids.length; i++) {
        final id = ids[i];
        out.add(KMTrack(
          title: _cleanShortTitle(titles[i], artist, out.length),
          artist: artist,
          coverUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
          isShort: true,
          category: 'Shorts',
          youtubeVideoId: id,
        ));
      }
    }
    return out;
  }

  Future<void> _openCollection(KMCollectionItem item) async {
    var tracks = <KMTrack>[];
    try {
      // As playlists da aba Charts vêm do Deezer; carregar a tracklist real.
      if (item.tracklistUrl != null &&
          item.tracklistUrl!.contains('api.deezer.com')) {
        tracks = await _fetchDeezerPlaylistTracks(item, limit: 40);
      } else if (item.id.trim().isNotEmpty && !item.id.startsWith('MPREb')) {
        tracks = await _fetchYtPlaylistTracks(item.id, item.title, limit: 20);
      }
      if (tracks.isEmpty) {
        final sub = item.subtitle
            .replaceAll(
                RegExp(r'(Álbum|Album|Single|EP|Playlist)\s*[•·]\s*',
                    caseSensitive: false),
                '')
            .replaceAll(RegExp(r'\s*[•·]\s*\d{4}
    final out = <KMTrack>[];
    final seen = <String>{};
    for (final t in [
      ..._trendingTracks,
      ..._heardTracks,
      for (final b in _blocks) ...b.tracks,
    ]) {
      final key = (t.youtubeVideoId ?? t.favKey).trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(t);
      }
    }
    return out;
  }

  List<KMCollectionItem> _catalogCollectionsPool() {
    final out = <KMCollectionItem>[];
    final seen = <String>{};
    for (final c in [
      ..._featuredPlaylists,
      ..._featuredArtists,
      ..._homeAlbums,
      for (final b in _blocks) ...b.collections,
      for (final b in _homeBlocks) ...b.collections,
    ]) {
      final key = c.favKey.trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(c);
      }
    }
    return out;
  }

  void _onSearch(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 240), () async {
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

      // Correspondência imediata com as faixas e coleções já carregadas nos Charts
      final lower = clean.toLowerCase();
      final localTracks = _catalogTracksPool()
          .where((t) =>
              t.title.toLowerCase().contains(lower) ||
              t.artist.toLowerCase().contains(lower) ||
              t.category.toLowerCase().contains(lower))
          .toList();
      final localCollections = _catalogCollectionsPool()
          .where((c) =>
              c.title.toLowerCase().contains(lower) ||
              c.subtitle.toLowerCase().contains(lower))
          .toList();

      if (mounted) {
        setState(() {
          _searchTracks = localTracks;
          _searchAlbums = localCollections;
          _searching = true;
        });
      }

      try {
        final res = await Future.wait([
          _searchYtMusicTracks('$clean music', limit: 20),
          _searchYtMusicCollections(clean, KMCollectionType.album, limit: 10),
          _searchYtMusicCollections(clean, KMCollectionType.playlist, limit: 8),
        ]);
        if (!mounted) return;

        final mergedTracks = <KMTrack>[];
        final seenTracks = <String>{};
        for (final t in [...localTracks, ...(res[0] as List<KMTrack>)]) {
          final key = (t.youtubeVideoId ?? t.favKey).trim();
          if (key.isNotEmpty && seenTracks.add(key)) {
            mergedTracks.add(t);
          }
        }

        final mergedCollections = <KMCollectionItem>[];
        final seenCols = <String>{};
        for (final c in [
          ...localCollections,
          ...(res[1] as List<KMCollectionItem>),
          ...(res[2] as List<KMCollectionItem>),
        ]) {
          final key = c.favKey.trim();
          if (key.isNotEmpty && seenCols.add(key)) {
            mergedCollections.add(c);
          }
        }

        setState(() {
          _searchTracks = mergedTracks;
          _searchAlbums = mergedCollections;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  String _cleanQuery(String input) {
    return input
        .replaceAll(
            RegExp(r'\((official.*?|audio|video|lyrics|hd|4k|remaster.*?)\)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'\[(official.*?|audio|video|lyrics|hd|4k)\]',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<String?> _resolveStreamUrl(KMTrack t) async {
    var vid = t.youtubeVideoId;
    final queryKey =
        '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
    if (vid == null || vid.isEmpty) {
      vid = _idCache[queryKey];
    }
    if (vid == null || vid.isEmpty) {
      try {
        final cleanTitle = _cleanQuery(t.title);
        final cleanArtist = _cleanQuery(t.artist);
        final query = t.isShort
            ? '$cleanTitle $cleanArtist short'
            : '$cleanArtist $cleanTitle';
        final res = await _yt.search
            .search('$query official audio')
            .timeout(const Duration(seconds: 8));
        if (res.isNotEmpty) {
          // Preferir resultados cujo título corresponda à faixa do Deezer,
          // evitando abrir um cover/remix aleatório que apareça primeiro.
          final wanted = _cleanQuery(t.title).toLowerCase();
          final artistWanted = _cleanQuery(t.artist).toLowerCase();
          var bestId = res.first.id.value;
          var bestScore = -1;
          for (final candidate in res.take(10)) {
            final candidateTitle = _cleanQuery(candidate.title).toLowerCase();
            final candidateAuthor = _cleanQuery(candidate.author).toLowerCase();
            var score = 0;
            if (candidateTitle.contains(wanted) || wanted.contains(candidateTitle)) score += 5;
            for (final token in artistWanted.split(' ')) {
              if (token.length > 2 && candidateTitle.contains(token)) score += 1;
              if (token.length > 2 && candidateAuthor.contains(token)) score += 2;
            }
            if (candidateTitle.contains('official')) score += 1;
            if (score > bestScore) {
              bestScore = score;
              bestId = candidate.id.value;
            }
          }
          vid = bestId;
          _idCache[queryKey] = vid;
          t.youtubeVideoId = vid;
        }
      } catch (_) {}
    }
    if (vid == null || vid.isEmpty) return null;
    t.youtubeVideoId = vid;

    final cachedUrl = _streamCache[vid];
    if (cachedUrl != null && cachedUrl.isNotEmpty) {
      return cachedUrl;
    }

    try {
      final man = await _yt.videos.streamsClient
          .getManifest(vid)
          .timeout(const Duration(seconds: 5));

      // Tenta primeiro um stream muxed rápido/leve e cai para audioOnly se necessário
      final muxedList = man.muxed.sortByVideoQuality();
      String? url;
      if (muxedList.isNotEmpty) {
        url = muxedList.last.url.toString();
      } else if (man.audioOnly.isNotEmpty) {
        url = man.audioOnly.withHighestBitrate().url.toString();
      }

      if (url != null && url.isNotEmpty) {
        _streamCache[vid] = url;
        unawaited(_savePlaybackCache());
        return url;
      }
    } catch (_) {}
    return null;
  }

  void _prefetchNext(List<KMTrack> list, int idx) {
    final nextIdx = idx + 1;
    if (nextIdx >= 0 && nextIdx < list.length) {
      unawaited(_resolveStreamUrl(list[nextIdx]));
    }
  }

  Future<void> _playAt(List<KMTrack> list, int idx,
      {String? title, KMCollectionItem? collection}) async {
    if (idx < 0 || idx >= list.length) return;
    final seq = ++_playSeq;
    final t = list[idx];
    setState(() {
      _queue = list;
      _qIdx = idx;
      _cur = t;
      if (collection != null) {
        _activeCollection = collection;
      } else if (title != null && title.isNotEmpty) {
        _activeCollection = null;
      }
      if (title != null && title.isNotEmpty) _qTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _dragMs = 0;
    });

    _recordHeardTrack(t);
    _prefetchNext(list, idx);

    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }

    try {
      final streamUrl = await _resolveStreamUrl(t);
      if (seq != _playSeq || !mounted) return;
      if (streamUrl != null && streamUrl.isNotEmpty) {
        final ctrl = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        ctrl.addListener(() {
          if (mounted && _vc == ctrl && !_dragging) setState(() {});
        });
        await ctrl.initialize().timeout(const Duration(seconds: 7));
        if (seq != _playSeq || !mounted) {
          unawaited(ctrl.dispose());
          return;
        }
        _vc = ctrl;
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {
      if (t.youtubeVideoId != null) {
        _streamCache.remove(t.youtubeVideoId);
      }
    }

    if (seq == _playSeq && mounted) {
      setState(() => _loadingPlayer = false);
    }
  }

  void _closePlayer() {
    _playSeq++;
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    if (mounted) {
      setState(() {
        _cur = null;
        _queue = [];
        _activeCollection = null;
        _qIdx = -1;
        _qTitle = '';
        _loadingPlayer = false;
        _minimized = false;
        _fullscreenMode = false;
      });
    }
  }

  Future<void> _exitTvApp() async {
    _closePlayer();
    try {
      await SystemNavigator.pop();
    } catch (_) {}
    if (Platform.isAndroid) {
      exit(0);
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _anim.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    _yt.close();
    super.dispose();
  }

  Widget _carouselItems({
    required String title,
    required List<KMCollectionItem> items,
    required bool tv,
    bool circle = false,
    bool favAlbum = false,
    bool autofocusFirst = false,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 19 : 16.5,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: kBlueSoft, size: 20),
            ],
          ),
        ),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 58,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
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
                              child: _CardBtn(
                                autofocus: autofocusFirst && i == 0,
                                radius: circle ? art / 2 : 16,
                                onTap: () => _openCollection(it),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      circle ? art / 2 : 15),
                                  child: Image.network(it.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            if (favAlbum && it.type == KMCollectionType.album)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: _heart(_isFavAlbum(it),
                                    () => _toggleFavAlbum(it),
                                    size: 16),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              circle ? TextAlign.center : TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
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

  Widget _carouselTracks({
    required String title,
    required List<KMTrack> tracks,
    required bool tv,
    required String queueTitle,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: tv ? 19 : 16.5,
                        fontWeight: FontWeight.w800)),
              ),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 20,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(20)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        if (tracks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar músicas...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 62,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (_, i) {
                final t = tracks[i];
                final play = _cur == t;
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: art,
                        height: art,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _CardBtn(
                                radius: 16,
                                active: play,
                                onTap: () =>
                                    _playAt(tracks, i, title: queueTitle),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Image.network(t.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: _heart(
                                  _isFavTrack(t), () => _toggleFavTrack(t),
                                  size: 16),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: play ? kBlueSoft : Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 20 : 17.5,
                      fontWeight: FontWeight.w800)),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 22,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(22)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            itemBuilder: (_, i) {
              final t = tracks[i];
              final play = _cur == t;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _CardBtn(
                  radius: 14,
                  active: play,
                  onTap: () => _playAt(tracks, i, title: queueTitle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: play ? const Color(0xFF0A1D37) : kCardDark,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(t.coverUrl,
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                  width: 46, height: 46, color: Colors.white12)),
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
                                      color: play ? kBlueSoft : Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                        const SizedBox(width: 8),
                        play
                            ? _AudioWaveBars(
                                anim: _anim,
                                playing:
                                    _vc != null && _vc!.value.isPlaying,
                                bars: 4,
                                height: 18,
                              )
                            : const Icon(Icons.play_circle_fill_rounded,
                                color: kBlueSoft, size: 24),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );

  Widget _homeView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shorts Mais Recentes (${_shorts.length})',
          style: TextStyle(color: Colors.white, fontSize: tv ? 21 : 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (_shorts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('A carregar os Shorts de @kmmusichits...', style: TextStyle(color: Colors.white70))),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _shorts.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: tv ? 4 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: tv ? 0.85 : 0.82,
            ),
            itemBuilder: (_, i) {
              final s = _shorts[i];
              return _CardBtn(
                autofocus: tv && i == 0,
                radius: 16,
                active: _cur == s,
                onTap: () => _playAt(_shorts, i, title: 'Shorts Mais Recentes'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(s.coverUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kCardDark)),
                    Container(decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, kAmoledBlack.withOpacity(0.88)],
                        stops: const [0.45, 1.0],
                      ),
                    )),
                    Positioned(left: 10, right: 10, bottom: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing) const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
        ),
        const Text('Deezer Charts & Playlists',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        const Text('Playlists e rankings obtidos diretamente da API do Deezer · vídeos reproduzidos no player KM',
          style: TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 18),
        if (_blocks.isEmpty && !_refreshing)
          _CardBtn(
            onTap: () => _fetchCharts(),
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Text('Carregar Charts do Deezer', style: TextStyle(color: Colors.white)),
            ),
          ),
        for (final b in _blocks) Container(
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCardDark.withOpacity(0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBlueSoft.withOpacity(0.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.name, style: TextStyle(
              color: kBlueSoft, fontSize: tv ? 20 : 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (b.collections.isNotEmpty)
              _carouselItems(title: 'Playlists Deezer', items: b.collections, tv: tv),
            if (b.tracks.isNotEmpty) ...[
              const SizedBox(height: 12),
              _trackList(title: 'Top faixas Deezer', tracks: b.tracks,
                tv: tv, queueTitle: 'Deezer Charts'),
            ],
            if (b.collections.isEmpty && b.tracks.isEmpty)
              const Text('Sem resultados do Deezer para esta categoria.',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 6),
        _carouselItems(title: 'Playlists Deezer Populares', items: _featuredPlaylists, tv: tv),
      ],
    );
  }

  double _mediaAspectRatio(KMTrack t, bool ready) {
    if (t.isShort) {
      if (ready && _vc!.value.aspectRatio > 0) {
        final r = _vc!.value.aspectRatio;
        return r < 0.72 ? r.clamp(0.56, 0.72) : 0.62;
      }
      return 0.62;
    }
    if (ready && _vc!.value.aspectRatio > 0) {
      return _vc!.value.aspectRatio;
    }
    return 16 / 9;
  }

  Widget _fullscreenPlayerOverlay(BuildContext ctx, KMTrack t, bool playing,
      bool ready, int durMs, double maxMs, double posMs) {
    final ar = _mediaAspectRatio(t, ready);
    return Positioned.fill(
      child: Container(
        color: kAmoledBlack,
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                _logoBadge(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kBlueSoft, fontSize: 12)),
                    ],
                  ),
                ),
                _CardBtn(
                  radius: 22,
                  onTap: () => setState(() => _fullscreenMode = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit_rounded,
                            color: kBlueSoft, size: 18),
                        SizedBox(width: 5),
                        Text('Sair ecrã completo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed:
                        _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                  ),
                  Expanded(
                    child: Center(
                      child: _loadingPlayer || !ready
                          ? const CircularProgressIndicator(color: kBluePrimary)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: AspectRatio(
                                aspectRatio: ar,
                                child: VideoPlayer(_vc!),
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed: _qIdx < _queue.length - 1
                        ? () => _playAt(_queue, _qIdx + 1)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded,
                      color: Colors.white),
                  onPressed:
                      _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                ),
                IconButton(
                  icon: Icon(
                    playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: kBluePrimary,
                    size: 36,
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
                  onPressed: _qIdx < _queue.length - 1
                      ? () => _playAt(_queue, _qIdx + 1)
                      : null,
                ),
                if (ready && durMs > 0) ...[
                  Text(_fmt(Duration(milliseconds: posMs.round())),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11)),
                  Expanded(
                    child: Slider(
                      activeColor: kBluePrimary,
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
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11)),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _splitPlayerBody(BuildContext ctx, KMTrack t, bool playing, bool ready,
      int durMs, double maxMs, double posMs, {required bool horizontal}) {
    final ar = _mediaAspectRatio(t, ready);
    final playerCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF07172E), kCardDark],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBluePrimary.withOpacity(0.38)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _loadingPlayer || !ready
                  ? const CircularProgressIndicator(color: kBluePrimary)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: ar,
                        child: VideoPlayer(_vc!),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(t.coverUrl,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(width: 40, height: 40, color: Colors.white12)),
              ),
              const SizedBox(width: 10),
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
                            fontSize: 13.5)),
                    Text(t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white60, fontSize: 11.5)),
                  ],
                ),
              ),
              _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded,
                    color: Colors.white),
                onPressed: _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
              ),
              IconButton(
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: kBluePrimary,
                  size: 32,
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
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                onPressed:
                    _qIdx < _queue.length - 1 ? () => _playAt(_queue, _qIdx + 1) : null,
              ),
            ],
          ),
          if (ready && durMs > 0)
            Row(
              children: [
                Text(_fmt(Duration(milliseconds: posMs.round())),
                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                Expanded(
                  child: Slider(
                    activeColor: kBluePrimary,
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
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
        ],
      ),
    );

    final relatedCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCardDark.withOpacity(0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBlueSoft.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Músicas relacionadas',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14)),
              Text('${_queue.length} faixas',
                  style: const TextStyle(
                      color: kBlueSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: _queue.length,
              itemBuilder: (_, i) {
                final item = _queue[i];
                final act = i == _qIdx;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _CardBtn(
                    radius: 12,
                    active: act,
                    onTap: () => _playAt(_queue, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: act ? const Color(0xFF0A1D37) : kCardDark,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              item.coverUrl,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 42,
                                height: 42,
                                color: const Color(0xFF0C1A2E),
                                child: const Icon(Icons.music_note_rounded,
                                    color: kBlueSoft, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: act ? kBlueSoft : Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                                Text(item.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 11)),
                              ],
                            ),
                          ),
                          _heart(_isFavTrack(item), () => _toggleFavTrack(item),
                              size: 17),
                          const SizedBox(width: 8),
                          act
                              ? _AudioWaveBars(
                                  anim: _anim,
                                  playing: playing,
                                  bars: 4,
                                  height: 16,
                                )
                              : const Icon(Icons.play_arrow_rounded,
                                  color: kBlueSoft),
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

    if (horizontal) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: t.isShort ? 5 : 7, child: playerCard),
          const SizedBox(width: 14),
          Expanded(flex: t.isShort ? 7 : 5, child: relatedCard),
        ],
      );
    }

    return Column(
      children: [
        Expanded(flex: t.isShort ? 6 : 5, child: playerCard),
        const SizedBox(height: 10),
        Expanded(flex: 5, child: relatedCard),
      ],
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;

    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 22 : 14, 8, tv ? 22 : 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              _CardBtn(
                autofocus: tv,
                radius: 20,
                onTap: () => setState(() {
                  _minimized = true;
                  _fullscreenMode = false;
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_qTitle.isNotEmpty ? _qTitle : t.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
              if (col != null && col.type == KMCollectionType.album) ...[
                _heart(_isFavAlbum(col), () => _toggleFavAlbum(col), size: 18),
                const SizedBox(width: 8),
              ],
              _AudioWaveBars(
                  anim: _anim, playing: playing, bars: 5, height: 18),
              const SizedBox(width: 10),
              _CardBtn(
                radius: 20,
                onTap: () => setState(() => _fullscreenMode = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [kBluePrimary, kBlueDeep]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fullscreen_rounded,
                          color: Colors.white, size: 17),
                      SizedBox(width: 5),
                      Text('Ecrã completo',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _splitPlayerBody(
                ctx, t, playing, ready, durMs, maxMs, posMs,
                horizontal: tv),
          ),
        ],
      ),
    );
  }

  Widget _miniPlayer(bool tv, bool ready, int durMs, double maxMs, double posMs,
      double ar) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 24 : 12, 4, tv ? 24 : 12, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFF071933).withOpacity(0.96),
                  const Color(0xFF040A14).withOpacity(0.96),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBluePrimary.withOpacity(0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 6, 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: t.isShort ? 44 : 64,
                          height: 44,
                          child: !_loadingPlayer && ready
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                      width: ar * 44,
                                      height: 44,
                                      child: VideoPlayer(_vc!)),
                                )
                              : Image.network(t.coverUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 10),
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
                                      fontSize: 13)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                      _heart(_isFavTrack(t), () => _toggleFavTrack(t), size: 17),
                      const SizedBox(width: 4),
                      _AudioWaveBars(
                        anim: _anim,
                        playing: playing,
                        bars: 5,
                        height: 18,
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kBlueSoft),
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
                        icon: const Icon(Icons.fullscreen_rounded,
                            color: Colors.white, size: 19),
                        onPressed: () => setState(() {
                          _minimized = false;
                          _fullscreenMode = true;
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
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(kBluePrimary),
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
    final ready = _vc != null && _vc!.value.isInitialized;
    final ar = _cur != null ? _mediaAspectRatio(_cur!, ready) : (16 / 9);
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final pal = _cur != null
        ? _bluePalette('${_cur!.title}__${_cur!.artist}')
        : (_tab == 0 && _homeBlocks.isNotEmpty)
            ? _bluePalette(_homeBlocks.first.name)
            : _bluePalette('km_blue_$_tab');

    return Scaffold(
      bottomNavigationBar: tv
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _tab,
              onTap: _selectTab,
              backgroundColor: kAmoledBlack,
              selectedItemColor: kBluePrimary,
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
      body: _AmoledBlueBg(
        colors: pal,
        anim: _anim,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, tv ? 16 : 12, 20, 10),
                    child: tv
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: _logoBadge(size: 46),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                      sigmaX: 14, sigmaY: 14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: kGlassPill,
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                          color: kBlueSoft.withOpacity(0.24)),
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
                                            child: _CardBtn(
                                              radius: 22,
                                              active: _tab == e.key,
                                              onTap: () => _selectTab(e.key),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 15,
                                                        vertical: 7),
                                                decoration: BoxDecoration(
                                                  color: _tab == e.key
                                                      ? kBluePrimary
                                                          .withOpacity(0.25)
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(22),
                                                ),
                                                child: Text(e.value,
                                                    style: TextStyle(
                                                        color: _tab == e.key
                                                            ? Colors.white
                                                            : Colors.white70,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            _tab == e.key
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500)),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        _subBtn(() => launchUrl(
                                            Uri.parse(kSubscribeUrl),
                                            mode: LaunchMode
                                                .externalApplication)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _tvExitBtn(_exitTvApp),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _logoBadge(size: 40),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: _TopCenterStatus(
                                    stage: _introStage,
                                    greetingText: _greetingText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _subBtn(
                                  () => launchUrl(Uri.parse(kSubscribeUrl),
                                      mode: LaunchMode.externalApplication),
                                  compact: true),
                            ],
                          ),
                  ),
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: kBluePrimary))
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: (_cur != null && !_minimized)
                                  ? _playerView(
                                      context, tv, ready, durMs, maxMs, posMs)
                                  : SingleChildScrollView(
                                      controller: _scrollCtrl,
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 10, 20, 24),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_tab == 0) _homeView(tv),
                                          if (_tab == 1) _chartsView(tv),
                                          if (_tab == 2)
                                            Container(
                                              padding: const EdgeInsets.all(18),
                                              decoration: BoxDecoration(
                                                  color: kCardDark,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          18)),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  TextField(
                                                    autofocus: tv,
                                                    controller: _searchCtrl,
                                                    style: const TextStyle(
                                                        color: Colors.white),
                                                    onChanged: _onSearch,
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          'Pesquisar música, artista ou álbum',
                                                      prefixIcon: const Icon(
                                                          Icons.search,
                                                          color: kBlueSoft),
                                                      filled: true,
                                                      fillColor: const Color(
                                                          0xFF0C1829),
                                                      border: OutlineInputBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      30),
                                                          borderSide:
                                                              BorderSide.none),
                                                    ),
                                                  ),
                                                  if (_searching)
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.all(20),
                                                      child: Center(
                                                          child:
                                                              CircularProgressIndicator(
                                                                  color:
                                                                      kBluePrimary)),
                                                    )
                                                  else ...[
                                                    if (_searchAlbums
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 18),
                                                      _carouselItems(
                                                          title: 'Álbuns',
                                                          items: _searchAlbums,
                                                          tv: tv,
                                                          favAlbum: true),
                                                    ],
                                                    if (_searchTracks
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 20),
                                                      _trackList(
                                                          title: 'Músicas',
                                                          tracks:
                                                              _searchTracks,
                                                          tv: tv,
                                                          queueTitle:
                                                              'Pesquisa'),
                                                    ],
                                                  ],
                                                ],
                                              ),
                                            ),
                                          if (_tab == 3) ...[
                                            _carouselItems(
                                                title: 'Álbuns Favoritos',
                                                items: _favAlbums,
                                                tv: tv,
                                                favAlbum: true,
                                                autofocusFirst: tv &&
                                                    _favAlbums.isNotEmpty),
                                            const SizedBox(height: 22),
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
                  if (_cur != null && _minimized)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: _miniPlayer(tv, ready, durMs, maxMs, posMs, ar),
                    ),
                ],
              ),
              if (_cur != null && !_minimized && _fullscreenMode)
                _fullscreenPlayerOverlay(context, _cur!,
                    ready && _vc!.value.isPlaying, ready, durMs, maxMs, posMs),
            ],
          ),
        ),
      ),
    );
  }
}
), '')
            .trim();
        tracks = await _searchYtMusicTracks('${item.title} $sub', limit: 15);
      }
    } catch (_) {}
    if (tracks.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível carregar as músicas desta playlist. Tenta novamente.'),
        ));
      }
      return;
    }
    await _playAt(tracks, 0, title: item.title, collection: item);
  }

  List<KMTrack> _catalogTracksPool() {
    final out = <KMTrack>[];
    final seen = <String>{};
    for (final t in [
      ..._trendingTracks,
      ..._heardTracks,
      for (final b in _blocks) ...b.tracks,
    ]) {
      final key = (t.youtubeVideoId ?? t.favKey).trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(t);
      }
    }
    return out;
  }

  List<KMCollectionItem> _catalogCollectionsPool() {
    final out = <KMCollectionItem>[];
    final seen = <String>{};
    for (final c in [
      ..._featuredPlaylists,
      ..._featuredArtists,
      ..._homeAlbums,
      for (final b in _blocks) ...b.collections,
      for (final b in _homeBlocks) ...b.collections,
    ]) {
      final key = c.favKey.trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(c);
      }
    }
    return out;
  }

  void _onSearch(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 240), () async {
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

      // Correspondência imediata com as faixas e coleções já carregadas nos Charts
      final lower = clean.toLowerCase();
      final localTracks = _catalogTracksPool()
          .where((t) =>
              t.title.toLowerCase().contains(lower) ||
              t.artist.toLowerCase().contains(lower) ||
              t.category.toLowerCase().contains(lower))
          .toList();
      final localCollections = _catalogCollectionsPool()
          .where((c) =>
              c.title.toLowerCase().contains(lower) ||
              c.subtitle.toLowerCase().contains(lower))
          .toList();

      if (mounted) {
        setState(() {
          _searchTracks = localTracks;
          _searchAlbums = localCollections;
          _searching = true;
        });
      }

      try {
        final res = await Future.wait([
          _searchYtMusicTracks('$clean music', limit: 20),
          _searchYtMusicCollections(clean, KMCollectionType.album, limit: 10),
          _searchYtMusicCollections(clean, KMCollectionType.playlist, limit: 8),
        ]);
        if (!mounted) return;

        final mergedTracks = <KMTrack>[];
        final seenTracks = <String>{};
        for (final t in [...localTracks, ...(res[0] as List<KMTrack>)]) {
          final key = (t.youtubeVideoId ?? t.favKey).trim();
          if (key.isNotEmpty && seenTracks.add(key)) {
            mergedTracks.add(t);
          }
        }

        final mergedCollections = <KMCollectionItem>[];
        final seenCols = <String>{};
        for (final c in [
          ...localCollections,
          ...(res[1] as List<KMCollectionItem>),
          ...(res[2] as List<KMCollectionItem>),
        ]) {
          final key = c.favKey.trim();
          if (key.isNotEmpty && seenCols.add(key)) {
            mergedCollections.add(c);
          }
        }

        setState(() {
          _searchTracks = mergedTracks;
          _searchAlbums = mergedCollections;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  String _cleanQuery(String input) {
    return input
        .replaceAll(
            RegExp(r'\((official.*?|audio|video|lyrics|hd|4k|remaster.*?)\)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'\[(official.*?|audio|video|lyrics|hd|4k)\]',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<String?> _resolveStreamUrl(KMTrack t) async {
    var vid = t.youtubeVideoId;
    final queryKey =
        '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
    if (vid == null || vid.isEmpty) {
      vid = _idCache[queryKey];
    }
    if (vid == null || vid.isEmpty) {
      try {
        final cleanTitle = _cleanQuery(t.title);
        final cleanArtist = _cleanQuery(t.artist);
        final query = t.isShort
            ? '$cleanTitle $cleanArtist short'
            : '$cleanArtist $cleanTitle';
        final res = await _yt.search
            .search(query)
            .timeout(const Duration(seconds: 4));
        if (res.isNotEmpty) {
          vid = res.first.id.value;
          _idCache[queryKey] = vid;
          t.youtubeVideoId = vid;
        }
      } catch (_) {}
    }
    if (vid == null || vid.isEmpty) return null;
    t.youtubeVideoId = vid;

    final cachedUrl = _streamCache[vid];
    if (cachedUrl != null && cachedUrl.isNotEmpty) {
      return cachedUrl;
    }

    try {
      final man = await _yt.videos.streamsClient
          .getManifest(vid)
          .timeout(const Duration(seconds: 5));

      // Tenta primeiro um stream muxed rápido/leve e cai para audioOnly se necessário
      final muxedList = man.muxed.sortByVideoQuality();
      String? url;
      if (muxedList.isNotEmpty) {
        url = muxedList.last.url.toString();
      } else if (man.audioOnly.isNotEmpty) {
        url = man.audioOnly.withHighestBitrate().url.toString();
      }

      if (url != null && url.isNotEmpty) {
        _streamCache[vid] = url;
        unawaited(_savePlaybackCache());
        return url;
      }
    } catch (_) {}
    return null;
  }

  void _prefetchNext(List<KMTrack> list, int idx) {
    final nextIdx = idx + 1;
    if (nextIdx >= 0 && nextIdx < list.length) {
      unawaited(_resolveStreamUrl(list[nextIdx]));
    }
  }

  Future<void> _playAt(List<KMTrack> list, int idx,
      {String? title, KMCollectionItem? collection}) async {
    if (idx < 0 || idx >= list.length) return;
    final seq = ++_playSeq;
    final t = list[idx];
    setState(() {
      _queue = list;
      _qIdx = idx;
      _cur = t;
      if (collection != null) {
        _activeCollection = collection;
      } else if (title != null && title.isNotEmpty) {
        _activeCollection = null;
      }
      if (title != null && title.isNotEmpty) _qTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _dragMs = 0;
    });

    _recordHeardTrack(t);
    _prefetchNext(list, idx);

    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }

    try {
      final streamUrl = await _resolveStreamUrl(t);
      if (seq != _playSeq || !mounted) return;
      if (streamUrl != null && streamUrl.isNotEmpty) {
        final ctrl = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        ctrl.addListener(() {
          if (mounted && _vc == ctrl && !_dragging) setState(() {});
        });
        await ctrl.initialize().timeout(const Duration(seconds: 7));
        if (seq != _playSeq || !mounted) {
          unawaited(ctrl.dispose());
          return;
        }
        _vc = ctrl;
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {
      if (t.youtubeVideoId != null) {
        _streamCache.remove(t.youtubeVideoId);
      }
    }

    if (seq == _playSeq && mounted) {
      setState(() => _loadingPlayer = false);
    }
  }

  void _closePlayer() {
    _playSeq++;
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    if (mounted) {
      setState(() {
        _cur = null;
        _queue = [];
        _activeCollection = null;
        _qIdx = -1;
        _qTitle = '';
        _loadingPlayer = false;
        _minimized = false;
        _fullscreenMode = false;
      });
    }
  }

  Future<void> _exitTvApp() async {
    _closePlayer();
    try {
      await SystemNavigator.pop();
    } catch (_) {}
    if (Platform.isAndroid) {
      exit(0);
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _anim.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    _yt.close();
    super.dispose();
  }

  Widget _carouselItems({
    required String title,
    required List<KMCollectionItem> items,
    required bool tv,
    bool circle = false,
    bool favAlbum = false,
    bool autofocusFirst = false,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 19 : 16.5,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: kBlueSoft, size: 20),
            ],
          ),
        ),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 58,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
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
                              child: _CardBtn(
                                autofocus: autofocusFirst && i == 0,
                                radius: circle ? art / 2 : 16,
                                onTap: () => _openCollection(it),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      circle ? art / 2 : 15),
                                  child: Image.network(it.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            if (favAlbum && it.type == KMCollectionType.album)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: _heart(_isFavAlbum(it),
                                    () => _toggleFavAlbum(it),
                                    size: 16),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              circle ? TextAlign.center : TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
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

  Widget _carouselTracks({
    required String title,
    required List<KMTrack> tracks,
    required bool tv,
    required String queueTitle,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: tv ? 19 : 16.5,
                        fontWeight: FontWeight.w800)),
              ),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 20,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(20)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        if (tracks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar músicas...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 62,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (_, i) {
                final t = tracks[i];
                final play = _cur == t;
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: art,
                        height: art,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _CardBtn(
                                radius: 16,
                                active: play,
                                onTap: () =>
                                    _playAt(tracks, i, title: queueTitle),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Image.network(t.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: _heart(
                                  _isFavTrack(t), () => _toggleFavTrack(t),
                                  size: 16),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: play ? kBlueSoft : Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 20 : 17.5,
                      fontWeight: FontWeight.w800)),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 22,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(22)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            itemBuilder: (_, i) {
              final t = tracks[i];
              final play = _cur == t;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _CardBtn(
                  radius: 14,
                  active: play,
                  onTap: () => _playAt(tracks, i, title: queueTitle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: play ? const Color(0xFF0A1D37) : kCardDark,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(t.coverUrl,
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                  width: 46, height: 46, color: Colors.white12)),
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
                                      color: play ? kBlueSoft : Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                        const SizedBox(width: 8),
                        play
                            ? _AudioWaveBars(
                                anim: _anim,
                                playing:
                                    _vc != null && _vc!.value.isPlaying,
                                bars: 4,
                                height: 18,
                              )
                            : const Icon(Icons.play_circle_fill_rounded,
                                color: kBlueSoft, size: 24),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );

  Widget _homeView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shorts Mais Recentes (${_shorts.length})',
          style: TextStyle(color: Colors.white, fontSize: tv ? 21 : 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (_shorts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('A carregar os Shorts de @kmmusichits...', style: TextStyle(color: Colors.white70))),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _shorts.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: tv ? 4 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: tv ? 0.85 : 0.82,
            ),
            itemBuilder: (_, i) {
              final s = _shorts[i];
              return _CardBtn(
                autofocus: tv && i == 0,
                radius: 16,
                active: _cur == s,
                onTap: () => _playAt(_shorts, i, title: 'Shorts Mais Recentes'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(s.coverUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kCardDark)),
                    Container(decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, kAmoledBlack.withOpacity(0.88)],
                        stops: const [0.45, 1.0],
                      ),
                    )),
                    Positioned(left: 10, right: 10, bottom: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing) const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
        ),
        const Text('Spotify Charts & Playlists',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        const Text('Playlists públicas como referência · reprodução de vídeo através do YouTube',
          style: TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 18),
        for (final b in _blocks) Container(
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCardDark.withOpacity(0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBlueSoft.withOpacity(0.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(b.name, style: TextStyle(
                color: kBlueSoft, fontSize: tv ? 20 : 17, fontWeight: FontWeight.w800))),
              _CardBtn(
                radius: 18,
                onTap: () {
                  final section = _chartSections.firstWhere(
                    (s) => s['id'] == b.id, orElse: () => const <String, String>{});
                  final spotifyId = section['spotifyId'];
                  if (spotifyId != null) {
                    launchUrl(Uri.parse('https://open.spotify.com/playlist/$spotifyId'),
                      mode: LaunchMode.externalApplication);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1DB954).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF1DB954).withOpacity(0.5)),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.open_in_new_rounded, color: Color(0xFF1DB954), size: 15),
                    SizedBox(width: 5),
                    Text('Spotify', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 5),
            const Text('Faixas correspondentes encontradas no YouTube',
              style: TextStyle(color: Colors.white38, fontSize: 10)),
            const SizedBox(height: 12),
            _carouselTracks(title: 'Ouvir na KM', tracks: b.tracks, tv: tv, queueTitle: b.name),
          ]),
        ),
        const SizedBox(height: 6),
        _carouselItems(title: 'Artistas em Destaque', items: _featuredArtists, tv: tv, circle: true),
        const SizedBox(height: 22),
        _carouselItems(title: 'Playlists Públicas Recomendadas', items: _featuredPlaylists, tv: tv),
      ],
    );
  }

  double _mediaAspectRatio(KMTrack t, bool ready) {
    if (t.isShort) {
      if (ready && _vc!.value.aspectRatio > 0) {
        final r = _vc!.value.aspectRatio;
        return r < 0.72 ? r.clamp(0.56, 0.72) : 0.62;
      }
      return 0.62;
    }
    if (ready && _vc!.value.aspectRatio > 0) {
      return _vc!.value.aspectRatio;
    }
    return 16 / 9;
  }

  Widget _fullscreenPlayerOverlay(BuildContext ctx, KMTrack t, bool playing,
      bool ready, int durMs, double maxMs, double posMs) {
    final ar = _mediaAspectRatio(t, ready);
    return Positioned.fill(
      child: Container(
        color: kAmoledBlack,
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                _logoBadge(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kBlueSoft, fontSize: 12)),
                    ],
                  ),
                ),
                _CardBtn(
                  radius: 22,
                  onTap: () => setState(() => _fullscreenMode = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit_rounded,
                            color: kBlueSoft, size: 18),
                        SizedBox(width: 5),
                        Text('Sair ecrã completo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed:
                        _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                  ),
                  Expanded(
                    child: Center(
                      child: _loadingPlayer || !ready
                          ? const CircularProgressIndicator(color: kBluePrimary)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: AspectRatio(
                                aspectRatio: ar,
                                child: VideoPlayer(_vc!),
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed: _qIdx < _queue.length - 1
                        ? () => _playAt(_queue, _qIdx + 1)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded,
                      color: Colors.white),
                  onPressed:
                      _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                ),
                IconButton(
                  icon: Icon(
                    playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: kBluePrimary,
                    size: 36,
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
                  onPressed: _qIdx < _queue.length - 1
                      ? () => _playAt(_queue, _qIdx + 1)
                      : null,
                ),
                if (ready && durMs > 0) ...[
                  Text(_fmt(Duration(milliseconds: posMs.round())),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11)),
                  Expanded(
                    child: Slider(
                      activeColor: kBluePrimary,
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
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11)),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _splitPlayerBody(BuildContext ctx, KMTrack t, bool playing, bool ready,
      int durMs, double maxMs, double posMs, {required bool horizontal}) {
    final ar = _mediaAspectRatio(t, ready);
    final playerCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF07172E), kCardDark],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBluePrimary.withOpacity(0.38)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _loadingPlayer || !ready
                  ? const CircularProgressIndicator(color: kBluePrimary)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: ar,
                        child: VideoPlayer(_vc!),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(t.coverUrl,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(width: 40, height: 40, color: Colors.white12)),
              ),
              const SizedBox(width: 10),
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
                            fontSize: 13.5)),
                    Text(t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white60, fontSize: 11.5)),
                  ],
                ),
              ),
              _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded,
                    color: Colors.white),
                onPressed: _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
              ),
              IconButton(
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: kBluePrimary,
                  size: 32,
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
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                onPressed:
                    _qIdx < _queue.length - 1 ? () => _playAt(_queue, _qIdx + 1) : null,
              ),
            ],
          ),
          if (ready && durMs > 0)
            Row(
              children: [
                Text(_fmt(Duration(milliseconds: posMs.round())),
                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                Expanded(
                  child: Slider(
                    activeColor: kBluePrimary,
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
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
        ],
      ),
    );

    final relatedCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCardDark.withOpacity(0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBlueSoft.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Músicas relacionadas',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14)),
              Text('${_queue.length} faixas',
                  style: const TextStyle(
                      color: kBlueSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: _queue.length,
              itemBuilder: (_, i) {
                final item = _queue[i];
                final act = i == _qIdx;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _CardBtn(
                    radius: 12,
                    active: act,
                    onTap: () => _playAt(_queue, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: act ? const Color(0xFF0A1D37) : kCardDark,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              item.coverUrl,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 42,
                                height: 42,
                                color: const Color(0xFF0C1A2E),
                                child: const Icon(Icons.music_note_rounded,
                                    color: kBlueSoft, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: act ? kBlueSoft : Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                                Text(item.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 11)),
                              ],
                            ),
                          ),
                          _heart(_isFavTrack(item), () => _toggleFavTrack(item),
                              size: 17),
                          const SizedBox(width: 8),
                          act
                              ? _AudioWaveBars(
                                  anim: _anim,
                                  playing: playing,
                                  bars: 4,
                                  height: 16,
                                )
                              : const Icon(Icons.play_arrow_rounded,
                                  color: kBlueSoft),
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

    if (horizontal) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: t.isShort ? 5 : 7, child: playerCard),
          const SizedBox(width: 14),
          Expanded(flex: t.isShort ? 7 : 5, child: relatedCard),
        ],
      );
    }

    return Column(
      children: [
        Expanded(flex: t.isShort ? 6 : 5, child: playerCard),
        const SizedBox(height: 10),
        Expanded(flex: 5, child: relatedCard),
      ],
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;

    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 22 : 14, 8, tv ? 22 : 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              _CardBtn(
                autofocus: tv,
                radius: 20,
                onTap: () => setState(() {
                  _minimized = true;
                  _fullscreenMode = false;
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_qTitle.isNotEmpty ? _qTitle : t.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
              if (col != null && col.type == KMCollectionType.album) ...[
                _heart(_isFavAlbum(col), () => _toggleFavAlbum(col), size: 18),
                const SizedBox(width: 8),
              ],
              _AudioWaveBars(
                  anim: _anim, playing: playing, bars: 5, height: 18),
              const SizedBox(width: 10),
              _CardBtn(
                radius: 20,
                onTap: () => setState(() => _fullscreenMode = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [kBluePrimary, kBlueDeep]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fullscreen_rounded,
                          color: Colors.white, size: 17),
                      SizedBox(width: 5),
                      Text('Ecrã completo',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _splitPlayerBody(
                ctx, t, playing, ready, durMs, maxMs, posMs,
                horizontal: tv),
          ),
        ],
      ),
    );
  }

  Widget _miniPlayer(bool tv, bool ready, int durMs, double maxMs, double posMs,
      double ar) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 24 : 12, 4, tv ? 24 : 12, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFF071933).withOpacity(0.96),
                  const Color(0xFF040A14).withOpacity(0.96),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBluePrimary.withOpacity(0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 6, 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: t.isShort ? 44 : 64,
                          height: 44,
                          child: !_loadingPlayer && ready
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                      width: ar * 44,
                                      height: 44,
                                      child: VideoPlayer(_vc!)),
                                )
                              : Image.network(t.coverUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 10),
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
                                      fontSize: 13)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                      _heart(_isFavTrack(t), () => _toggleFavTrack(t), size: 17),
                      const SizedBox(width: 4),
                      _AudioWaveBars(
                        anim: _anim,
                        playing: playing,
                        bars: 5,
                        height: 18,
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kBlueSoft),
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
                        icon: const Icon(Icons.fullscreen_rounded,
                            color: Colors.white, size: 19),
                        onPressed: () => setState(() {
                          _minimized = false;
                          _fullscreenMode = true;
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
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(kBluePrimary),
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
    final ready = _vc != null && _vc!.value.isInitialized;
    final ar = _cur != null ? _mediaAspectRatio(_cur!, ready) : (16 / 9);
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final pal = _cur != null
        ? _bluePalette('${_cur!.title}__${_cur!.artist}')
        : (_tab == 0 && _homeBlocks.isNotEmpty)
            ? _bluePalette(_homeBlocks.first.name)
            : _bluePalette('km_blue_$_tab');

    return Scaffold(
      bottomNavigationBar: tv
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _tab,
              onTap: _selectTab,
              backgroundColor: kAmoledBlack,
              selectedItemColor: kBluePrimary,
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
      body: _AmoledBlueBg(
        colors: pal,
        anim: _anim,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, tv ? 16 : 12, 20, 10),
                    child: tv
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: _logoBadge(size: 46),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                      sigmaX: 14, sigmaY: 14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: kGlassPill,
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                          color: kBlueSoft.withOpacity(0.24)),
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
                                            child: _CardBtn(
                                              radius: 22,
                                              active: _tab == e.key,
                                              onTap: () => _selectTab(e.key),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 15,
                                                        vertical: 7),
                                                decoration: BoxDecoration(
                                                  color: _tab == e.key
                                                      ? kBluePrimary
                                                          .withOpacity(0.25)
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(22),
                                                ),
                                                child: Text(e.value,
                                                    style: TextStyle(
                                                        color: _tab == e.key
                                                            ? Colors.white
                                                            : Colors.white70,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            _tab == e.key
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500)),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        _subBtn(() => launchUrl(
                                            Uri.parse(kSubscribeUrl),
                                            mode: LaunchMode
                                                .externalApplication)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _tvExitBtn(_exitTvApp),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _logoBadge(size: 40),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: _TopCenterStatus(
                                    stage: _introStage,
                                    greetingText: _greetingText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _subBtn(
                                  () => launchUrl(Uri.parse(kSubscribeUrl),
                                      mode: LaunchMode.externalApplication),
                                  compact: true),
                            ],
                          ),
                  ),
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: kBluePrimary))
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: (_cur != null && !_minimized)
                                  ? _playerView(
                                      context, tv, ready, durMs, maxMs, posMs)
                                  : SingleChildScrollView(
                                      controller: _scrollCtrl,
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 10, 20, 24),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_tab == 0) _homeView(tv),
                                          if (_tab == 1) _chartsView(tv),
                                          if (_tab == 2)
                                            Container(
                                              padding: const EdgeInsets.all(18),
                                              decoration: BoxDecoration(
                                                  color: kCardDark,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          18)),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  TextField(
                                                    autofocus: tv,
                                                    controller: _searchCtrl,
                                                    style: const TextStyle(
                                                        color: Colors.white),
                                                    onChanged: _onSearch,
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          'Pesquisar música, artista ou álbum',
                                                      prefixIcon: const Icon(
                                                          Icons.search,
                                                          color: kBlueSoft),
                                                      filled: true,
                                                      fillColor: const Color(
                                                          0xFF0C1829),
                                                      border: OutlineInputBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      30),
                                                          borderSide:
                                                              BorderSide.none),
                                                    ),
                                                  ),
                                                  if (_searching)
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.all(20),
                                                      child: Center(
                                                          child:
                                                              CircularProgressIndicator(
                                                                  color:
                                                                      kBluePrimary)),
                                                    )
                                                  else ...[
                                                    if (_searchAlbums
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 18),
                                                      _carouselItems(
                                                          title: 'Álbuns',
                                                          items: _searchAlbums,
                                                          tv: tv,
                                                          favAlbum: true),
                                                    ],
                                                    if (_searchTracks
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 20),
                                                      _trackList(
                                                          title: 'Músicas',
                                                          tracks:
                                                              _searchTracks,
                                                          tv: tv,
                                                          queueTitle:
                                                              'Pesquisa'),
                                                    ],
                                                  ],
                                                ],
                                              ),
                                            ),
                                          if (_tab == 3) ...[
                                            _carouselItems(
                                                title: 'Álbuns Favoritos',
                                                items: _favAlbums,
                                                tv: tv,
                                                favAlbum: true,
                                                autofocusFirst: tv &&
                                                    _favAlbums.isNotEmpty),
                                            const SizedBox(height: 22),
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
                  if (_cur != null && _minimized)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: _miniPlayer(tv, ready, durMs, maxMs, posMs, ar),
                    ),
                ],
              ),
              if (_cur != null && !_minimized && _fullscreenMode)
                _fullscreenPlayerOverlay(context, _cur!,
                    ready && _vc!.value.isPlaying, ready, durMs, maxMs, posMs),
            ],
          ),
        ),
      ),
    );
  }
}
), '')
            .trim();
        tracks = await _searchYtMusicTracks('${item.title} $sub', limit: 15);
      }
    } catch (_) {}
    if (tracks.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível carregar as músicas desta playlist. Tenta novamente.'),
        ));
      }
      return;
    }
    await _playAt(tracks, 0, title: item.title, collection: item);
  }

  List<KMTrack> _catalogTracksPool() {
    final out = <KMTrack>[];
    final seen = <String>{};
    for (final t in [
      ..._trendingTracks,
      ..._heardTracks,
      for (final b in _blocks) ...b.tracks,
    ]) {
      final key = (t.youtubeVideoId ?? t.favKey).trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(t);
      }
    }
    return out;
  }

  List<KMCollectionItem> _catalogCollectionsPool() {
    final out = <KMCollectionItem>[];
    final seen = <String>{};
    for (final c in [
      ..._featuredPlaylists,
      ..._featuredArtists,
      ..._homeAlbums,
      for (final b in _blocks) ...b.collections,
      for (final b in _homeBlocks) ...b.collections,
    ]) {
      final key = c.favKey.trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(c);
      }
    }
    return out;
  }

  void _onSearch(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 240), () async {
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

      // Correspondência imediata com as faixas e coleções já carregadas nos Charts
      final lower = clean.toLowerCase();
      final localTracks = _catalogTracksPool()
          .where((t) =>
              t.title.toLowerCase().contains(lower) ||
              t.artist.toLowerCase().contains(lower) ||
              t.category.toLowerCase().contains(lower))
          .toList();
      final localCollections = _catalogCollectionsPool()
          .where((c) =>
              c.title.toLowerCase().contains(lower) ||
              c.subtitle.toLowerCase().contains(lower))
          .toList();

      if (mounted) {
        setState(() {
          _searchTracks = localTracks;
          _searchAlbums = localCollections;
          _searching = true;
        });
      }

      try {
        final res = await Future.wait([
          _searchYtMusicTracks('$clean music', limit: 20),
          _searchYtMusicCollections(clean, KMCollectionType.album, limit: 10),
          _searchYtMusicCollections(clean, KMCollectionType.playlist, limit: 8),
        ]);
        if (!mounted) return;

        final mergedTracks = <KMTrack>[];
        final seenTracks = <String>{};
        for (final t in [...localTracks, ...(res[0] as List<KMTrack>)]) {
          final key = (t.youtubeVideoId ?? t.favKey).trim();
          if (key.isNotEmpty && seenTracks.add(key)) {
            mergedTracks.add(t);
          }
        }

        final mergedCollections = <KMCollectionItem>[];
        final seenCols = <String>{};
        for (final c in [
          ...localCollections,
          ...(res[1] as List<KMCollectionItem>),
          ...(res[2] as List<KMCollectionItem>),
        ]) {
          final key = c.favKey.trim();
          if (key.isNotEmpty && seenCols.add(key)) {
            mergedCollections.add(c);
          }
        }

        setState(() {
          _searchTracks = mergedTracks;
          _searchAlbums = mergedCollections;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  String _cleanQuery(String input) {
    return input
        .replaceAll(
            RegExp(r'\((official.*?|audio|video|lyrics|hd|4k|remaster.*?)\)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'\[(official.*?|audio|video|lyrics|hd|4k)\]',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<String?> _resolveStreamUrl(KMTrack t) async {
    var vid = t.youtubeVideoId;
    final queryKey =
        '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
    if (vid == null || vid.isEmpty) {
      vid = _idCache[queryKey];
    }
    if (vid == null || vid.isEmpty) {
      try {
        final cleanTitle = _cleanQuery(t.title);
        final cleanArtist = _cleanQuery(t.artist);
        final query = t.isShort
            ? '$cleanTitle $cleanArtist short'
            : '$cleanArtist $cleanTitle';
        final res = await _yt.search
            .search('$query official audio')
            .timeout(const Duration(seconds: 8));
        if (res.isNotEmpty) {
          // Preferir resultados cujo título corresponda à faixa do Deezer,
          // evitando abrir um cover/remix aleatório que apareça primeiro.
          final wanted = _cleanQuery(t.title).toLowerCase();
          final artistWanted = _cleanQuery(t.artist).toLowerCase();
          var bestId = res.first.id.value;
          var bestScore = -1;
          for (final candidate in res.take(10)) {
            final candidateTitle = _cleanQuery(candidate.title).toLowerCase();
            final candidateAuthor = _cleanQuery(candidate.author).toLowerCase();
            var score = 0;
            if (candidateTitle.contains(wanted) || wanted.contains(candidateTitle)) score += 5;
            for (final token in artistWanted.split(' ')) {
              if (token.length > 2 && candidateTitle.contains(token)) score += 1;
              if (token.length > 2 && candidateAuthor.contains(token)) score += 2;
            }
            if (candidateTitle.contains('official')) score += 1;
            if (score > bestScore) {
              bestScore = score;
              bestId = candidate.id.value;
            }
          }
          vid = bestId;
          _idCache[queryKey] = vid;
          t.youtubeVideoId = vid;
        }
      } catch (_) {}
    }
    if (vid == null || vid.isEmpty) return null;
    t.youtubeVideoId = vid;

    final cachedUrl = _streamCache[vid];
    if (cachedUrl != null && cachedUrl.isNotEmpty) {
      return cachedUrl;
    }

    try {
      final man = await _yt.videos.streamsClient
          .getManifest(vid)
          .timeout(const Duration(seconds: 5));

      // Tenta primeiro um stream muxed rápido/leve e cai para audioOnly se necessário
      final muxedList = man.muxed.sortByVideoQuality();
      String? url;
      if (muxedList.isNotEmpty) {
        url = muxedList.last.url.toString();
      } else if (man.audioOnly.isNotEmpty) {
        url = man.audioOnly.withHighestBitrate().url.toString();
      }

      if (url != null && url.isNotEmpty) {
        _streamCache[vid] = url;
        unawaited(_savePlaybackCache());
        return url;
      }
    } catch (_) {}
    return null;
  }

  void _prefetchNext(List<KMTrack> list, int idx) {
    final nextIdx = idx + 1;
    if (nextIdx >= 0 && nextIdx < list.length) {
      unawaited(_resolveStreamUrl(list[nextIdx]));
    }
  }

  Future<void> _playAt(List<KMTrack> list, int idx,
      {String? title, KMCollectionItem? collection}) async {
    if (idx < 0 || idx >= list.length) return;
    final seq = ++_playSeq;
    final t = list[idx];
    setState(() {
      _queue = list;
      _qIdx = idx;
      _cur = t;
      if (collection != null) {
        _activeCollection = collection;
      } else if (title != null && title.isNotEmpty) {
        _activeCollection = null;
      }
      if (title != null && title.isNotEmpty) _qTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _dragMs = 0;
    });

    _recordHeardTrack(t);
    _prefetchNext(list, idx);

    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }

    try {
      final streamUrl = await _resolveStreamUrl(t);
      if (seq != _playSeq || !mounted) return;
      if (streamUrl != null && streamUrl.isNotEmpty) {
        final ctrl = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        ctrl.addListener(() {
          if (mounted && _vc == ctrl && !_dragging) setState(() {});
        });
        await ctrl.initialize().timeout(const Duration(seconds: 7));
        if (seq != _playSeq || !mounted) {
          unawaited(ctrl.dispose());
          return;
        }
        _vc = ctrl;
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {
      if (t.youtubeVideoId != null) {
        _streamCache.remove(t.youtubeVideoId);
      }
    }

    if (seq == _playSeq && mounted) {
      setState(() => _loadingPlayer = false);
    }
  }

  void _closePlayer() {
    _playSeq++;
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    if (mounted) {
      setState(() {
        _cur = null;
        _queue = [];
        _activeCollection = null;
        _qIdx = -1;
        _qTitle = '';
        _loadingPlayer = false;
        _minimized = false;
        _fullscreenMode = false;
      });
    }
  }

  Future<void> _exitTvApp() async {
    _closePlayer();
    try {
      await SystemNavigator.pop();
    } catch (_) {}
    if (Platform.isAndroid) {
      exit(0);
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _anim.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    _yt.close();
    super.dispose();
  }

  Widget _carouselItems({
    required String title,
    required List<KMCollectionItem> items,
    required bool tv,
    bool circle = false,
    bool favAlbum = false,
    bool autofocusFirst = false,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 19 : 16.5,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: kBlueSoft, size: 20),
            ],
          ),
        ),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 58,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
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
                              child: _CardBtn(
                                autofocus: autofocusFirst && i == 0,
                                radius: circle ? art / 2 : 16,
                                onTap: () => _openCollection(it),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      circle ? art / 2 : 15),
                                  child: Image.network(it.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            if (favAlbum && it.type == KMCollectionType.album)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: _heart(_isFavAlbum(it),
                                    () => _toggleFavAlbum(it),
                                    size: 16),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              circle ? TextAlign.center : TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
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

  Widget _carouselTracks({
    required String title,
    required List<KMTrack> tracks,
    required bool tv,
    required String queueTitle,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: tv ? 19 : 16.5,
                        fontWeight: FontWeight.w800)),
              ),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 20,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(20)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        if (tracks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar músicas...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 62,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (_, i) {
                final t = tracks[i];
                final play = _cur == t;
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: art,
                        height: art,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _CardBtn(
                                radius: 16,
                                active: play,
                                onTap: () =>
                                    _playAt(tracks, i, title: queueTitle),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Image.network(t.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: _heart(
                                  _isFavTrack(t), () => _toggleFavTrack(t),
                                  size: 16),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: play ? kBlueSoft : Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 20 : 17.5,
                      fontWeight: FontWeight.w800)),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 22,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(22)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            itemBuilder: (_, i) {
              final t = tracks[i];
              final play = _cur == t;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _CardBtn(
                  radius: 14,
                  active: play,
                  onTap: () => _playAt(tracks, i, title: queueTitle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: play ? const Color(0xFF0A1D37) : kCardDark,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(t.coverUrl,
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                  width: 46, height: 46, color: Colors.white12)),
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
                                      color: play ? kBlueSoft : Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                        const SizedBox(width: 8),
                        play
                            ? _AudioWaveBars(
                                anim: _anim,
                                playing:
                                    _vc != null && _vc!.value.isPlaying,
                                bars: 4,
                                height: 18,
                              )
                            : const Icon(Icons.play_circle_fill_rounded,
                                color: kBlueSoft, size: 24),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );

  Widget _homeView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shorts Mais Recentes (${_shorts.length})',
          style: TextStyle(color: Colors.white, fontSize: tv ? 21 : 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (_shorts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('A carregar os Shorts de @kmmusichits...', style: TextStyle(color: Colors.white70))),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _shorts.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: tv ? 4 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: tv ? 0.85 : 0.82,
            ),
            itemBuilder: (_, i) {
              final s = _shorts[i];
              return _CardBtn(
                autofocus: tv && i == 0,
                radius: 16,
                active: _cur == s,
                onTap: () => _playAt(_shorts, i, title: 'Shorts Mais Recentes'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(s.coverUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kCardDark)),
                    Container(decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, kAmoledBlack.withOpacity(0.88)],
                        stops: const [0.45, 1.0],
                      ),
                    )),
                    Positioned(left: 10, right: 10, bottom: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing) const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
        ),
        const Text('Deezer Charts & Playlists',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        const Text('Playlists e rankings obtidos diretamente da API do Deezer · vídeos reproduzidos no player KM',
          style: TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 18),
        if (_blocks.isEmpty && !_refreshing)
          _CardBtn(
            onTap: () => _fetchCharts(),
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Text('Carregar Charts do Deezer', style: TextStyle(color: Colors.white)),
            ),
          ),
        for (final b in _blocks) Container(
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCardDark.withOpacity(0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBlueSoft.withOpacity(0.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.name, style: TextStyle(
              color: kBlueSoft, fontSize: tv ? 20 : 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (b.collections.isNotEmpty)
              _carouselItems(title: 'Playlists Deezer', items: b.collections, tv: tv),
            if (b.tracks.isNotEmpty) ...[
              const SizedBox(height: 12),
              _trackList(title: 'Top faixas Deezer', tracks: b.tracks,
                tv: tv, queueTitle: 'Deezer Charts'),
            ],
            if (b.collections.isEmpty && b.tracks.isEmpty)
              const Text('Sem resultados do Deezer para esta categoria.',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 6),
        _carouselItems(title: 'Playlists Deezer Populares', items: _featuredPlaylists, tv: tv),
      ],
    );
  }

  double _mediaAspectRatio(KMTrack t, bool ready) {
    if (t.isShort) {
      if (ready && _vc!.value.aspectRatio > 0) {
        final r = _vc!.value.aspectRatio;
        return r < 0.72 ? r.clamp(0.56, 0.72) : 0.62;
      }
      return 0.62;
    }
    if (ready && _vc!.value.aspectRatio > 0) {
      return _vc!.value.aspectRatio;
    }
    return 16 / 9;
  }

  Widget _fullscreenPlayerOverlay(BuildContext ctx, KMTrack t, bool playing,
      bool ready, int durMs, double maxMs, double posMs) {
    final ar = _mediaAspectRatio(t, ready);
    return Positioned.fill(
      child: Container(
        color: kAmoledBlack,
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                _logoBadge(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kBlueSoft, fontSize: 12)),
                    ],
                  ),
                ),
                _CardBtn(
                  radius: 22,
                  onTap: () => setState(() => _fullscreenMode = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit_rounded,
                            color: kBlueSoft, size: 18),
                        SizedBox(width: 5),
                        Text('Sair ecrã completo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed:
                        _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                  ),
                  Expanded(
                    child: Center(
                      child: _loadingPlayer || !ready
                          ? const CircularProgressIndicator(color: kBluePrimary)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: AspectRatio(
                                aspectRatio: ar,
                                child: VideoPlayer(_vc!),
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed: _qIdx < _queue.length - 1
                        ? () => _playAt(_queue, _qIdx + 1)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded,
                      color: Colors.white),
                  onPressed:
                      _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                ),
                IconButton(
                  icon: Icon(
                    playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: kBluePrimary,
                    size: 36,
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
                  onPressed: _qIdx < _queue.length - 1
                      ? () => _playAt(_queue, _qIdx + 1)
                      : null,
                ),
                if (ready && durMs > 0) ...[
                  Text(_fmt(Duration(milliseconds: posMs.round())),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11)),
                  Expanded(
                    child: Slider(
                      activeColor: kBluePrimary,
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
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11)),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _splitPlayerBody(BuildContext ctx, KMTrack t, bool playing, bool ready,
      int durMs, double maxMs, double posMs, {required bool horizontal}) {
    final ar = _mediaAspectRatio(t, ready);
    final playerCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF07172E), kCardDark],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBluePrimary.withOpacity(0.38)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _loadingPlayer || !ready
                  ? const CircularProgressIndicator(color: kBluePrimary)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: ar,
                        child: VideoPlayer(_vc!),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(t.coverUrl,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(width: 40, height: 40, color: Colors.white12)),
              ),
              const SizedBox(width: 10),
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
                            fontSize: 13.5)),
                    Text(t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white60, fontSize: 11.5)),
                  ],
                ),
              ),
              _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded,
                    color: Colors.white),
                onPressed: _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
              ),
              IconButton(
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: kBluePrimary,
                  size: 32,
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
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                onPressed:
                    _qIdx < _queue.length - 1 ? () => _playAt(_queue, _qIdx + 1) : null,
              ),
            ],
          ),
          if (ready && durMs > 0)
            Row(
              children: [
                Text(_fmt(Duration(milliseconds: posMs.round())),
                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                Expanded(
                  child: Slider(
                    activeColor: kBluePrimary,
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
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
        ],
      ),
    );

    final relatedCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCardDark.withOpacity(0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBlueSoft.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Músicas relacionadas',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14)),
              Text('${_queue.length} faixas',
                  style: const TextStyle(
                      color: kBlueSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: _queue.length,
              itemBuilder: (_, i) {
                final item = _queue[i];
                final act = i == _qIdx;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _CardBtn(
                    radius: 12,
                    active: act,
                    onTap: () => _playAt(_queue, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: act ? const Color(0xFF0A1D37) : kCardDark,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              item.coverUrl,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 42,
                                height: 42,
                                color: const Color(0xFF0C1A2E),
                                child: const Icon(Icons.music_note_rounded,
                                    color: kBlueSoft, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: act ? kBlueSoft : Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                                Text(item.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 11)),
                              ],
                            ),
                          ),
                          _heart(_isFavTrack(item), () => _toggleFavTrack(item),
                              size: 17),
                          const SizedBox(width: 8),
                          act
                              ? _AudioWaveBars(
                                  anim: _anim,
                                  playing: playing,
                                  bars: 4,
                                  height: 16,
                                )
                              : const Icon(Icons.play_arrow_rounded,
                                  color: kBlueSoft),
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

    if (horizontal) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: t.isShort ? 5 : 7, child: playerCard),
          const SizedBox(width: 14),
          Expanded(flex: t.isShort ? 7 : 5, child: relatedCard),
        ],
      );
    }

    return Column(
      children: [
        Expanded(flex: t.isShort ? 6 : 5, child: playerCard),
        const SizedBox(height: 10),
        Expanded(flex: 5, child: relatedCard),
      ],
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;

    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 22 : 14, 8, tv ? 22 : 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              _CardBtn(
                autofocus: tv,
                radius: 20,
                onTap: () => setState(() {
                  _minimized = true;
                  _fullscreenMode = false;
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_qTitle.isNotEmpty ? _qTitle : t.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
              if (col != null && col.type == KMCollectionType.album) ...[
                _heart(_isFavAlbum(col), () => _toggleFavAlbum(col), size: 18),
                const SizedBox(width: 8),
              ],
              _AudioWaveBars(
                  anim: _anim, playing: playing, bars: 5, height: 18),
              const SizedBox(width: 10),
              _CardBtn(
                radius: 20,
                onTap: () => setState(() => _fullscreenMode = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [kBluePrimary, kBlueDeep]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fullscreen_rounded,
                          color: Colors.white, size: 17),
                      SizedBox(width: 5),
                      Text('Ecrã completo',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _splitPlayerBody(
                ctx, t, playing, ready, durMs, maxMs, posMs,
                horizontal: tv),
          ),
        ],
      ),
    );
  }

  Widget _miniPlayer(bool tv, bool ready, int durMs, double maxMs, double posMs,
      double ar) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 24 : 12, 4, tv ? 24 : 12, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFF071933).withOpacity(0.96),
                  const Color(0xFF040A14).withOpacity(0.96),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBluePrimary.withOpacity(0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 6, 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: t.isShort ? 44 : 64,
                          height: 44,
                          child: !_loadingPlayer && ready
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                      width: ar * 44,
                                      height: 44,
                                      child: VideoPlayer(_vc!)),
                                )
                              : Image.network(t.coverUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 10),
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
                                      fontSize: 13)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                      _heart(_isFavTrack(t), () => _toggleFavTrack(t), size: 17),
                      const SizedBox(width: 4),
                      _AudioWaveBars(
                        anim: _anim,
                        playing: playing,
                        bars: 5,
                        height: 18,
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kBlueSoft),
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
                        icon: const Icon(Icons.fullscreen_rounded,
                            color: Colors.white, size: 19),
                        onPressed: () => setState(() {
                          _minimized = false;
                          _fullscreenMode = true;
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
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(kBluePrimary),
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
    final ready = _vc != null && _vc!.value.isInitialized;
    final ar = _cur != null ? _mediaAspectRatio(_cur!, ready) : (16 / 9);
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final pal = _cur != null
        ? _bluePalette('${_cur!.title}__${_cur!.artist}')
        : (_tab == 0 && _homeBlocks.isNotEmpty)
            ? _bluePalette(_homeBlocks.first.name)
            : _bluePalette('km_blue_$_tab');

    return Scaffold(
      bottomNavigationBar: tv
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _tab,
              onTap: _selectTab,
              backgroundColor: kAmoledBlack,
              selectedItemColor: kBluePrimary,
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
      body: _AmoledBlueBg(
        colors: pal,
        anim: _anim,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, tv ? 16 : 12, 20, 10),
                    child: tv
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: _logoBadge(size: 46),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                      sigmaX: 14, sigmaY: 14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: kGlassPill,
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                          color: kBlueSoft.withOpacity(0.24)),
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
                                            child: _CardBtn(
                                              radius: 22,
                                              active: _tab == e.key,
                                              onTap: () => _selectTab(e.key),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 15,
                                                        vertical: 7),
                                                decoration: BoxDecoration(
                                                  color: _tab == e.key
                                                      ? kBluePrimary
                                                          .withOpacity(0.25)
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(22),
                                                ),
                                                child: Text(e.value,
                                                    style: TextStyle(
                                                        color: _tab == e.key
                                                            ? Colors.white
                                                            : Colors.white70,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            _tab == e.key
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500)),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        _subBtn(() => launchUrl(
                                            Uri.parse(kSubscribeUrl),
                                            mode: LaunchMode
                                                .externalApplication)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _tvExitBtn(_exitTvApp),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _logoBadge(size: 40),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: _TopCenterStatus(
                                    stage: _introStage,
                                    greetingText: _greetingText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _subBtn(
                                  () => launchUrl(Uri.parse(kSubscribeUrl),
                                      mode: LaunchMode.externalApplication),
                                  compact: true),
                            ],
                          ),
                  ),
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: kBluePrimary))
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: (_cur != null && !_minimized)
                                  ? _playerView(
                                      context, tv, ready, durMs, maxMs, posMs)
                                  : SingleChildScrollView(
                                      controller: _scrollCtrl,
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 10, 20, 24),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_tab == 0) _homeView(tv),
                                          if (_tab == 1) _chartsView(tv),
                                          if (_tab == 2)
                                            Container(
                                              padding: const EdgeInsets.all(18),
                                              decoration: BoxDecoration(
                                                  color: kCardDark,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          18)),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  TextField(
                                                    autofocus: tv,
                                                    controller: _searchCtrl,
                                                    style: const TextStyle(
                                                        color: Colors.white),
                                                    onChanged: _onSearch,
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          'Pesquisar música, artista ou álbum',
                                                      prefixIcon: const Icon(
                                                          Icons.search,
                                                          color: kBlueSoft),
                                                      filled: true,
                                                      fillColor: const Color(
                                                          0xFF0C1829),
                                                      border: OutlineInputBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      30),
                                                          borderSide:
                                                              BorderSide.none),
                                                    ),
                                                  ),
                                                  if (_searching)
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.all(20),
                                                      child: Center(
                                                          child:
                                                              CircularProgressIndicator(
                                                                  color:
                                                                      kBluePrimary)),
                                                    )
                                                  else ...[
                                                    if (_searchAlbums
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 18),
                                                      _carouselItems(
                                                          title: 'Álbuns',
                                                          items: _searchAlbums,
                                                          tv: tv,
                                                          favAlbum: true),
                                                    ],
                                                    if (_searchTracks
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 20),
                                                      _trackList(
                                                          title: 'Músicas',
                                                          tracks:
                                                              _searchTracks,
                                                          tv: tv,
                                                          queueTitle:
                                                              'Pesquisa'),
                                                    ],
                                                  ],
                                                ],
                                              ),
                                            ),
                                          if (_tab == 3) ...[
                                            _carouselItems(
                                                title: 'Álbuns Favoritos',
                                                items: _favAlbums,
                                                tv: tv,
                                                favAlbum: true,
                                                autofocusFirst: tv &&
                                                    _favAlbums.isNotEmpty),
                                            const SizedBox(height: 22),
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
                  if (_cur != null && _minimized)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: _miniPlayer(tv, ready, durMs, maxMs, posMs, ar),
                    ),
                ],
              ),
              if (_cur != null && !_minimized && _fullscreenMode)
                _fullscreenPlayerOverlay(context, _cur!,
                    ready && _vc!.value.isPlaying, ready, durMs, maxMs, posMs),
            ],
          ),
        ),
      ),
    );
  }
}
), '')
            .trim();
        tracks = await _searchYtMusicTracks('${item.title} $sub', limit: 15);
      }
    } catch (_) {}
    if (tracks.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível carregar as músicas desta playlist. Tenta novamente.'),
        ));
      }
      return;
    }
    await _playAt(tracks, 0, title: item.title, collection: item);
  }

  List<KMTrack> _catalogTracksPool() {
    final out = <KMTrack>[];
    final seen = <String>{};
    for (final t in [
      ..._trendingTracks,
      ..._heardTracks,
      for (final b in _blocks) ...b.tracks,
    ]) {
      final key = (t.youtubeVideoId ?? t.favKey).trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(t);
      }
    }
    return out;
  }

  List<KMCollectionItem> _catalogCollectionsPool() {
    final out = <KMCollectionItem>[];
    final seen = <String>{};
    for (final c in [
      ..._featuredPlaylists,
      ..._featuredArtists,
      ..._homeAlbums,
      for (final b in _blocks) ...b.collections,
      for (final b in _homeBlocks) ...b.collections,
    ]) {
      final key = c.favKey.trim();
      if (key.isNotEmpty && seen.add(key)) {
        out.add(c);
      }
    }
    return out;
  }

  void _onSearch(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 240), () async {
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

      // Correspondência imediata com as faixas e coleções já carregadas nos Charts
      final lower = clean.toLowerCase();
      final localTracks = _catalogTracksPool()
          .where((t) =>
              t.title.toLowerCase().contains(lower) ||
              t.artist.toLowerCase().contains(lower) ||
              t.category.toLowerCase().contains(lower))
          .toList();
      final localCollections = _catalogCollectionsPool()
          .where((c) =>
              c.title.toLowerCase().contains(lower) ||
              c.subtitle.toLowerCase().contains(lower))
          .toList();

      if (mounted) {
        setState(() {
          _searchTracks = localTracks;
          _searchAlbums = localCollections;
          _searching = true;
        });
      }

      try {
        final res = await Future.wait([
          _searchYtMusicTracks('$clean music', limit: 20),
          _searchYtMusicCollections(clean, KMCollectionType.album, limit: 10),
          _searchYtMusicCollections(clean, KMCollectionType.playlist, limit: 8),
        ]);
        if (!mounted) return;

        final mergedTracks = <KMTrack>[];
        final seenTracks = <String>{};
        for (final t in [...localTracks, ...(res[0] as List<KMTrack>)]) {
          final key = (t.youtubeVideoId ?? t.favKey).trim();
          if (key.isNotEmpty && seenTracks.add(key)) {
            mergedTracks.add(t);
          }
        }

        final mergedCollections = <KMCollectionItem>[];
        final seenCols = <String>{};
        for (final c in [
          ...localCollections,
          ...(res[1] as List<KMCollectionItem>),
          ...(res[2] as List<KMCollectionItem>),
        ]) {
          final key = c.favKey.trim();
          if (key.isNotEmpty && seenCols.add(key)) {
            mergedCollections.add(c);
          }
        }

        setState(() {
          _searchTracks = mergedTracks;
          _searchAlbums = mergedCollections;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  String _cleanQuery(String input) {
    return input
        .replaceAll(
            RegExp(r'\((official.*?|audio|video|lyrics|hd|4k|remaster.*?)\)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'\[(official.*?|audio|video|lyrics|hd|4k)\]',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<String?> _resolveStreamUrl(KMTrack t) async {
    var vid = t.youtubeVideoId;
    final queryKey =
        '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
    if (vid == null || vid.isEmpty) {
      vid = _idCache[queryKey];
    }
    if (vid == null || vid.isEmpty) {
      try {
        final cleanTitle = _cleanQuery(t.title);
        final cleanArtist = _cleanQuery(t.artist);
        final query = t.isShort
            ? '$cleanTitle $cleanArtist short'
            : '$cleanArtist $cleanTitle';
        final res = await _yt.search
            .search(query)
            .timeout(const Duration(seconds: 4));
        if (res.isNotEmpty) {
          vid = res.first.id.value;
          _idCache[queryKey] = vid;
          t.youtubeVideoId = vid;
        }
      } catch (_) {}
    }
    if (vid == null || vid.isEmpty) return null;
    t.youtubeVideoId = vid;

    final cachedUrl = _streamCache[vid];
    if (cachedUrl != null && cachedUrl.isNotEmpty) {
      return cachedUrl;
    }

    try {
      final man = await _yt.videos.streamsClient
          .getManifest(vid)
          .timeout(const Duration(seconds: 5));

      // Tenta primeiro um stream muxed rápido/leve e cai para audioOnly se necessário
      final muxedList = man.muxed.sortByVideoQuality();
      String? url;
      if (muxedList.isNotEmpty) {
        url = muxedList.last.url.toString();
      } else if (man.audioOnly.isNotEmpty) {
        url = man.audioOnly.withHighestBitrate().url.toString();
      }

      if (url != null && url.isNotEmpty) {
        _streamCache[vid] = url;
        unawaited(_savePlaybackCache());
        return url;
      }
    } catch (_) {}
    return null;
  }

  void _prefetchNext(List<KMTrack> list, int idx) {
    final nextIdx = idx + 1;
    if (nextIdx >= 0 && nextIdx < list.length) {
      unawaited(_resolveStreamUrl(list[nextIdx]));
    }
  }

  Future<void> _playAt(List<KMTrack> list, int idx,
      {String? title, KMCollectionItem? collection}) async {
    if (idx < 0 || idx >= list.length) return;
    final seq = ++_playSeq;
    final t = list[idx];
    setState(() {
      _queue = list;
      _qIdx = idx;
      _cur = t;
      if (collection != null) {
        _activeCollection = collection;
      } else if (title != null && title.isNotEmpty) {
        _activeCollection = null;
      }
      if (title != null && title.isNotEmpty) _qTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _dragMs = 0;
    });

    _recordHeardTrack(t);
    _prefetchNext(list, idx);

    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }

    try {
      final streamUrl = await _resolveStreamUrl(t);
      if (seq != _playSeq || !mounted) return;
      if (streamUrl != null && streamUrl.isNotEmpty) {
        final ctrl = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        ctrl.addListener(() {
          if (mounted && _vc == ctrl && !_dragging) setState(() {});
        });
        await ctrl.initialize().timeout(const Duration(seconds: 7));
        if (seq != _playSeq || !mounted) {
          unawaited(ctrl.dispose());
          return;
        }
        _vc = ctrl;
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {
      if (t.youtubeVideoId != null) {
        _streamCache.remove(t.youtubeVideoId);
      }
    }

    if (seq == _playSeq && mounted) {
      setState(() => _loadingPlayer = false);
    }
  }

  void _closePlayer() {
    _playSeq++;
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    if (mounted) {
      setState(() {
        _cur = null;
        _queue = [];
        _activeCollection = null;
        _qIdx = -1;
        _qTitle = '';
        _loadingPlayer = false;
        _minimized = false;
        _fullscreenMode = false;
      });
    }
  }

  Future<void> _exitTvApp() async {
    _closePlayer();
    try {
      await SystemNavigator.pop();
    } catch (_) {}
    if (Platform.isAndroid) {
      exit(0);
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _anim.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) {
      unawaited(oldVc.dispose());
    }
    _yt.close();
    super.dispose();
  }

  Widget _carouselItems({
    required String title,
    required List<KMCollectionItem> items,
    required bool tv,
    bool circle = false,
    bool favAlbum = false,
    bool autofocusFirst = false,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 19 : 16.5,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  color: kBlueSoft, size: 20),
            ],
          ),
        ),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 58,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final it = items[i];
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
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
                              child: _CardBtn(
                                autofocus: autofocusFirst && i == 0,
                                radius: circle ? art / 2 : 16,
                                onTap: () => _openCollection(it),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      circle ? art / 2 : 15),
                                  child: Image.network(it.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            if (favAlbum && it.type == KMCollectionType.album)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: _heart(_isFavAlbum(it),
                                    () => _toggleFavAlbum(it),
                                    size: 16),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign:
                              circle ? TextAlign.center : TextAlign.start,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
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

  Widget _carouselTracks({
    required String title,
    required List<KMTrack> tracks,
    required bool tv,
    required String queueTitle,
  }) {
    final w = tv ? 186.0 : 142.0;
    final art = tv ? 166.0 : 124.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: tv ? 19 : 16.5,
                        fontWeight: FontWeight.w800)),
              ),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 20,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(20)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        if (tracks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kCardDark, borderRadius: BorderRadius.circular(14)),
            child: const Text('A carregar músicas...',
                style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          )
        else
          SizedBox(
            height: art + 62,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (_, i) {
                final t = tracks[i];
                final play = _cur == t;
                return Container(
                  width: w,
                  margin: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: art,
                        height: art,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: _CardBtn(
                                radius: 16,
                                active: play,
                                onTap: () =>
                                    _playAt(tracks, i, title: queueTitle),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Image.network(t.coverUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF0A1628),
                                          child: const Icon(
                                              Icons.music_note_rounded,
                                              color: kBlueSoft,
                                              size: 32))),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: _heart(
                                  _isFavTrack(t), () => _toggleFavTrack(t),
                                  size: 16),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: play ? kBlueSoft : Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: tv ? 20 : 17.5,
                      fontWeight: FontWeight.w800)),
              if (tracks.isNotEmpty)
                _CardBtn(
                  radius: 22,
                  onTap: () => _playAt(tracks, 0, title: queueTitle),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [kBluePrimary, kBlueDeep]),
                        borderRadius: BorderRadius.circular(22)),
                    child: const Text('Tocar tudo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tracks.length,
            itemBuilder: (_, i) {
              final t = tracks[i];
              final play = _cur == t;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _CardBtn(
                  radius: 14,
                  active: play,
                  onTap: () => _playAt(tracks, i, title: queueTitle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: play ? const Color(0xFF0A1D37) : kCardDark,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(t.coverUrl,
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                  width: 46, height: 46, color: Colors.white12)),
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
                                      color: play ? kBlueSoft : Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white54, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                        const SizedBox(width: 8),
                        play
                            ? _AudioWaveBars(
                                anim: _anim,
                                playing:
                                    _vc != null && _vc!.value.isPlaying,
                                bars: 4,
                                height: 18,
                              )
                            : const Icon(Icons.play_circle_fill_rounded,
                                color: kBlueSoft, size: 24),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );

  Widget _homeView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shorts Mais Recentes (${_shorts.length})',
          style: TextStyle(color: Colors.white, fontSize: tv ? 21 : 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (_shorts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('A carregar os Shorts de @kmmusichits...', style: TextStyle(color: Colors.white70))),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _shorts.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: tv ? 4 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
              childAspectRatio: tv ? 0.85 : 0.82,
            ),
            itemBuilder: (_, i) {
              final s = _shorts[i];
              return _CardBtn(
                autofocus: tv && i == 0,
                radius: 16,
                active: _cur == s,
                onTap: () => _playAt(_shorts, i, title: 'Shorts Mais Recentes'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(s.coverUrl, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kCardDark)),
                    Container(decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, kAmoledBlack.withOpacity(0.88)],
                        stops: const [0.45, 1.0],
                      ),
                    )),
                    Positioned(left: 10, right: 10, bottom: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing) const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
        ),
        const Text('Spotify Charts & Playlists',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        const Text('Playlists públicas como referência · reprodução de vídeo através do YouTube',
          style: TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 18),
        for (final b in _blocks) Container(
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCardDark.withOpacity(0.88),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBlueSoft.withOpacity(0.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(b.name, style: TextStyle(
                color: kBlueSoft, fontSize: tv ? 20 : 17, fontWeight: FontWeight.w800))),
              _CardBtn(
                radius: 18,
                onTap: () {
                  final section = _chartSections.firstWhere(
                    (s) => s['id'] == b.id, orElse: () => const <String, String>{});
                  final spotifyId = section['spotifyId'];
                  if (spotifyId != null) {
                    launchUrl(Uri.parse('https://open.spotify.com/playlist/$spotifyId'),
                      mode: LaunchMode.externalApplication);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1DB954).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF1DB954).withOpacity(0.5)),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.open_in_new_rounded, color: Color(0xFF1DB954), size: 15),
                    SizedBox(width: 5),
                    Text('Spotify', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 5),
            const Text('Faixas correspondentes encontradas no YouTube',
              style: TextStyle(color: Colors.white38, fontSize: 10)),
            const SizedBox(height: 12),
            _carouselTracks(title: 'Ouvir na KM', tracks: b.tracks, tv: tv, queueTitle: b.name),
          ]),
        ),
        const SizedBox(height: 6),
        _carouselItems(title: 'Artistas em Destaque', items: _featuredArtists, tv: tv, circle: true),
        const SizedBox(height: 22),
        _carouselItems(title: 'Playlists Públicas Recomendadas', items: _featuredPlaylists, tv: tv),
      ],
    );
  }

  double _mediaAspectRatio(KMTrack t, bool ready) {
    if (t.isShort) {
      if (ready && _vc!.value.aspectRatio > 0) {
        final r = _vc!.value.aspectRatio;
        return r < 0.72 ? r.clamp(0.56, 0.72) : 0.62;
      }
      return 0.62;
    }
    if (ready && _vc!.value.aspectRatio > 0) {
      return _vc!.value.aspectRatio;
    }
    return 16 / 9;
  }

  Widget _fullscreenPlayerOverlay(BuildContext ctx, KMTrack t, bool playing,
      bool ready, int durMs, double maxMs, double posMs) {
    final ar = _mediaAspectRatio(t, ready);
    return Positioned.fill(
      child: Container(
        color: kAmoledBlack,
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                _logoBadge(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kBlueSoft, fontSize: 12)),
                    ],
                  ),
                ),
                _CardBtn(
                  radius: 22,
                  onTap: () => setState(() => _fullscreenMode = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit_rounded,
                            color: kBlueSoft, size: 18),
                        SizedBox(width: 5),
                        Text('Sair ecrã completo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed:
                        _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                  ),
                  Expanded(
                    child: Center(
                      child: _loadingPlayer || !ready
                          ? const CircularProgressIndicator(color: kBluePrimary)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: AspectRatio(
                                aspectRatio: ar,
                                child: VideoPlayer(_vc!),
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded,
                        color: kBlueSoft, size: 36),
                    onPressed: _qIdx < _queue.length - 1
                        ? () => _playAt(_queue, _qIdx + 1)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded,
                      color: Colors.white),
                  onPressed:
                      _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                ),
                IconButton(
                  icon: Icon(
                    playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: kBluePrimary,
                    size: 36,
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
                  onPressed: _qIdx < _queue.length - 1
                      ? () => _playAt(_queue, _qIdx + 1)
                      : null,
                ),
                if (ready && durMs > 0) ...[
                  Text(_fmt(Duration(milliseconds: posMs.round())),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11)),
                  Expanded(
                    child: Slider(
                      activeColor: kBluePrimary,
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
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11)),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _splitPlayerBody(BuildContext ctx, KMTrack t, bool playing, bool ready,
      int durMs, double maxMs, double posMs, {required bool horizontal}) {
    final ar = _mediaAspectRatio(t, ready);
    final playerCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF07172E), kCardDark],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBluePrimary.withOpacity(0.38)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: _loadingPlayer || !ready
                  ? const CircularProgressIndicator(color: kBluePrimary)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: ar,
                        child: VideoPlayer(_vc!),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(t.coverUrl,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Container(width: 40, height: 40, color: Colors.white12)),
              ),
              const SizedBox(width: 10),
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
                            fontSize: 13.5)),
                    Text(t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white60, fontSize: 11.5)),
                  ],
                ),
              ),
              _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded,
                    color: Colors.white),
                onPressed: _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
              ),
              IconButton(
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: kBluePrimary,
                  size: 32,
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
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                onPressed:
                    _qIdx < _queue.length - 1 ? () => _playAt(_queue, _qIdx + 1) : null,
              ),
            ],
          ),
          if (ready && durMs > 0)
            Row(
              children: [
                Text(_fmt(Duration(milliseconds: posMs.round())),
                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                Expanded(
                  child: Slider(
                    activeColor: kBluePrimary,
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
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
        ],
      ),
    );

    final relatedCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCardDark.withOpacity(0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBlueSoft.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Músicas relacionadas',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14)),
              Text('${_queue.length} faixas',
                  style: const TextStyle(
                      color: kBlueSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: _queue.length,
              itemBuilder: (_, i) {
                final item = _queue[i];
                final act = i == _qIdx;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _CardBtn(
                    radius: 12,
                    active: act,
                    onTap: () => _playAt(_queue, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: act ? const Color(0xFF0A1D37) : kCardDark,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              item.coverUrl,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 42,
                                height: 42,
                                color: const Color(0xFF0C1A2E),
                                child: const Icon(Icons.music_note_rounded,
                                    color: kBlueSoft, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: act ? kBlueSoft : Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                                Text(item.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 11)),
                              ],
                            ),
                          ),
                          _heart(_isFavTrack(item), () => _toggleFavTrack(item),
                              size: 17),
                          const SizedBox(width: 8),
                          act
                              ? _AudioWaveBars(
                                  anim: _anim,
                                  playing: playing,
                                  bars: 4,
                                  height: 16,
                                )
                              : const Icon(Icons.play_arrow_rounded,
                                  color: kBlueSoft),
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

    if (horizontal) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: t.isShort ? 5 : 7, child: playerCard),
          const SizedBox(width: 14),
          Expanded(flex: t.isShort ? 7 : 5, child: relatedCard),
        ],
      );
    }

    return Column(
      children: [
        Expanded(flex: t.isShort ? 6 : 5, child: playerCard),
        const SizedBox(height: 10),
        Expanded(flex: 5, child: relatedCard),
      ],
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;

    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 22 : 14, 8, tv ? 22 : 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              _CardBtn(
                autofocus: tv,
                radius: 20,
                onTap: () => setState(() {
                  _minimized = true;
                  _fullscreenMode = false;
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_qTitle.isNotEmpty ? _qTitle : t.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
              if (col != null && col.type == KMCollectionType.album) ...[
                _heart(_isFavAlbum(col), () => _toggleFavAlbum(col), size: 18),
                const SizedBox(width: 8),
              ],
              _AudioWaveBars(
                  anim: _anim, playing: playing, bars: 5, height: 18),
              const SizedBox(width: 10),
              _CardBtn(
                radius: 20,
                onTap: () => setState(() => _fullscreenMode = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [kBluePrimary, kBlueDeep]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fullscreen_rounded,
                          color: Colors.white, size: 17),
                      SizedBox(width: 5),
                      Text('Ecrã completo',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _splitPlayerBody(
                ctx, t, playing, ready, durMs, maxMs, posMs,
                horizontal: tv),
          ),
        ],
      ),
    );
  }

  Widget _miniPlayer(bool tv, bool ready, int durMs, double maxMs, double posMs,
      double ar) {
    final t = _cur!;
    final playing = ready && _vc!.value.isPlaying;
    return Padding(
      padding: EdgeInsets.fromLTRB(tv ? 24 : 12, 4, tv ? 24 : 12, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFF071933).withOpacity(0.96),
                  const Color(0xFF040A14).withOpacity(0.96),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBluePrimary.withOpacity(0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 6, 4),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: t.isShort ? 44 : 64,
                          height: 44,
                          child: !_loadingPlayer && ready
                              ? FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                      width: ar * 44,
                                      height: 44,
                                      child: VideoPlayer(_vc!)),
                                )
                              : Image.network(t.coverUrl, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 10),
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
                                      fontSize: 13)),
                              Text(t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                      _heart(_isFavTrack(t), () => _toggleFavTrack(t), size: 17),
                      const SizedBox(width: 4),
                      _AudioWaveBars(
                        anim: _anim,
                        playing: playing,
                        bars: 5,
                        height: 18,
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kBlueSoft),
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
                        icon: const Icon(Icons.fullscreen_rounded,
                            color: Colors.white, size: 19),
                        onPressed: () => setState(() {
                          _minimized = false;
                          _fullscreenMode = true;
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
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(kBluePrimary),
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
    final ready = _vc != null && _vc!.value.isInitialized;
    final ar = _cur != null ? _mediaAspectRatio(_cur!, ready) : (16 / 9);
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final pal = _cur != null
        ? _bluePalette('${_cur!.title}__${_cur!.artist}')
        : (_tab == 0 && _homeBlocks.isNotEmpty)
            ? _bluePalette(_homeBlocks.first.name)
            : _bluePalette('km_blue_$_tab');

    return Scaffold(
      bottomNavigationBar: tv
          ? null
          : BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _tab,
              onTap: _selectTab,
              backgroundColor: kAmoledBlack,
              selectedItemColor: kBluePrimary,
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
      body: _AmoledBlueBg(
        colors: pal,
        anim: _anim,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, tv ? 16 : 12, 20, 10),
                    child: tv
                        ? Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: _logoBadge(size: 46),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                      sigmaX: 14, sigmaY: 14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: kGlassPill,
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                          color: kBlueSoft.withOpacity(0.24)),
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
                                            child: _CardBtn(
                                              radius: 22,
                                              active: _tab == e.key,
                                              onTap: () => _selectTab(e.key),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 15,
                                                        vertical: 7),
                                                decoration: BoxDecoration(
                                                  color: _tab == e.key
                                                      ? kBluePrimary
                                                          .withOpacity(0.25)
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(22),
                                                ),
                                                child: Text(e.value,
                                                    style: TextStyle(
                                                        color: _tab == e.key
                                                            ? Colors.white
                                                            : Colors.white70,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            _tab == e.key
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500)),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        _subBtn(() => launchUrl(
                                            Uri.parse(kSubscribeUrl),
                                            mode: LaunchMode
                                                .externalApplication)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _tvExitBtn(_exitTvApp),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              _logoBadge(size: 40),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Center(
                                  child: _TopCenterStatus(
                                    stage: _introStage,
                                    greetingText: _greetingText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _subBtn(
                                  () => launchUrl(Uri.parse(kSubscribeUrl),
                                      mode: LaunchMode.externalApplication),
                                  compact: true),
                            ],
                          ),
                  ),
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: kBluePrimary))
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: (_cur != null && !_minimized)
                                  ? _playerView(
                                      context, tv, ready, durMs, maxMs, posMs)
                                  : SingleChildScrollView(
                                      controller: _scrollCtrl,
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 10, 20, 24),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_tab == 0) _homeView(tv),
                                          if (_tab == 1) _chartsView(tv),
                                          if (_tab == 2)
                                            Container(
                                              padding: const EdgeInsets.all(18),
                                              decoration: BoxDecoration(
                                                  color: kCardDark,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          18)),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  TextField(
                                                    autofocus: tv,
                                                    controller: _searchCtrl,
                                                    style: const TextStyle(
                                                        color: Colors.white),
                                                    onChanged: _onSearch,
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          'Pesquisar música, artista ou álbum',
                                                      prefixIcon: const Icon(
                                                          Icons.search,
                                                          color: kBlueSoft),
                                                      filled: true,
                                                      fillColor: const Color(
                                                          0xFF0C1829),
                                                      border: OutlineInputBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      30),
                                                          borderSide:
                                                              BorderSide.none),
                                                    ),
                                                  ),
                                                  if (_searching)
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.all(20),
                                                      child: Center(
                                                          child:
                                                              CircularProgressIndicator(
                                                                  color:
                                                                      kBluePrimary)),
                                                    )
                                                  else ...[
                                                    if (_searchAlbums
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 18),
                                                      _carouselItems(
                                                          title: 'Álbuns',
                                                          items: _searchAlbums,
                                                          tv: tv,
                                                          favAlbum: true),
                                                    ],
                                                    if (_searchTracks
                                                        .isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 20),
                                                      _trackList(
                                                          title: 'Músicas',
                                                          tracks:
                                                              _searchTracks,
                                                          tv: tv,
                                                          queueTitle:
                                                              'Pesquisa'),
                                                    ],
                                                  ],
                                                ],
                                              ),
                                            ),
                                          if (_tab == 3) ...[
                                            _carouselItems(
                                                title: 'Álbuns Favoritos',
                                                items: _favAlbums,
                                                tv: tv,
                                                favAlbum: true,
                                                autofocusFirst: tv &&
                                                    _favAlbums.isNotEmpty),
                                            const SizedBox(height: 22),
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
                  if (_cur != null && _minimized)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: _miniPlayer(tv, ready, durMs, maxMs, posMs, ar),
                    ),
                ],
              ),
              if (_cur != null && !_minimized && _fullscreenMode)
                _fullscreenPlayerOverlay(context, _cur!,
                    ready && _vc!.value.isPlaying, ready, durMs, maxMs, posMs),
            ],
          ),
        ),
      ),
    );
  }
}
