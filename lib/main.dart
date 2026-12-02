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

  Future<File?> _file() async {
    try {
      final d = Directory('${Directory.systemTemp.path}/km_cache');
      if (!await d.exists()) await d.create(recursive: true);
      return File('${d.path}/store.json');
    } catch (_) {
      return null;
    }
  }

  Future<Map> read() async {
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

  Future<void> write(Map<String, dynamic> patch) async {
    final cur = await read()..addAll(patch);
    _mem = Map<String, dynamic>.from(cur);
    try {
      final f = await _file();
      if (f != null) await f.writeAsString(json.encode(cur), flush: true);
    } catch (_) {}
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
  static const _chartSections = [
    {'id': 'classics', 'name': 'Clássicos & Nostalgia', 'q': '80s 90s hits'},
    {'id': 'popdance', 'name': 'Pop & Dance', 'q': 'pop dance hits'},
    {'id': 'electronic', 'name': 'Eletrónica & Vibes', 'q': 'electronic chill'},
    {'id': 'urban', 'name': 'Urban & Global', 'q': 'global hits'},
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

  List<KMTrack> _allShorts = [];
  List<KMTrack> _shorts = [];
  List<KMTrack> _trendingTracks = [];
  List<KMCollectionItem> _featuredPlaylists = [];
  List<KMCollectionItem> _featuredArtists = [];
  List<KMTopicBlock> _blocks = [];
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
  bool _loadingMore = false;
  bool _searching = false;
  bool _loadingPlayer = false;
  bool _dragging = false;
  bool _minimized = false;
  bool _expanded = false;
  bool _tvFullscreen = false;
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

  Future<void> _boot() async {
    final s = await _cache.read();
    if (s.isNotEmpty && mounted) {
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
      });
    }
    await _loadAll(showSpin: _shorts.isEmpty && _featuredPlaylists.isEmpty);
  }

  Future<void> _loadAll({bool showSpin = false}) async {
    if (showSpin && mounted) setState(() => _loading = true);
    final results = await Future.wait([
      _fetchShorts(),
      _fetchCharts(save: false),
    ]);
    final sh = results[0] as List<KMTrack>;
    if (!mounted) return;
    setState(() {
      if (sh.isNotEmpty) {
        _allShorts = sh;
        _shorts = sh.sublist(0, sh.length < _batch ? sh.length : _batch);
      }
      _loading = false;
    });
    await _saveCatalog();
  }

  Future<void> _fetchCharts({bool save = true}) async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      var pl = _featuredPlaylists;
      var ar = _featuredArtists;
      var tr = _trendingTracks;

      final r = await http
          .get(
            Uri.parse('https://api.deezer.com/chart?limit=20&_=$ts'),
            headers: const {'Cache-Control': 'no-cache'},
          )
          .timeout(const Duration(seconds: 7));
      if (r.statusCode == 200) {
        final d = json.decode(r.body);
        if (d['tracks']?['data'] is List) {
          tr = _tracks(d['tracks']['data'], 'Músicas em Alta');
        }
        if (d['playlists']?['data'] is List) {
          pl = (d['playlists']['data'] as List)
              .where((e) => '${e['title'] ?? ''}'.trim().isNotEmpty)
              .map((e) => KMCollectionItem(
                    id: '${e['id'] ?? ''}',
                    title: '${e['title']}'.trim(),
                    subtitle: '${e['user']?['name'] ?? 'Playlist'}'.trim(),
                    coverUrl:
                        '${e['picture_medium'] ?? e['picture_big'] ?? ''}',
                    type: KMCollectionType.playlist,
                    tracklistUrl: e['tracklist']?.toString(),
                  ))
              .toList();
        }
        if (d['artists']?['data'] is List) {
          ar = (d['artists']['data'] as List)
              .where((e) => '${e['name'] ?? ''}'.trim().isNotEmpty)
              .map((e) => KMCollectionItem(
                    id: '${e['id'] ?? ''}',
                    title: '${e['name']}'.trim(),
                    subtitle: 'Artista em Destaque',
                    coverUrl:
                        '${e['picture_medium'] ?? e['picture_big'] ?? ''}',
                    type: KMCollectionType.artist,
                    tracklistUrl: e['tracklist']?.toString(),
                  ))
              .toList();
        }
      }

      final blocks = await Future.wait(_chartSections.map((sec) async {
        final q = Uri.encodeComponent(sec['q']!);
        final name = sec['name']!;
        var tracks = <KMTrack>[];
        var cols = <KMCollectionItem>[];
        try {
          final res = await Future.wait([
            http
                .get(Uri.parse(
                    'https://api.deezer.com/search?q=$q&order=RANKING&limit=10&_=$ts'))
                .timeout(const Duration(seconds: 7)),
            http
                .get(Uri.parse(
                    'https://api.deezer.com/search/playlist?q=$q&limit=8&_=$ts'))
                .timeout(const Duration(seconds: 7)),
          ]);
          if (res[0].statusCode == 200 &&
              json.decode(res[0].body)['data'] is List) {
            tracks = _tracks(json.decode(res[0].body)['data'], name);
          }
          if (res[1].statusCode == 200 &&
              json.decode(res[1].body)['data'] is List) {
            cols = (json.decode(res[1].body)['data'] as List)
                .where((e) => '${e['title'] ?? ''}'.trim().isNotEmpty)
                .map((e) => KMCollectionItem(
                      id: '${e['id'] ?? ''}',
                      title: '${e['title']}'.trim(),
                      subtitle: '${e['user']?['name'] ?? name}'.trim(),
                      coverUrl:
                          '${e['picture_medium'] ?? e['picture_big'] ?? ''}',
                      type: KMCollectionType.playlist,
                      tracklistUrl: e['tracklist']?.toString(),
                    ))
                .toList();
          }
        } catch (_) {}
        return KMTopicBlock(
          id: sec['id']!,
          name: name,
          tracks: tracks,
          collections: cols,
        );
      }));

      if (mounted) {
        setState(() {
          _featuredPlaylists = pl;
          _featuredArtists = ar;
          _trendingTracks = tr;
          _blocks = blocks;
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
      });

  Future<void> _saveFavs() => _cache.write({
        'favTracks': _favTracks.map((e) => e.toJson()).toList(),
        'favAlbums': _favAlbums.map((e) => e.toJson()).toList(),
      });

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
      _tvFullscreen = false;
      if (_cur != null) {
        _minimized = true;
        _expanded = false;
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
            .timeout(const Duration(seconds: 6));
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
                  .timeout(const Duration(seconds: 6));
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
            .timeout(const Duration(seconds: 6));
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
            .timeout(const Duration(seconds: 6));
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
              .timeout(const Duration(seconds: 4));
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

  List<KMTrack> _tracks(List raw, String cat) => raw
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
    var tracks = <KMTrack>[];
    try {
      final url = (item.tracklistUrl != null && item.tracklistUrl!.isNotEmpty)
          ? item.tracklistUrl!
          : (item.type == KMCollectionType.playlist
              ? 'https://api.deezer.com/playlist/${item.id}/tracks?limit=25'
              : item.type == KMCollectionType.artist
                  ? 'https://api.deezer.com/artist/${item.id}/top?limit=25'
                  : 'https://api.deezer.com/album/${item.id}/tracks?limit=25');
      final r =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 7));
      if (r.statusCode == 200) {
        final data = json.decode(r.body)['data'];
        if (data is List) {
          tracks = data
              .where((x) => '${x['title'] ?? ''}'.trim().isNotEmpty)
              .map((x) => KMTrack(
                    title: '${x['title']}'.trim(),
                    artist:
                        '${x['artist']?['name'] ?? (item.type == KMCollectionType.artist ? item.title : item.subtitle)}'
                            .trim(),
                    coverUrl:
                        '${x['album']?['cover_medium'] ?? x['album']?['cover_big'] ?? item.coverUrl}',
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
    await _playAt(tracks, 0, title: item.title, collection: item);
  }

  void _onSearch(String q) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () async {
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
          http
              .get(Uri.parse('https://api.deezer.com/search?q=$enc&limit=25'))
              .timeout(const Duration(seconds: 7)),
          http
              .get(Uri.parse(
                  'https://api.deezer.com/search/album?q=$enc&index=0&limit=40'))
              .timeout(const Duration(seconds: 7)),
        ]);
        if (!mounted) return;
        final seenAlbums = <String>{};
        final albums = <KMCollectionItem>[];
        if (r[1].statusCode == 200 && json.decode(r[1].body)['data'] is List) {
          for (final e in (json.decode(r[1].body)['data'] as List)) {
            final title = '${e['title'] ?? ''}'.trim();
            final subtitle = '${e['artist']?['name'] ?? 'Álbum'}'.trim();
            final id = '${e['id'] ?? ''}'.trim();
            if (title.isEmpty) continue;
            final key =
                '${id}__${title.toLowerCase()}__${subtitle.toLowerCase()}';
            if (seenAlbums.add(key)) {
              albums.add(KMCollectionItem(
                id: id,
                title: title,
                subtitle: subtitle,
                coverUrl: '${e['cover_medium'] ?? e['cover_big'] ?? ''}',
                type: KMCollectionType.album,
                tracklistUrl: e['tracklist']?.toString(),
              ));
            }
          }
        }
        setState(() {
          _searchTracks = r[0].statusCode == 200 &&
                  json.decode(r[0].body)['data'] is List
              ? _tracks(json.decode(r[0].body)['data'], 'Pesquisa')
              : [];
          _searchAlbums = albums;
          _searching = false;
        });
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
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
        final res = await _yt.search
            .search('${t.title} ${t.artist} official')
            .timeout(const Duration(seconds: 5));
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
          .timeout(const Duration(seconds: 6));
      final url = man.muxed.withHighestBitrate().url.toString();
      _streamCache[vid] = url;
      return url;
    } catch (_) {
      return null;
    }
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
      _expanded = false;
      _tvFullscreen = false;
      _dragMs = 0;
    });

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
        await ctrl.initialize().timeout(const Duration(seconds: 8));
        if (seq != _playSeq || !mounted) {
          unawaited(ctrl.dispose());
          return;
        }
        _vc = ctrl;
        await ctrl.play();
        await ctrl.setLooping(t.isShort);
      }
    } catch (_) {}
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
        _expanded = false;
        _tvFullscreen = false;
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

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
                minHeight: 2,
                color: kBluePrimary,
                backgroundColor: Colors.white12),
          ),
        _carouselTracks(
          title: 'Músicas em Alta',
          tracks: _trendingTracks,
          tv: tv,
          queueTitle: 'Músicas em Alta',
        ),
        const SizedBox(height: 22),
        _carouselItems(
          title: 'Playlists em Destaque',
          items: _featuredPlaylists,
          tv: tv,
        ),
        const SizedBox(height: 22),
        _carouselItems(
          title: 'Artistas em Destaque',
          items: _featuredArtists,
          tv: tv,
          circle: true,
        ),
        for (final b in _blocks)
          Container(
            margin: const EdgeInsets.only(top: 24),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF07162B).withOpacity(0.92),
                  kCardDark.withOpacity(0.95),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kBlueSoft.withOpacity(0.22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.name,
                    style: TextStyle(
                        color: kBlueSoft,
                        fontSize: tv ? 20 : 17.5,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                _carouselTracks(
                  title: 'Faixas · ${b.name}',
                  tracks: b.tracks,
                  tv: tv,
                  queueTitle: 'Faixas · ${b.name}',
                ),
                const SizedBox(height: 16),
                _carouselItems(
                  title: 'Seleções · ${b.name}',
                  items: b.collections,
                  tv: tv,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _tvFullscreenOverlay(
      BuildContext ctx, KMTrack t, bool playing, bool ready, int durMs, double maxMs, double posMs) {
    final vidAr = ready && _vc!.value.aspectRatio > 0
        ? _vc!.value.aspectRatio
        : (t.isShort ? (9 / 19.6) : (16 / 9));

    return Positioned.fill(
      child: Container(
        color: kAmoledBlack,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                _logoBadge(size: 38),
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
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kBlueSoft, fontSize: 12)),
                    ],
                  ),
                ),
                _AudioWaveBars(
                    anim: _anim, playing: playing, bars: 5, height: 18),
                const SizedBox(width: 12),
                _CardBtn(
                  autofocus: true,
                  radius: 22,
                  onTap: () => setState(() => _tvFullscreen = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit_rounded,
                            color: kBlueSoft, size: 18),
                        SizedBox(width: 6),
                        Text('Sair do ecrã completo',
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
            const SizedBox(height: 14),
            Expanded(
              child: Center(
                child: _loadingPlayer || !ready
                    ? const CircularProgressIndicator(color: kBluePrimary)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(
                          aspectRatio: vidAr,
                          child: VideoPlayer(_vc!),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded,
                      color: Colors.white, size: 28),
                  onPressed:
                      _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                ),
                IconButton(
                  icon: Icon(
                    playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: kBluePrimary,
                    size: 38,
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
                      color: Colors.white, size: 28),
                  onPressed: _qIdx < _queue.length - 1
                      ? () => _playAt(_queue, _qIdx + 1)
                      : null,
                ),
                const SizedBox(width: 8),
                if (ready && durMs > 0) ...[
                  Text(_fmt(Duration(milliseconds: posMs.round())),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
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
                          const TextStyle(color: Colors.white54, fontSize: 12)),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tvSplitPlayerView(BuildContext ctx, KMTrack t, bool ready, int durMs,
      double maxMs, double posMs) {
    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;
    final isShort = t.isShort;
    // Adaptação 19.6 vertical para Shorts na TV e 16:9 para vídeos musicais
    final double playerAspect = isShort
        ? (9.0 / 19.6)
        : (ready && _vc!.value.aspectRatio > 0
            ? _vc!.value.aspectRatio
            : (16.0 / 9.0));

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
      child: Column(
        children: [
          Row(
            children: [
              _CardBtn(
                autofocus: true,
                radius: 20,
                onTap: () => setState(() {
                  _minimized = true;
                  _tvFullscreen = false;
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _qTitle.isNotEmpty
                      ? _qTitle
                      : (isShort ? 'Shorts (19.6)' : t.category),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w700),
                ),
              ),
              if (col != null && col.type == KMCollectionType.album) ...[
                _heart(_isFavAlbum(col), () => _toggleFavAlbum(col), size: 18),
                const SizedBox(width: 10),
              ],
              _AudioWaveBars(
                  anim: _anim, playing: playing, bars: 5, height: 18),
              if (!isShort) ...[
                const SizedBox(width: 12),
                _CardBtn(
                  radius: 20,
                  onTap: () => setState(() => _tvFullscreen = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 7),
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
                        SizedBox(width: 6),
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
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Esquerda: leitor maior adaptado ao ecrã da TV
                Expanded(
                  flex: isShort ? 5 : 7,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF07172E), kCardDark],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border:
                          Border.all(color: kBluePrimary.withOpacity(0.38)),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: _loadingPlayer || !ready
                                ? const CircularProgressIndicator(
                                    color: kBluePrimary)
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: AspectRatio(
                                      aspectRatio: playerAspect,
                                      child: VideoPlayer(_vc!),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(t.coverUrl,
                                  width: 42,
                                  height: 42,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                      width: 42,
                                      height: 42,
                                      color: Colors.white12)),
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
                                          fontSize: 14)),
                                  Text(t.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white60,
                                          fontSize: 12)),
                                ],
                              ),
                            ),
                            _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                            IconButton(
                              icon: const Icon(Icons.skip_previous_rounded,
                                  color: Colors.white),
                              onPressed: _qIdx > 0
                                  ? () => _playAt(_queue, _qIdx - 1)
                                  : null,
                            ),
                            IconButton(
                              icon: Icon(
                                playing
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.play_circle_filled_rounded,
                                color: kBluePrimary,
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
                              onPressed: _qIdx < _queue.length - 1
                                  ? () => _playAt(_queue, _qIdx + 1)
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
                                    await _vc!
                                        .seekTo(Duration(milliseconds: v.round()));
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
                ),
                const SizedBox(width: 16),
                // Direita: músicas relacionadas / fila
                Expanded(
                  flex: isShort ? 7 : 5,
                  child: Container(
                    padding: const EdgeInsets.all(14),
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
                                    fontSize: 15)),
                            Text('${_queue.length} faixas',
                                style: const TextStyle(
                                    color: kBlueSoft,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _queue.length,
                            itemBuilder: (_, i) {
                              final item = _queue[i];
                              final act = i == _qIdx;
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: _CardBtn(
                                  radius: 12,
                                  active: act,
                                  onTap: () => _playAt(_queue, i),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: act
                                          ? const Color(0xFF0A1D37)
                                          : kCardDark,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: Image.network(
                                            item.coverUrl,
                                            width: 44,
                                            height: 44,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                Container(
                                              width: 44,
                                              height: 44,
                                              color: const Color(0xFF0C1A2E),
                                              child: const Icon(
                                                  Icons.music_note_rounded,
                                                  color: kBlueSoft,
                                                  size: 20),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(item.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      color: act
                                                          ? kBlueSoft
                                                          : Colors.white,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 13.5)),
                                              Text(item.artist,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      color: Colors.white54,
                                                      fontSize: 11.5)),
                                            ],
                                          ),
                                        ),
                                        _heart(
                                            _isFavTrack(item),
                                            () => _toggleFavTrack(item),
                                            size: 17),
                                        const SizedBox(width: 8),
                                        act
                                            ? _AudioWaveBars(
                                                anim: _anim,
                                                playing: playing,
                                                bars: 4,
                                                height: 16,
                                              )
                                            : const Icon(
                                                Icons.play_arrow_rounded,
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
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _playerView(BuildContext ctx, bool tv, bool ready, int durMs,
      double maxMs, double posMs, double h, double ar) {
    final t = _cur!;
    if (tv) {
      return _tvSplitPlayerView(ctx, t, ready, durMs, maxMs, posMs);
    }

    final playing = ready && _vc!.value.isPlaying;
    final col = _activeCollection;
    final effH = _expanded
        ? (MediaQuery.of(ctx).size.height * 0.54).clamp(260.0, 520.0)
        : h;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _CardBtn(
                radius: 20,
                onTap: () => setState(() => _minimized = true),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: kCardDark,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Diminuir',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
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
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                      color: _expanded
                          ? kBluePrimary.withOpacity(0.28)
                          : kCardDark,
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
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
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
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: effH,
                  child: Center(
                    child: _loadingPlayer || !ready
                        ? const CircularProgressIndicator(color: kBluePrimary)
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: AspectRatio(
                                aspectRatio: ar, child: VideoPlayer(_vc!)),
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
                          errorBuilder: (_, __, ___) => Container(
                              width: 40, height: 40, color: Colors.white12)),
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
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 11.5)),
                        ],
                      ),
                    ),
                    _heart(_isFavTrack(t), () => _toggleFavTrack(t)),
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded,
                          color: Colors.white),
                      onPressed: _qIdx > 0
                          ? () => _playAt(_queue, _qIdx - 1)
                          : null,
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
                      icon: const Icon(Icons.skip_next_rounded,
                          color: Colors.white),
                      onPressed: _qIdx < _queue.length - 1
                          ? () => _playAt(_queue, _qIdx + 1)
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
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 11)),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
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
                          width: t.isShort ? 40 : 64,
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
    final short = _cur?.isShort ?? false;
    final ar = short ? (9 / 19.6) : 16 / 9;
    final h = tv ? (short ? 340.0 : 240.0) : (short ? 220.0 : 180.0);
    final ready = _vc != null && _vc!.value.isInitialized;
    final durMs = ready ? _vc!.value.duration.inMilliseconds : 0;
    final maxMs = durMs > 0 ? durMs.toDouble() : 1.0;
    final posMs = (_dragging
            ? _dragMs
            : (ready ? _vc!.value.position.inMilliseconds.toDouble() : 0.0))
        .clamp(0.0, maxMs);

    final pal = _cur != null
        ? _bluePalette('${_cur!.title}__${_cur!.artist}')
        : (_tab == 0 && _shorts.isNotEmpty)
            ? _bluePalette('${_shorts.first.title}__${_shorts.first.artist}')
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
                                  ? _playerView(context, tv, ready, durMs,
                                      maxMs, posMs, h, ar)
                                  : SingleChildScrollView(
                                      controller: _scrollCtrl,
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 10, 20, 24),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_tab == 0) ...[
                                            Text(
                                                'Shorts Mais Recentes (${_shorts.length})',
                                                style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: tv ? 21 : 18,
                                                    fontWeight: FontWeight.w800)),
                                            const SizedBox(height: 12),
                                            GridView.builder(
                                              shrinkWrap: true,
                                              physics:
                                                  const NeverScrollableScrollPhysics(),
                                              itemCount: _shorts.length,
                                              gridDelegate:
                                                  SliverGridDelegateWithFixedCrossAxisCount(
                                                crossAxisCount: tv ? 4 : 2,
                                                crossAxisSpacing: 12,
                                                mainAxisSpacing: 14,
                                                childAspectRatio:
                                                    tv ? 0.72 : 0.68,
                                              ),
                                              itemBuilder: (_, i) {
                                                final s = _shorts[i];
                                                final play = _cur == s;
                                                return _CardBtn(
                                                  autofocus: tv && i == 0,
                                                  radius: 16,
                                                  active: play,
                                                  onTap: () => _playAt(_shorts,
                                                      i,
                                                      title:
                                                          'Shorts Mais Recentes'),
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            15),
                                                    child: Stack(
                                                      fit: StackFit.expand,
                                                      children: [
                                                        Image.network(
                                                            s.coverUrl,
                                                            fit: BoxFit.cover,
                                                            errorBuilder: (_,
                                                                    __,
                                                                    ___) =>
                                                                Container(
                                                                    color:
                                                                        kCardDark)),
                                                        Container(
                                                          decoration:
                                                              BoxDecoration(
                                                            gradient:
                                                                LinearGradient(
                                                              begin: Alignment
                                                                  .topCenter,
                                                              end: Alignment
                                                                  .bottomCenter,
                                                              colors: [
                                                                Colors
                                                                    .transparent,
                                                                kAmoledBlack
                                                                    .withOpacity(
                                                                        0.88),
                                                              ],
                                                              stops: const [
                                                                0.45,
                                                                1.0
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        Positioned(
                                                          left: 10,
                                                          right: 10,
                                                          bottom: 10,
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
                                                                      fontSize:
                                                                          12.5,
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
              if (tv && _cur != null && !_minimized && _tvFullscreen)
                _tvFullscreenOverlay(
                    context, _cur!, ready && _vc!.value.isPlaying, ready, durMs, maxMs, posMs),
            ],
          ),
        ),
      ),
    );
  }
}
