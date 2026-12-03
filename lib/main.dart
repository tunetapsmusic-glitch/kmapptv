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

const Color kBluePrimary = Color(0xFFE50935);
const Color kBlueSoft = Color(0xFFFF526B);
const Color kBlueDeep = Color(0xFF760018);
const Color kAmoledBlack = Color(0xFF000000);
const Color kCardDark = Color(0xFF101010);
const Color kGlassPill = Color(0xCC171014);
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

List<Color> _mediaPalette(String seed) {
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  final hue = (hash % 360).toDouble();
  final primary = HSLColor.fromAHSL(1, hue, 0.66, 0.54).toColor();
  final deep = HSLColor.fromAHSL(1, (hue + 18) % 360, 0.72, 0.22).toColor();
  final shadow = HSLColor.fromAHSL(1, hue, 0.62, 0.105).toColor();
  return [primary, deep, shadow];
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

class _VideoGlowPainter extends CustomPainter {
  final Animation<double> animation;
  final Color accent;

  _VideoGlowPainter({required this.animation, required this.accent})
      : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        rect.deflate(2.5),
        const Radius.circular(17),
      ));
    final shader = SweepGradient(
      transform: GradientRotation(animation.value * math.pi * 2),
      colors: [
        Colors.transparent,
        accent.withOpacity(0.08),
        Colors.white.withOpacity(0.92),
        accent.withOpacity(0.72),
        Colors.transparent,
      ],
      stops: const [0.0, 0.34, 0.43, 0.52, 1.0],
    ).createShader(rect);

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..shader = shader
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawPath(path, glow);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = shader;
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _VideoGlowPainter oldDelegate) =>
      oldDelegate.animation != animation || oldDelegate.accent != accent;
}

class _CardBtn extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool active;
  final double radius;
  final bool autofocus;
  final bool highlightGlow;

  const _CardBtn({
    required this.child,
    required this.onTap,
    this.active = false,
    this.radius = 16,
    this.autofocus = false,
    this.highlightGlow = false,
  });

  @override
  State<_CardBtn> createState() => _CardBtnState();
}

class _CardBtnState extends State<_CardBtn> {
  bool _focus = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final highlighted = widget.highlightGlow && (_focus || _hover);
    return MouseRegion(
      onEnter: (_) {
        if (widget.highlightGlow) setState(() => _hover = true);
      },
      onExit: (_) {
        if (widget.highlightGlow) setState(() => _hover = false);
      },
      child: Focus(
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
        scale: highlighted ? 1.075 : (_focus ? 1.045 : 1.0),
        duration: const Duration(milliseconds: 170),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: highlighted
                    ? Colors.white
                    : (_focus
                        ? kBlueSoft
                        : (widget.active
                            ? kBluePrimary
                            : kBlueSoft.withOpacity(0.2))),
                width: highlighted
                    ? 3.4
                    : (_focus ? 3.0 : (widget.active ? 1.8 : 1.0)),
              ),
              boxShadow: highlighted
                  ? [
                      BoxShadow(
                        color: Colors.white.withOpacity(0.88),
                        blurRadius: 30,
                        spreadRadius: 2.5,
                      ),
                      BoxShadow(
                        color: Colors.white.withOpacity(0.38),
                        blurRadius: 48,
                        spreadRadius: 6,
                      ),
                    ]
                  : (_focus
                      ? [
                          BoxShadow(
                            color: kBlueSoft.withOpacity(0.65),
                            blurRadius: 22,
                            spreadRadius: 2,
                          ),
                        ]
                      : const []),
            ),
            child: widget.child,
          ),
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

  // Charts carregados dos endpoints oficiais /chart da API pública Deezer.
  // O ID 174 identifica Portugal na API do Deezer.

  // Aba Início: playlists do YouTube Music por pesquisa
  static const _homeSections = [
    {'id': 'new', 'name': 'Novos Lançamentos', 'q': 'new releases US United States'},
    {'id': 'pop', 'name': 'Êxitos Pop', 'q': 'US pop hits United States'},
    {'id': '80s', 'name': 'Anos 80', 'q': '80s hits US United States'},
    {'id': '90s', 'name': 'Anos 90', 'q': '90s hits US United States'},
  ];

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final _cache = _Cache();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  late final AnimationController _anim;
  Timer? _searchTimer;
  Timer? _spotlightTimer;
  final PageController _spotlightController = PageController();
  final Map<String, String> _idCache = {};
  final Map<String, String> _streamCache = {};
  final List<KMTrack> _heardTracks = [];

  List<KMTrack> _allShorts = [];
  List<KMTrack> _shorts = [];
  List<KMTrack> _trendingTracks = [];
  List<KMTrack> _portugalTracks = [];
  List<KMTrack> _worldTracks = [];
  List<KMCollectionItem> _portugalArtists = [];
  List<KMCollectionItem> _worldArtists = [];
  List<KMCollectionItem> _portugalAlbums = [];
  List<KMCollectionItem> _worldAlbums = [];
  List<KMCollectionItem> _portugalPlaylists = [];
  List<KMCollectionItem> _worldPlaylists = [];
  List<KMCollectionItem> _newReleaseAlbums = [];
  List<KMCollectionItem> _featuredPlaylists = [];
  List<KMCollectionItem> _featuredArtists = [];
  List<KMCollectionItem> _featuredAlbums = [];
  KMCollectionItem? _spotlightPlaylist;
  List<KMTrack> _spotlightTracks = [];
  List<KMTopicBlock> _blocks = [];
  List<KMTopicBlock> _homeBlocks = [];
  List<KMTopicBlock> _explorePlaylistSections = [];
  List<KMCollectionItem> _homeAlbums = [];
  List<KMTrack> _newReleaseVideos = [];
  List<KMTrack> _searchTracks = [];
  List<KMCollectionItem> _searchAlbums = [];

  final List<KMTrack> _favTracks = [];
  final List<KMCollectionItem> _favAlbums = [];

  List<KMTrack> _queue = [];
  KMCollectionItem? _activeCollection;
  int _qIdx = -1;
  String _qTitle = '';
  int _playSeq = 0;

  bool _loading = true;
  bool _refreshing = false;
  bool _homeLoading = false;
  bool _loadingMore = false;
  bool _searching = false;
  bool _loadingPlayer = false;
  bool _advancingOnEnd = false;
  bool _dragging = false;
  bool _minimized = false;
  bool _playerControlsVisible = false;
  double _dragMs = 0;
  int _tab = 0;

  VideoPlayerController? _vc;
  KMTrack? _cur;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
        vsync: this, duration: const Duration(seconds: 12))
      ..repeat();
    _scrollCtrl.addListener(_onScroll);
    _spotlightTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_spotlightController.hasClients ||
          _spotlightTracks.length < 2 || _tab != 0 || _cur != null) return;
      final next = (_spotlightPage + 1) % _spotlightTracks.length;
      _spotlightController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
    _boot();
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
        // Não reutilizar URLs antigas: podem estar limitadas a 360p ou expiradas.
        // Os streams passam a ser resolvidos novamente com preferência por HLS 720p+.
        _streamCache.clear();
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
        _featuredAlbums = ((s['chartAlbums'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMCollectionItem.fromJson(e))
            .toList();
        _portugalTracks = ((s['portugalTrending'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTrack.fromJson(e))
            .toList();
        _trendingTracks = ((s['trending'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => KMTrack.fromJson(e))
            .toList();
        _worldTracks = ((s['worldTracks'] as List?) ?? [])
            .whereType<Map>().map((e) => KMTrack.fromJson(e)).toList();
        _portugalArtists = ((s['portugalArtists'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _worldArtists = ((s['worldArtists'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _portugalAlbums = ((s['portugalAlbums'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _worldAlbums = ((s['worldAlbums'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _portugalPlaylists = ((s['portugalPlaylists'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _worldPlaylists = ((s['worldPlaylists'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
        _newReleaseAlbums = ((s['newReleaseAlbums'] as List?) ?? [])
            .whereType<Map>().map((e) => KMCollectionItem.fromJson(e)).toList();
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
      // A Home/Charts refresh no longer fetches Shorts; they are removed from the music experience.
      await _fetchCharts(save: false).timeout(
        const Duration(seconds: 25), onTimeout: () {});
      await _loadSpotlightPlaylist();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
      });
      await _saveCatalog();
    } catch (_) {
      if (mounted) setState(() { _loading = false; _refreshing = false; });
    }
  }

  Future<void> _loadSpotlightPlaylist() async {
    try {
      final data = await _deezerGet('playlist/3155776842');
      if (data == null || !mounted) return;
      final creator = (data['creator'] as Map?) ?? const {};
      final playlist = KMCollectionItem(
        id: '3155776842',
        title: '${data['title'] ?? 'Playlist em destaque'}',
        subtitle: '${creator['name'] ?? 'Deezer'}',
        coverUrl: '${data['picture_xl'] ?? data['picture_big'] ?? data['picture_medium'] ?? ''}',
        type: KMCollectionType.playlist,
        tracklistUrl: 'https://api.deezer.com/playlist/3155776842/tracks',
      );
      final tracks = await _fetchDeezerCollectionTracks(playlist, limit: 10);
      if (!mounted) return;
      setState(() {
        _spotlightPlaylist = playlist;
        _spotlightTracks = tracks.take(10).toList();
      });
    } catch (_) {}
  }

  Future<void> _fetchHome() async {
    if (_homeLoading) return;
    if (mounted) setState(() => _homeLoading = true);
    // Mixes dinâmicos fornecidos pelo utilizador. Os IDs RDCLAK são playlists
    // geradas pelo YouTube Music e podem atualizar o conteúdo automaticamente.
    const mixes = [
      {'id': 'RDCLAK5uy_k5n4srrEB1wgvIjPNTXS9G1ufE9WQxhnA', 'name': 'Seleção YouTube Music 1'},
      {'id': 'RDCLAK5uy_lMzHW51iFg1Kx0d_2EHpzbOgCrwtu8cgI', 'name': 'Seleção YouTube Music 2'},
      {'id': 'RDCLAK5uy_nhWPsiJmKTuV7R_p1N3I9Xzs82i4GHTpY', 'name': 'Seleção YouTube Music 3'},
      {'id': 'RDCLAK5uy_mdwsZFtQhJyGQPuQA612VoRPXp-OJfzx8', 'name': 'Seleção YouTube Music 4'},
    ];
    try {
      final results = await Future.wait([
        ...mixes.map((mix) async {
          var tracks = await _fetchYtPlaylistTracks(
            mix['id']!, mix['name']!, limit: 18);
          if (tracks.isEmpty) {
            tracks = await _searchYtMusicTracks(
              '${mix['name']} new music mix', limit: 12);
          }
          return KMTopicBlock(
            id: mix['id']!, name: mix['name']!,
            tracks: tracks, collections: [
              KMCollectionItem(
                id: mix['id']!, title: mix['name']!,
                subtitle: 'YouTube Music · mix atualizado',
                coverUrl: tracks.isNotEmpty ? tracks.first.coverUrl : '',
                type: KMCollectionType.playlist,
              ),
            ],
          );
        }),
        _searchYtMusicTracks('new releases music videos official 2026', limit: 18),
        _searchYtMusicCollections(
          'top US albums United States', KMCollectionType.album, limit: 12),
      ]);
      if (!mounted) return;
      final blocks = results.take(4).whereType<KMTopicBlock>()
          .where((b) => b.tracks.isNotEmpty).toList();
      final videos = results[4] as List<KMTrack>;
      final albums = results[5] as List<KMCollectionItem>;
      setState(() {
        if (blocks.isNotEmpty) _homeBlocks = blocks;
        if (videos.isNotEmpty) _newReleaseVideos = videos;
        if (albums.isNotEmpty) _homeAlbums = albums;
        _homeLoading = false;
      });
      await _saveCatalog();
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

  List<KMTrack> _mapDeezerTracks(List rows, String category) {
    final out = <KMTrack>[];
    for (final raw in rows) {
      if (raw is! Map || raw['readable'] == false) continue;
      final artist = (raw['artist'] as Map?) ?? const {};
      final album = (raw['album'] as Map?) ?? const {};
      final title = '${raw['title'] ?? ''}'.trim();
      if (title.isEmpty) continue;
      out.add(KMTrack(
        title: title,
        artist: '${artist['name'] ?? 'Deezer'}',
        coverUrl: '${album['cover_xl'] ?? album['cover_big'] ?? album['cover_medium'] ?? ''}',
        isShort: false,
        category: category,
      ));
    }
    return out;
  }

  List<KMCollectionItem> _mapDeezerCollections(List rows, KMCollectionType type) {
    final out = <KMCollectionItem>[];
    for (final raw in rows) {
      if (raw is! Map) continue;
      final id = '${raw['id'] ?? ''}';
      final title = '${raw['title'] ?? raw['name'] ?? ''}'.trim();
      if (id.isEmpty || title.isEmpty) continue;
      final artist = (raw['artist'] as Map?) ?? const {};
      final user = (raw['user'] as Map?) ?? const {};
      final cover = '${raw['picture_xl'] ?? raw['picture_big'] ?? raw['picture_medium'] ?? raw['cover_xl'] ?? raw['cover_big'] ?? raw['cover_medium'] ?? raw['cover'] ?? ''}';
      final subtitle = type == KMCollectionType.artist
          ? '${raw['nb_fan'] ?? ''} fãs'
          : type == KMCollectionType.album
              ? '${artist['name'] ?? ''}'
              : '${user['name'] ?? 'Deezer'}';
      final tracklist = type == KMCollectionType.artist
          ? 'https://api.deezer.com/artist/$id/top'
          : type == KMCollectionType.album
              ? 'https://api.deezer.com/album/$id/tracks'
              : '${raw['tracklist'] ?? 'https://api.deezer.com/playlist/$id/tracks'}';
      out.add(KMCollectionItem(
        id: id, title: title, subtitle: subtitle, coverUrl: cover,
        type: type, tracklistUrl: tracklist,
      ));
    }
    return out;
  }

  Future<List<KMCollectionItem>> _searchDeezerAlbums(
      String query, {int limit = 12}) async {
    final data = await _deezerGet('search/album',
        query: {'q': query, 'limit': '$limit'});
    return _mapDeezerCollections(
        (data?['data'] as List?) ?? const [], KMCollectionType.album);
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

  Future<List<KMTrack>> _fetchDeezerCollectionTracks(
    KMCollectionItem item, {int limit = 40}) async {
    final path = item.type == KMCollectionType.artist
        ? 'artist/${item.id}/top'
        : item.type == KMCollectionType.album
            ? 'album/${item.id}/tracks'
            : 'playlist/${item.id}/tracks';
    final data = await _deezerGet(path, query: {'limit': '$limit'});
    final tracks = _mapDeezerTracks(
        (data?['data'] as List?) ?? const [], item.title);
    // A resposta /album/{id}/tracks nem sempre inclui o objeto album
    // em cada faixa; usar a capa da coleção como fallback para manter
    // a arte visível ao abrir álbuns a partir da Pesquisa.
    return tracks.map((track) => KMTrack(
      title: track.title,
      artist: track.artist,
      coverUrl: track.coverUrl.isNotEmpty ? track.coverUrl : item.coverUrl,
      isShort: track.isShort,
      category: track.category,
      youtubeVideoId: track.youtubeVideoId,
    )).toList();
  }

  Future<void> _fetchExplorePlaylists() async {
    try {
      final genreData = await _deezerGet('genre');
      final genres = ((genreData?['data'] as List?) ?? const [])
          .whereType<Map>()
          .where((g) => '${g['id'] ?? ''}' != '0')
          .take(12).toList();
      final genreResults = await Future.wait(genres.map((genre) async {
        final id = '${genre['id'] ?? ''}';
        final name = '${genre['name'] ?? 'Música'}'.trim();
        if (id.isEmpty) return <KMTopicBlock>[];
        final responses = await Future.wait([
          _deezerGet('genre/$id/playlists', query: {'limit': '30'}),
          _deezerGet('genre/$id/artists', query: {'limit': '20'}),
          _deezerGet('genre/$id/albums', query: {'limit': '20'}),
        ]);
        final playlists = _mapDeezerCollections(
          (responses[0]?['data'] as List?) ?? const [], KMCollectionType.playlist);
        final artists = _mapDeezerCollections(
          (responses[1]?['data'] as List?) ?? const [], KMCollectionType.artist);
        final albums = _mapDeezerCollections(
          (responses[2]?['data'] as List?) ?? const [], KMCollectionType.album);
        return <KMTopicBlock>[
          if (playlists.isNotEmpty) KMTopicBlock(
            id: 'genre-playlists-$id', name: 'Playlists · $name',
            tracks: const [], collections: playlists),
          if (artists.isNotEmpty) KMTopicBlock(
            id: 'genre-artists-$id', name: 'Artistas · $name',
            tracks: const [], collections: artists),
          if (albums.isNotEmpty) KMTopicBlock(
            id: 'genre-albums-$id', name: 'Álbuns · $name',
            tracks: const [], collections: albums),
        ];
      }));
      final seen = <String>{};
      final sections = <KMTopicBlock>[];
      for (final block in genreResults.expand((x) => x)) {
        final unique = block.collections.where((item) =>
          seen.add('${block.id.split('-').take(2).join('-')}-${item.type.name}-${item.id}')).toList();
        if (unique.isNotEmpty) sections.add(KMTopicBlock(
          id: block.id, name: block.name, tracks: const [], collections: unique));
      }
      if (mounted) setState(() => _explorePlaylistSections = sections);
      await _saveCatalog();
    } catch (_) {}
  }

  Future<void> _fetchCharts({bool save = true}) async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    try {
      // Deezer: 84 = Portugal; 0 = chart global.
      final responses = await Future.wait([
        _deezerGet('chart/84/tracks', query: {'limit': '50'}),
        _deezerGet('chart/84/albums', query: {'limit': '30'}),
        _deezerGet('chart/84/artists', query: {'limit': '30'}),
        _deezerGet('chart/84/playlists', query: {'limit': '30'}),
        _deezerGet('chart/0/tracks', query: {'limit': '50'}),
        _deezerGet('chart/0/albums', query: {'limit': '30'}),
        _deezerGet('chart/0/artists', query: {'limit': '30'}),
        _deezerGet('chart/0/playlists', query: {'limit': '30'}),
        _deezerGet('editorial/0/releases', query: {'limit': '30'}),
      ]);
      final ptTracks = _mapDeezerTracks(
        (responses[0]?['data'] as List?) ?? const [], 'Top Portugal');
      final ptAlbums = _mapDeezerCollections(
        (responses[1]?['data'] as List?) ?? const [], KMCollectionType.album);
      final ptArtists = _mapDeezerCollections(
        (responses[2]?['data'] as List?) ?? const [], KMCollectionType.artist);
      final ptPlaylists = _mapDeezerCollections(
        (responses[3]?['data'] as List?) ?? const [], KMCollectionType.playlist);
      final worldTracks = _mapDeezerTracks(
        (responses[4]?['data'] as List?) ?? const [], 'Top mundial');
      final worldAlbums = _mapDeezerCollections(
        (responses[5]?['data'] as List?) ?? const [], KMCollectionType.album);
      final worldArtists = _mapDeezerCollections(
        (responses[6]?['data'] as List?) ?? const [], KMCollectionType.artist);
      final worldPlaylists = _mapDeezerCollections(
        (responses[7]?['data'] as List?) ?? const [], KMCollectionType.playlist);
      final releases = _mapDeezerCollections(
        (responses[8]?['data'] as List?) ?? const [], KMCollectionType.album);
      if (mounted) {
        setState(() {
          if (ptTracks.isNotEmpty) _portugalTracks = ptTracks;
          if (ptAlbums.isNotEmpty) _portugalAlbums = ptAlbums;
          if (ptArtists.isNotEmpty) _portugalArtists = ptArtists;
          if (ptPlaylists.isNotEmpty) _portugalPlaylists = ptPlaylists;
          if (worldTracks.isNotEmpty) _worldTracks = worldTracks;
          if (worldAlbums.isNotEmpty) _worldAlbums = worldAlbums;
          if (worldArtists.isNotEmpty) _worldArtists = worldArtists;
          if (worldPlaylists.isNotEmpty) _worldPlaylists = worldPlaylists;
          if (releases.isNotEmpty) _newReleaseAlbums = releases;
          // Mantém aliases usados por outras partes da app.
          if (worldTracks.isNotEmpty) _trendingTracks = worldTracks;
          if (worldAlbums.isNotEmpty) _featuredAlbums = worldAlbums;
          if (worldArtists.isNotEmpty) _featuredArtists = worldArtists;
          if (worldPlaylists.isNotEmpty) _featuredPlaylists = worldPlaylists;
          _portugalTracks = ptTracks.isNotEmpty ? ptTracks : _portugalTracks;
          _blocks = [
            if (ptTracks.isNotEmpty) KMTopicBlock(
              id: 'deezer-portugal', name: 'Top Portugal',
              tracks: ptTracks, collections: const []),
            if (worldTracks.isNotEmpty) KMTopicBlock(
              id: 'deezer-world', name: 'Top mundial',
              tracks: worldTracks, collections: const []),
          ];
          _refreshing = false;
        });
      }
      unawaited(_fetchExplorePlaylists());
      if (save) await _saveCatalog();
    } catch (_) {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _saveCatalog() => _cache.write({
        'shorts': _allShorts.map((e) => e.toJson()).toList(),
        'playlists': _featuredPlaylists.map((e) => e.toJson()).toList(),
        'artists': _featuredArtists.map((e) => e.toJson()).toList(),
        'chartAlbums': _featuredAlbums.map((e) => e.toJson()).toList(),
        'portugalTrending': _portugalTracks.map((e) => e.toJson()).toList(),
        'trending': _trendingTracks.map((e) => e.toJson()).toList(),
        'worldTracks': _worldTracks.map((e) => e.toJson()).toList(),
        'portugalArtists': _portugalArtists.map((e) => e.toJson()).toList(),
        'worldArtists': _worldArtists.map((e) => e.toJson()).toList(),
        'portugalAlbums': _portugalAlbums.map((e) => e.toJson()).toList(),
        'worldAlbums': _worldAlbums.map((e) => e.toJson()).toList(),
        'portugalPlaylists': _portugalPlaylists.map((e) => e.toJson()).toList(),
        'worldPlaylists': _worldPlaylists.map((e) => e.toJson()).toList(),
        'newReleaseAlbums': _newReleaseAlbums.map((e) => e.toJson()).toList(),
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
      if (_cur != null) {
        _minimized = true;
      }
    });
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
              String? pageToken;
              final seenIds = <String>{};
              // Duas páginas de 50 dão até 100 Shorts recentes sem exceder
              // o limite máximo da YouTube Data API por pedido.
              for (var page = 0; page < 2; page++) {
                final tokenParam = pageToken == null ? '' : '&pageToken=$pageToken';
                final pr = await http
                    .get(Uri.parse(
                        'https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=$up&maxResults=50$tokenParam&key=${_ytKey.trim()}'))
                    .timeout(const Duration(seconds: 8));
                if (pr.statusCode != 200) break;
                final body = json.decode(pr.body) as Map<String, dynamic>;
                for (final it in (body['items'] as List? ?? [])) {
                  final sn = it['snippet'] ?? {};
                  final vid = sn['resourceId']?['videoId']?.toString() ?? '';
                  if (vid.length == 11 && seenIds.add(vid)) {
                    const artist = 'Kabana Master Music';
                    out.add(KMTrack(
                      title: _cleanShortTitle('${sn['title'] ?? ''}', artist, out.length),
                      artist: artist,
                      coverUrl: '${sn['thumbnails']?['high']?['url'] ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg'}',
                      isShort: true,
                      category: 'Shorts',
                      youtubeVideoId: vid,
                    ));
                  }
                }
                pageToken = body['nextPageToken']?.toString();
                if (pageToken == null || pageToken.isEmpty) break;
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
          if (n >= 100) break;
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
              if (ids.length >= 80) break;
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
        tracks = await _fetchDeezerCollectionTracks(item, limit: 40);
      } else if (item.id.trim().isNotEmpty && !item.id.startsWith('MPREb')) {
        tracks = await _fetchYtPlaylistTracks(item.id, item.title, limit: 20);
      }
      if (tracks.isEmpty) {
        final sub = item.subtitle
            .replaceAll(
                RegExp(r'(Álbum|Album|Single|EP|Playlist)\s*[•·]\s*',
                    caseSensitive: false),
                '')
            .replaceAll(RegExp(r'\s*[•·]\s*\d{4}$'), '')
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
              c.type == KMCollectionType.album &&
              (c.title.toLowerCase().contains(lower) ||
                  c.subtitle.toLowerCase().contains(lower)))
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
          _searchYtMusicCollections(clean, KMCollectionType.album, limit: 12),
          _searchDeezerAlbums(clean, limit: 12),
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

  String _normaliseVideoText(String value) {
    return _cleanQuery(value)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  int _scoreVideoCandidate(KMTrack track, yt.Video video) {
    if (video.isLive || video.duration == null) return -1000;
    final wantedTitle = _normaliseVideoText(track.title);
    final wantedArtist = _normaliseVideoText(track.artist);
    final candidateTitle = _normaliseVideoText(video.title);
    final candidateAuthor = _normaliseVideoText(video.author);
    if (wantedTitle.isEmpty || candidateTitle.isEmpty) return -1000;

    final titleWords = wantedTitle.split(' ').where((w) => w.length > 1).toSet();
    final candidateWords = candidateTitle.split(' ').where((w) => w.length > 1).toSet();
    final titleRatio = titleWords.isEmpty
        ? 0.0
        : titleWords.intersection(candidateWords).length / titleWords.length;
    final titleExact = candidateTitle == wantedTitle ||
        candidateTitle.startsWith('$wantedTitle ') ||
        candidateTitle.contains(wantedTitle);
    final artistWords = wantedArtist.split(' ').where((w) => w.length > 1).toSet();
    final artistInTitle = artistWords.isNotEmpty &&
        artistWords.every((w) => candidateWords.contains(w));
    final artistInChannel = wantedArtist.isNotEmpty &&
        (candidateAuthor.contains(wantedArtist) ||
            wantedArtist.split(' ').where((w) => w.length > 1).every(
                (w) => candidateAuthor.contains(w)));
    if (!titleExact && titleRatio < 0.60) return -1000;
    if (!artistInTitle && !artistInChannel && !candidateTitle.contains(wantedArtist)) {
      return -1000;
    }

    var score = titleExact ? 70 : (titleRatio * 55).round();
    if (artistInTitle) score += 30;
    if (artistInChannel) score += 35;
    // Reject low-quality/non-music uploads before ranking any candidate.
    if (RegExp(r'\b(react|reaction|reactions|fan edit|fanmade|edit|cover|karaoke|nightcore|slowed|reverb|sped up|live|concert|compilation|tutorial)\b')
        .hasMatch(candidateTitle)) return -1000;
    if (RegExp(r'\b(react|reaction|fan edit|fanmade|cover|karaoke|nightcore|slowed|reverb|sped up|live|concert)\b')
        .hasMatch(candidateAuthor)) return -1000;
    if (RegExp(r'official music video|official video|video oficial|videoclip')
        .hasMatch(candidateTitle)) score += 24;
    if (RegExp(r'official audio|audio oficial')
        .hasMatch(candidateTitle)) score += 22;
    if (RegExp(r'official lyrics|official lyric video|lyric video|lyrics')
        .hasMatch(candidateTitle)) score += 18;
    if (candidateAuthor.contains('topic')) score += 12;
    return score;
  }

  Future<String?> _findMatchingVideoId(KMTrack track) async {
    final artist = _cleanQuery(track.artist);
    final title = _cleanQuery(track.title);
    final queries = track.isShort
        ? ['$title $artist short']
        : [
            '$artist $title official video',
            '$artist $title official audio',
            '$artist $title official lyrics',
            '$title $artist official video',
            '$title $artist official audio',
            '$title $artist official lyrics',
            '$artist $title',
          ];

    // Consultar as primeiras pesquisas em paralelo reduz bastante a espera
    // inicial, sem deixar de pontuar os resultados para evitar versões erradas.
    Future<List<yt.Video>> searchQuery(String query) async {
      try {
        final results = await _yt.search.search(query)
            .timeout(const Duration(seconds: 7));
        return results.take(9).toList();
      } catch (_) {
        return <yt.Video>[];
      }
    }

    var bestScore = -1000;
    yt.Video? best;
    const firstBatchSize = 3;
    final firstBatch = await Future.wait(
      queries.take(firstBatchSize).map(searchQuery),
    );
    for (final videos in firstBatch) {
      for (final video in videos) {
        final score = _scoreVideoCandidate(track, video);
        if (score > bestScore) {
          best = video;
          bestScore = score;
        }
      }
    }
    if (bestScore >= 118) return best?.id.value;

    // Só procurar variantes adicionais se as primeiras não forem conclusivas.
    final remaining = await Future.wait(
      queries.skip(firstBatchSize).map(searchQuery),
    );
    for (final videos in remaining) {
      for (final video in videos) {
        final score = _scoreVideoCandidate(track, video);
        if (score > bestScore) {
          best = video;
          bestScore = score;
        }
      }
    }
    return bestScore >= 65 ? best?.id.value : null;
  }

  Future<String?> _resolveStreamUrl(KMTrack t,
      {bool forceRefresh = false}) async {
    var vid = forceRefresh ? null : t.youtubeVideoId;
    final queryKey =
        '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
    if (forceRefresh) {
      if (t.youtubeVideoId != null) _streamCache.remove(t.youtubeVideoId);
      t.youtubeVideoId = null;
      _idCache.remove(queryKey);
    }
    if (vid == null || vid.isEmpty) vid = _idCache[queryKey];
    if (vid == null || vid.isEmpty) {
      vid = await _findMatchingVideoId(t)
          .timeout(const Duration(seconds: 24), onTimeout: () => null);
      if (vid != null && vid.isNotEmpty) {
        _idCache[queryKey] = vid;
        t.youtubeVideoId = vid;
        unawaited(_savePlaybackCache());
      }
    }
    if (vid == null || vid.isEmpty) return null;
    t.youtubeVideoId = vid;

    final cachedUrl = forceRefresh ? null : _streamCache[vid];
    if (cachedUrl != null && cachedUrl.isNotEmpty) return cachedUrl;

    try {
      final manifest = await _yt.videos.streamsClient.getManifest(vid)
          .timeout(const Duration(seconds: 18));
      // O YouTube pode disponibilizar HLS muxed em várias resoluções.
      // Não descartar HLS abaixo de 720p: pode ser melhor que o muxed
      // convencional, frequentemente limitado a 360p.
      // Prioridade: HLS muxed com maior qualidade; fallback para o melhor
      // stream muxed com áudio e vídeo.
      final hlsStreams = manifest.streams
          .whereType<yt.HlsMuxedStreamInfo>()
          .where((stream) => stream.videoQuality.index <= yt.VideoQuality.high1080.index)
          .toList()
        ..sortByVideoQuality();
      final muxed = manifest.muxed
          .where((stream) => stream.videoQuality.index <= yt.VideoQuality.high1080.index)
          .toList()
        ..sortByVideoQuality();
      // HLS permite adaptação à largura de banda durante a reprodução.
      // Limitar a 1080p evita escolher ficheiros 4K demasiado pesados em TVs
      // e telemóveis, mantendo qualidade Full HD quando disponível.
      final url = hlsStreams.isNotEmpty
          ? hlsStreams.first.url.toString()
          : (muxed.isNotEmpty ? muxed.first.url.toString() : '');
      if (url.isEmpty) return null;
      _streamCache[vid] = url;
      unawaited(_savePlaybackCache());
      return url;
    } catch (_) {
      _streamCache.remove(vid);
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
    _advancingOnEnd = false;
    final track = list[idx];
    setState(() {
      _queue = list;
      _qIdx = idx;
      _cur = track;
      if (collection != null) {
        _activeCollection = collection;
      } else if (title != null && title.isNotEmpty) {
        _activeCollection = null;
      }
      if (title != null && title.isNotEmpty) _qTitle = title;
      _loadingPlayer = true;
      _dragging = false;
      _minimized = false;
      _playerControlsVisible = false;
      _dragMs = 0;
    });

    _recordHeardTrack(track);
    _prefetchNext(list, idx);

    final oldVc = _vc;
    _vc = null;
    if (oldVc != null) unawaited(oldVc.dispose());

    var started = false;
    try {
      // A URL guardada pode ter expirado. Se a inicialização falhar,
      // resolve novamente o vídeo/stream uma única vez.
      for (var attempt = 0; attempt < 2 && !started; attempt++) {
        VideoPlayerController? controller;
        try {
          final streamUrl = await _resolveStreamUrl(track,
              forceRefresh: attempt == 1);
          if (seq != _playSeq || !mounted) return;
          if (streamUrl == null || streamUrl.isEmpty) continue;

          controller = VideoPlayerController.networkUrl(
            Uri.parse(streamUrl),
            videoPlayerOptions: VideoPlayerOptions(
              allowBackgroundPlayback: false,
            ),
          );
          // O descodificador nativo Android usa aceleração por hardware
          // quando suportada pelo equipamento.
          await controller.initialize()
              .timeout(const Duration(seconds: 14));
          if (seq != _playSeq || !mounted) {
            await controller.dispose();
            return;
          }
          _vc = controller;
          controller.addListener(() {
            if (!mounted || _vc != controller) return;
            if (!_dragging) setState(() {});
            final ended = controller!.value.isCompleted;
            if (ended && !_advancingOnEnd && !track.isShort &&
                _qIdx >= 0 && _qIdx + 1 < _queue.length) {
              _advancingOnEnd = true;
              final nextIndex = _qIdx + 1;
              final activeQueue = _queue;
              final activeTitle = _qTitle;
              scheduleMicrotask(() {
                if (mounted && _vc == controller) {
                  _playAt(activeQueue, nextIndex, title: activeTitle);
                }
              });
            }
          });
          await controller.play().timeout(const Duration(seconds: 5));
          await controller.setLooping(track.isShort);
          started = true;
        } catch (_) {
          if (controller != null) {
            if (identical(_vc, controller)) _vc = null;
            unawaited(controller.dispose());
          }
          if (track.youtubeVideoId != null) {
            _streamCache.remove(track.youtubeVideoId);
          }
        }
      }
      if (!started && seq == _playSeq && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível abrir o vídeo desta música. Tenta novamente ou escolhe outra faixa.'),
          duration: Duration(seconds: 4),
        ));
      }
    } finally {
      // O indicador nunca fica preso: cada pedido limpa apenas o seu próprio estado.
      if (seq == _playSeq && mounted) {
        setState(() => _loadingPlayer = false);
      }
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
    _anim.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _scrollCtrl.dispose();
    _searchTimer?.cancel();
    _spotlightTimer?.cancel();
    _spotlightController.dispose();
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
                                highlightGlow: !favAlbum,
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
                        _CardBtn(
                          radius: 22,
                          onTap: () => _playAt(tracks, i, title: queueTitle),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: play
                                ? _AudioWaveBars(
                                    anim: _anim,
                                    playing: _vc != null && _vc!.value.isPlaying,
                                    bars: 4,
                                    height: 18,
                                  )
                                : const Icon(Icons.play_circle_fill_rounded,
                                    color: kBlueSoft, size: 25),
                          ),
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

  List<KMTopicBlock> _uniqueExploreSections() {
    final shown = <String>{
      ..._portugalArtists.map((x) => 'artist:${x.id}'),
      ..._worldArtists.map((x) => 'artist:${x.id}'),
      ..._portugalAlbums.map((x) => 'album:${x.id}'),
      ..._worldAlbums.map((x) => 'album:${x.id}'),
      ..._portugalPlaylists.map((x) => 'playlist:${x.id}'),
      ..._worldPlaylists.map((x) => 'playlist:${x.id}'),
    };
    final result = <KMTopicBlock>[];
    for (final section in _explorePlaylistSections) {
      final unique = section.collections.where((item) =>
        shown.add('${item.type.name}:${item.id}')).toList();
      if (unique.isNotEmpty) {
        result.add(KMTopicBlock(
          id: section.id, name: section.name,
          tracks: const [], collections: unique));
      }
    }
    return result;
  }

  Widget _homeView(bool tv) {
    final hasContent = _portugalTracks.isNotEmpty || _worldTracks.isNotEmpty ||
        _portugalArtists.isNotEmpty || _worldArtists.isNotEmpty ||
        _portugalAlbums.isNotEmpty || _worldAlbums.isNotEmpty ||
        _portugalPlaylists.isNotEmpty || _worldPlaylists.isNotEmpty ||
        _newReleaseAlbums.isNotEmpty ||
        _explorePlaylistSections.any((s) => s.collections.isNotEmpty);
    Widget trackRow(String title, List<KMTrack> tracks, String queue) =>
        _carouselTracks(title: title, tracks: tracks, tv: tv, queueTitle: queue);
    Widget collectionRow(String title, List<KMCollectionItem> items,
        {bool artists = false, bool albums = false}) =>
        _carouselItems(title: title, items: items, tv: tv,
            circle: artists, favAlbum: albums);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _spotlightPlaylistCard(tv),
        Padding(
          padding: const EdgeInsets.fromLTRB(3, 0, 3, 8),
          child: Row(
            children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Descobrir música',
                    style: TextStyle(color: Colors.white,
                      fontSize: tv ? 25 : 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  const Text('Portugal e música de todo o mundo',
                    style: TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              )),
              _CardBtn(
                radius: 18,
                onTap: () { unawaited(_fetchCharts()); unawaited(_fetchExplorePlaylists()); },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kCardDark,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white10)),
                  child: Icon(Icons.refresh_rounded,
                    color: _refreshing ? Colors.white30 : Colors.white70, size: 19),
                ),
              ),
            ],
          ),
        ),
        if (_portugalTracks.isNotEmpty) ...[
          const SizedBox(height: 18),
          trackRow('Top Portugal · Músicas', _portugalTracks, 'Top Portugal · Deezer'),
        ],
        if (_portugalArtists.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Artistas em destaque · Portugal', _portugalArtists, artists: true),
        ],
        if (_portugalAlbums.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Álbuns populares · Portugal', _portugalAlbums, albums: true),
        ],
        if (_portugalPlaylists.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Playlists populares · Portugal', _portugalPlaylists),
        ],
        if (_worldTracks.isNotEmpty) ...[
          const SizedBox(height: 27),
          trackRow('Top mundial · Músicas', _worldTracks, 'Top mundial · Deezer'),
        ],
        if (_worldArtists.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Artistas populares no mundo', _worldArtists, artists: true),
        ],
        if (_worldAlbums.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Álbuns mais ouvidos no mundo', _worldAlbums, albums: true),
        ],
        if (_worldPlaylists.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Playlists em destaque · Mundo', _worldPlaylists),
        ],
        if (_newReleaseAlbums.isNotEmpty) ...[
          const SizedBox(height: 27),
          collectionRow('Lançamentos recentes', _newReleaseAlbums, albums: true),
        ],
        // Mostrar apenas coleções ainda não apresentadas noutras secções,
        // evitando que a última faixa de Explorar repita artistas/álbuns/playlists.
        for (final section in _uniqueExploreSections())
          if (section.collections.isNotEmpty) ...[
            const SizedBox(height: 27),
            collectionRow(section.name, section.collections,
              artists: section.id.startsWith('genre-artists-'),
              albums: section.id.startsWith('genre-albums-')),
          ],
        if (!hasContent)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 38),
            child: Center(child: Column(children: [
              const CircularProgressIndicator(color: kBluePrimary),
              const SizedBox(height: 12),
              const Text('A carregar os tops e novidades do Deezer...',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 12),
              TextButton(onPressed: () {
                unawaited(_fetchCharts()); unawaited(_fetchExplorePlaylists());
              }, child: const Text('Tentar novamente')),
            ])),
          ),
      ],
    );
  }

  int _spotlightPage = 0;

  Widget _spotlightPlaylistCard(bool tv) {
    if (tv) return _spotlightPlaylistCardTv(true);
    return _spotlightMobileCarousel();
  }

  Widget _spotlightMobileCarousel() {
    final playlist = _spotlightPlaylist;
    if (playlist == null) return const SizedBox.shrink();
    final tracks = _spotlightTracks;
    if (tracks.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        height: 300,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: kCardDark,
          borderRadius: BorderRadius.circular(24),
        ),
        child: const CircularProgressIndicator(color: kBluePrimary),
      );
    }
    final page = _spotlightPage.clamp(0, tracks.length - 1);
    final palette = _mediaPalette('${playlist.title}__${tracks[page].title}');
    return Container(
      margin: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 13),
            child: Row(
              children: [
                const Expanded(
                  child: Text('EM DESTAQUE',
                    style: TextStyle(color: Colors.white70, fontSize: 10,
                      letterSpacing: 1.8, fontWeight: FontWeight.w900)),
                ),
                Text(playlist.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 10,
                    fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final artHeight = (constraints.maxWidth * 1.02).clamp(280.0, 430.0);
              return SizedBox(
                height: artHeight,
                child: PageView.builder(
                  controller: _spotlightController,
                  itemCount: tracks.length,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (index) {
                    if (mounted) setState(() => _spotlightPage = index);
                  },
                  itemBuilder: (context, index) {
                    final track = tracks[index];
                    final image = track.coverUrl.isNotEmpty
                        ? track.coverUrl : playlist.coverUrl;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(25),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _playAt(tracks, index,
                            title: playlist.title, collection: playlist),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(image, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: palette[1],
                                  child: const Icon(Icons.music_note_rounded,
                                    color: Colors.white70, size: 72),
                                )),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withOpacity(0.02),
                                      Colors.transparent,
                                      Colors.black.withOpacity(0.28),
                                      Colors.black.withOpacity(0.88),
                                    ],
                                    stops: const [0, 0.38, 0.62, 1],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 18, right: 16, bottom: 18,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(track.artist.toUpperCase(),
                                            maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white70,
                                              fontSize: 10, letterSpacing: 1.3,
                                              fontWeight: FontWeight.w800)),
                                          const SizedBox(height: 5),
                                          Text(track.title,
                                            maxLines: 2, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white,
                                              fontSize: 23, height: 1.05,
                                              fontWeight: FontWeight.w900)),
                                          const SizedBox(height: 5),
                                          Text('Mento · seleção Deezer',
                                            style: TextStyle(color: Colors.white.withOpacity(0.68),
                                              fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(24),
                                        onTap: () => _playAt(tracks, index,
                                          title: playlist.title, collection: playlist),
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                                            Icon(Icons.play_arrow_rounded, color: Colors.black, size: 18),
                                            SizedBox(width: 3),
                                            Text('Tocar', style: TextStyle(color: Colors.black,
                                              fontSize: 11, fontWeight: FontWeight.w900)),
                                          ]),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                top: 14, right: 14,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.42),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Text('${index + 1} / ${tracks.length}',
                                    style: const TextStyle(color: Colors.white,
                                      fontSize: 10, fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(tracks.length, (index) {
              final active = index == page;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: active ? 19 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: active ? Colors.white : Colors.white.withOpacity(0.28),
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _spotlightPlaylistCardTv(bool tv) {
    final playlist = _spotlightPlaylist;
    if (playlist == null) return const SizedBox.shrink();
    final art = tv ? 118.0 : 94.0;
    final palette = _mediaPalette('${playlist.title}__${playlist.coverUrl}');
    return Container(
      margin: const EdgeInsets.only(bottom: 22),
      padding: EdgeInsets.all(tv ? 16 : 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette[0].withOpacity(0.38),
            palette[1].withOpacity(0.72),
            const Color(0xE8101010),
          ],
        ),
        border: Border.all(color: Colors.white.withOpacity(0.13)),
        boxShadow: [
          BoxShadow(color: palette[0].withOpacity(0.16), blurRadius: 28, spreadRadius: 1),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardBtn(
            radius: 16,
            onTap: () => _openCollection(playlist),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Image.network(
                      playlist.coverUrl,
                      width: art,
                      height: art,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: art, height: art, color: Colors.white12,
                        child: const Icon(Icons.queue_music_rounded, color: Colors.white70, size: 38),
                      ),
                    ),
                  ),
                  SizedBox(width: tv ? 18 : 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LISTA EM DESTAQUE',
                          style: TextStyle(color: Colors.white70, fontSize: tv ? 11 : 9,
                            letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 7),
                        Text(playlist.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontSize: tv ? 24 : 19,
                            height: 1.05, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 5),
                        Text('Deezer  ·  10 primeiras músicas',
                          style: TextStyle(color: Colors.white70, fontSize: tv ? 12 : 10.5)),
                        const SizedBox(height: 10),
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 17),
                              const SizedBox(width: 4),
                              Text('Abrir playlist', style: TextStyle(color: Colors.black,
                                fontSize: tv ? 12 : 10.5, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_spotlightTracks.isNotEmpty) ...[
            SizedBox(height: tv ? 16 : 12),
            Row(children: [
              const Expanded(child: Text('10 PRIMEIRAS MÚSICAS',
                style: TextStyle(color: Colors.white70, fontSize: 10,
                  fontWeight: FontWeight.w800, letterSpacing: 1.2))),
              Text('Desliza para explorar', style: TextStyle(color: Colors.white54, fontSize: tv ? 10 : 9)),
            ]),
            const SizedBox(height: 9),
            SizedBox(
              height: tv ? 78 : 68,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _spotlightTracks.length,
                itemBuilder: (_, index) {
                  final track = _spotlightTracks[index];
                  return Container(
                    width: tv ? 245 : 210,
                    margin: const EdgeInsets.only(right: 9),
                    child: _CardBtn(
                      radius: 13,
                      onTap: () => _playAt(_spotlightTracks, index,
                        title: playlist.title, collection: playlist),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(track.coverUrl.isNotEmpty ? track.coverUrl : playlist.coverUrl,
                              width: tv ? 58 : 50, height: tv ? 58 : 50, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: tv ? 58 : 50, height: tv ? 58 : 50, color: Colors.white12,
                                child: const Icon(Icons.music_note_rounded, color: Colors.white70),
                              )),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white, fontSize: tv ? 11.5 : 10.5,
                                  fontWeight: FontWeight.w800)),
                              const SizedBox(height: 3),
                              Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white60, fontSize: tv ? 10 : 9)),
                            ],
                          )),
                          const SizedBox(width: 5),
                          const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 21),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
            ),
        ],
      ),
    );
  }

  Widget _chartsView(bool tv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _spotlightPlaylistCard(tv),
        Row(children: [
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Destaques KM',
                  style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Tendências e rankings oficiais · reprodução na KM',
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
            ]),
          ),
          _CardBtn(
            radius: 20, onTap: () => _fetchCharts(),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: kCardDark, borderRadius: BorderRadius.circular(20)),
              child: Icon(Icons.refresh_rounded,
                  color: _refreshing ? kBlueSoft.withOpacity(0.45) : kBlueSoft, size: 20),
            ),
          ),
        ]),
        if (_refreshing) const Padding(
          padding: EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(minHeight: 2, color: kBluePrimary, backgroundColor: Colors.white12),
        ),
        const SizedBox(height: 20),
        if (_trendingTracks.isNotEmpty)
          _carouselTracks(title: 'Em Alta nos Estados Unidos', tracks: _trendingTracks,
              tv: tv, queueTitle: 'Em Alta nos Estados Unidos'),
        if (_featuredAlbums.isNotEmpty) ...[
          const SizedBox(height: 24),
          _carouselItems(title: 'Álbuns em Destaque', items: _featuredAlbums,
              tv: tv, favAlbum: true),
        ],
        if (_featuredArtists.isNotEmpty) ...[
          const SizedBox(height: 24),
          _carouselItems(title: 'Artistas em Destaque', items: _featuredArtists,
              tv: tv, circle: true),
        ],
        if (_featuredPlaylists.isNotEmpty) ...[
          const SizedBox(height: 24),
          _carouselItems(title: 'Playlists em Alta', items: _featuredPlaylists,
              tv: tv),
        ],
        if (!_refreshing && _trendingTracks.isEmpty &&
            _portugalTracks.isEmpty && _featuredAlbums.isEmpty &&
            _featuredArtists.isEmpty && _featuredPlaylists.isEmpty)
          Container(
            width: double.infinity, padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: kCardDark, borderRadius: BorderRadius.circular(16)),
            child: const Text('Não foi possível carregar os destaques. Verifica a ligação e tenta atualizar.',
                style: TextStyle(color: Colors.white70, fontSize: tv ? 13 : 12)),
          ),
      ],
    );
  }

  Widget _favoritesView(bool tv) {
    final total = _favAlbums.length + _favTracks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('A tua biblioteca',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              SizedBox(height: 4),
              Text('Tudo o que guardaste num só lugar',
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          )),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: kCardDark, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kBlueSoft.withOpacity(0.2))),
            child: Text('$total guardados',
                style: const TextStyle(color: kBlueSoft, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 20),
        if (_favAlbums.isEmpty && _favTracks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
            decoration: BoxDecoration(color: kCardDark, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.06))),
            child: const Column(children: [
              Icon(Icons.favorite_border_rounded, color: kBlueSoft, size: 38),
              SizedBox(height: 12),
              Text('Ainda não tens favoritos',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('Usa o coração nos álbuns e nas músicas para os guardar aqui.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
            ]),
          ),
        if (_favAlbums.isNotEmpty)
          _carouselItems(title: 'Os meus álbuns', items: _favAlbums,
              tv: tv, favAlbum: true, autofocusFirst: tv),
        if (_favAlbums.isNotEmpty && _favTracks.isNotEmpty)
          const SizedBox(height: 26),
        if (_favTracks.isNotEmpty)
          _trackList(title: 'As minhas músicas', tracks: _favTracks,
              tv: tv, queueTitle: 'Favoritos'),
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

  String _formatPlayerTime(double milliseconds) {
    final total = (milliseconds / 1000).floor();
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Widget _splitPlayerBody(BuildContext ctx, KMTrack t, bool playing, bool ready,
      int durMs, double maxMs, double posMs, {required bool horizontal}) {
    final ar = _mediaAspectRatio(t, ready);
    final playerCard = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, constraints) => MouseRegion(
          onEnter: (_) {
            if (!_playerControlsVisible && mounted) {
              setState(() => _playerControlsVisible = true);
            }
          },
          onExit: (_) {
            if (_playerControlsVisible && mounted) {
              setState(() => _playerControlsVisible = false);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Colors.black),
              if (_loadingPlayer || !ready)
                const Center(child: CircularProgressIndicator(color: kBluePrimary))
              else
                Focus(
                  autofocus: horizontal,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        (event.logicalKey == LogicalKeyboardKey.select ||
                         event.logicalKey == LogicalKeyboardKey.enter ||
                         event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
                      setState(() => _playerControlsVisible = true);
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() =>
                        _playerControlsVisible = !_playerControlsVisible),
                    child: FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        height: constraints.maxWidth /
                            (_vc!.value.aspectRatio > 0
                                ? _vc!.value.aspectRatio : 16 / 9),
                        child: VideoPlayer(_vc!),
                      ),
                    ),
                  ),
                ),
              if (ready)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _VideoGlowPainter(
                        animation: _anim,
                        accent: _mediaPalette('${t.coverUrl}__${t.title}__${t.artist}').first,
                      ),
                    ),
                  ),
                ),
              if (_playerControlsVisible && ready)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(9, 20, 4, 3),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x00101010),
                            Color(0xB8000000),
                            Color(0xE6000000),
                          ],
                          stops: [0.0, 0.42, 1.0],
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(7),
                                child: Image.network(
                                  t.coverUrl,
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Icon(Icons.music_note_rounded,
                                        color: Colors.white70, size: 18),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(t.title, maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700)),
                                    Text(t.artist, maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white60, fontSize: 10)),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Anterior',
                                onPressed: _qIdx > 0
                                    ? () => _playAt(_queue, _qIdx - 1) : null,
                                icon: const Icon(Icons.skip_previous_rounded,
                                    color: Colors.white, size: 21),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: playing ? 'Pausa' : 'Reproduzir',
                                onPressed: () async {
                                  if (_vc!.value.isPlaying) {
                                    await _vc!.pause();
                                  } else {
                                    await _vc!.play();
                                  }
                                  if (mounted) setState(() {});
                                },
                                icon: Icon(
                                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: kBlueSoft, size: 25),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Seguinte',
                                onPressed: _qIdx < _queue.length - 1
                                    ? () => _playAt(_queue, _qIdx + 1) : null,
                                icon: const Icon(Icons.skip_next_rounded,
                                    color: Colors.white, size: 21),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2.5,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                              activeTrackColor: kBluePrimary,
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              min: 0,
                              max: maxMs > 0 ? maxMs : 1,
                              value: posMs.clamp(0.0, maxMs > 0 ? maxMs : 1),
                              onChangeStart: (value) => setState(() {
                                _dragging = true;
                                _dragMs = value;
                              }),
                              onChanged: (value) => setState(() {
                                _dragging = true;
                                _dragMs = value;
                              }),
                              onChangeEnd: (value) async {
                                if (_vc != null && ready) {
                                  await _vc!.seekTo(Duration(milliseconds: value.round()));
                                }
                                if (mounted) setState(() {
                                  _dragging = false;
                                  _dragMs = value;
                                });
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_formatPlayerTime(posMs), style: const TextStyle(color: Colors.white60, fontSize: 9)),
                                Text(_formatPlayerTime(durMs.toDouble()), style: const TextStyle(color: Colors.white60, fontSize: 9)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final relatedCard = Container(
      padding: const EdgeInsets.all(9),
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
                      fontSize: 12.5)),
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
                              width: 34,
                              height: 34,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 34,
                                height: 34,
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
                                        fontSize: 11.5)),
                                Text(item.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 10)),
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
          Expanded(flex: t.isShort ? 7 : 9, child: playerCard),
          const SizedBox(width: 10),
          Expanded(flex: t.isShort ? 5 : 3, child: relatedCard),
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
      padding: EdgeInsets.fromLTRB(tv ? 24 : 10, tv ? 4 : 2, tv ? 24 : 10, tv ? 8 : 4),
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
                  padding: EdgeInsets.fromLTRB(tv ? 10 : 8, tv ? 6 : 3, 6, tv ? 4 : 1),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: tv ? (t.isShort ? 44 : 64) : (t.isShort ? 38 : 52),
                          height: tv ? 44 : 38,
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
                      SizedBox(width: tv ? 10 : 7),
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
                                      color: Colors.white60, fontSize: tv ? 11 : 10)),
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
                        visualDensity: VisualDensity.compact,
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
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white60, size: 18),
                        onPressed: _closePlayer,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(tv ? 12 : 7, 0, tv ? 12 : 7, 0),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Anterior',
                        onPressed: _qIdx > 0 ? () => _playAt(_queue, _qIdx - 1) : null,
                        icon: const Icon(Icons.skip_previous_rounded, color: Colors.white70, size: 19),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2.5,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
                            activeTrackColor: kBluePrimary,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: Colors.white,
                          ),
                          child: Slider(
                            min: 0,
                            max: maxMs > 0 ? maxMs : 1,
                            value: posMs.clamp(0.0, maxMs > 0 ? maxMs : 1),
                            onChangeStart: (v) => setState(() { _dragging = true; _dragMs = v; }),
                            onChanged: (v) => setState(() { _dragging = true; _dragMs = v; }),
                            onChangeEnd: (v) async {
                              if (_vc != null && ready) await _vc!.seekTo(Duration(milliseconds: v.round()));
                              if (mounted) setState(() { _dragging = false; _dragMs = v; });
                            },
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Seguinte',
                        onPressed: _qIdx < _queue.length - 1 ? () => _playAt(_queue, _qIdx + 1) : null,
                        icon: const Icon(Icons.skip_next_rounded, color: Colors.white70, size: 19),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(left: tv ? 17 : 12, right: tv ? 17 : 12, bottom: tv ? 5 : 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_formatPlayerTime(posMs), style: const TextStyle(color: Colors.white54, fontSize: 9)),
                      Text(_formatPlayerTime(durMs.toDouble()), style: const TextStyle(color: Colors.white54, fontSize: 9)),
                    ],
                  ),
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
        ? _mediaPalette('${_activeCollection?.coverUrl ?? _cur!.coverUrl}__${_activeCollection?.title ?? _cur!.title}__${_cur!.artist}')
        : (tv || (_tab == 0 && _homeBlocks.isNotEmpty))
            ? _bluePalette(_homeBlocks.isNotEmpty ? _homeBlocks.first.name : 'KM')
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
                    icon: Icon(Icons.search_rounded), label: 'Pesquisa'),
                BottomNavigationBarItem(
                    icon: Icon(Icons.favorite_rounded), label: 'Favoritos'),
              ],
            ),
      body: _AmoledBlueBg(
        colors: pal,
        anim: _anim,
        child: SafeArea(
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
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
                                      color: Colors.black.withOpacity(0.48),
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                          color: Colors.white.withOpacity(0.08)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final e in [
                                          'Início',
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
                                                        horizontal: 12,
                                                        vertical: 6),
                                                decoration: BoxDecoration(
                                                  color: Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(22),
                                                ),
                                                child: Text(e.value,
                                                    style: TextStyle(
                                                        color: _tab == e.key
                                                            ? Colors.white
                                                            : Colors.white54,
                                                        fontSize: 12,
                                                        fontWeight:
                                                            _tab == e.key
                                                                ? FontWeight
                                                                    .w700
                                                                : FontWeight
                                                                    .w500)),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : SizedBox(
                            height: 58,
                            child: Row(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: _logoBadge(size: 43),
                                ),
                                const Expanded(
                                  child: Text(
                                    'MÚSICA  •  DESCOBRE  •  OUVE',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.15,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Pesquisa',
                                  onPressed: () {
                                    _selectTab(1);
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      if (mounted) FocusScope.of(context).requestFocus(_searchFocus);
                                    });
                                  },
                                  icon: const Icon(Icons.search_rounded, color: Colors.white, size: 23),
                                ),
                                IconButton(
                                  tooltip: 'Definições (brevemente)',
                                  onPressed: () {},
                                  icon: const Icon(Icons.tune_rounded, color: Colors.white70, size: 21),
                                ),
                              ],
                            ),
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
                                                                                    if (_tab == 1)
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
                                                    focusNode: _searchFocus,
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
                                          if (_tab == 2) _favoritesView(tv),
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
            ],
          ),
          ),
        ),
      ),
    );
  }
}
