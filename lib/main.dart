import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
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
    KMCollectionType parsedType = KMCollectionType.playlist;
    for (final t in KMCollectionType.values) {
      if (t.name == rawType) {
        parsedType = t;
        break;
      }
    }
    return KMCollectionItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      coverUrl: (json['coverUrl'] ?? '').toString(),
      type: parsedType,
      tracklistUrl: json['tracklistUrl']?.toString(),
    );
  }
}

class _ChannelSyncData {
  final String channelTitle;
  final int subscriberCount;
  final int videoCount;
  final List<KMTrack> shorts;

  _ChannelSyncData({
    required this.channelTitle,
    required this.subscriberCount,
    required this.videoCount,
    required this.shorts,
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

class _AppCacheStorage {
  static const String _fileName = 'km_cache_store.json';
  static Map<String, dynamic>? _memoryFallback;

  Future<File?> _getCacheFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File('${dir.path}/$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future> readAll() async {
    try {
      final file = await _getCacheFile();
      if (file != null && await file.exists()) {
        final content = await file.readAsString();
        if (content.trim().isNotEmpty) {
          final decoded = json.decode(content);
          if (decoded is Map<String, dynamic>) {
            _memoryFallback = Map<String, dynamic>.from(decoded);
            return decoded;
          }
        }
      }
    } catch (_) {}
    return _memoryFallback != null
        ? Map<String, dynamic>.from(_memoryFallback!)
        : {};
  }

  Future<void> writePatch(Map<String, dynamic> patch) async {
    final current = await readAll();
    current.addAll(patch);
    _memoryFallback = Map<String, dynamic>.from(current);
    try {
      final file = await _getCacheFile();
      if (file != null) {
        await file.writeAsString(json.encode(current), flush: true);
      }
    } catch (_) {}
  }
}

String _formatPortugueseCount(int count, String singular, String plural) {
  if (count <= 0) return '0 $plural';
  final label = count == 1 ? singular : plural;
  if (count >= 1000000) {
    final m = (count / 1000000).toStringAsFixed(2).replaceAll('.', ',');
    return '$m M $label';
  }
  if (count >= 1000) {
    final k = (count / 1000).toStringAsFixed(2).replaceAll('.', ',');
    return '$k mil $label';
  }
  return '$count $label';
}

Widget _buildKMEmblem({double size = 42}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(
        center: Alignment(-0.3, -0.35),
        radius: 0.85,
        colors: [
          Color(0xFF5C4B27),
          Color(0xFF241D11),
          Color(0xFF0E0B07),
        ],
      ),
      border: Border.all(color: const Color(0xFFD7B36A), width: 1.8),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFFD7B36A).withOpacity(0.28),
          blurRadius: 12,
        ),
      ],
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFF3C4),
              Color(0xFFD4AF37),
              Color(0xFFE5E7EB),
            ],
          ).createShader(bounds),
          child: Text(
            'KM',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.31,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              height: 1.0,
            ),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          'MUSIC',
          style: TextStyle(
            color: const Color(0xFFF3E5AB),
            fontSize: size * 0.12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            height: 1.0,
          ),
        ),
      ],
    ),
  );
}

class _TVFocusableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool isSelected;
  final double borderRadius;
  final bool autofocus;

  const _TVFocusableCard({
    Key? key,
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.borderRadius = 18,
    this.autofocus = false,
  }) : super(key: key);

  @override
  State<_TVFocusableCard> createState() => _TVFocusableCardState();
}

class _TVFocusableCardState extends State<_TVFocusableCard> {
  bool _hasFocus = false;

  void _handleFocusChange(bool focused) {
    setState(() => _hasFocus = focused);
    if (focused && mounted) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        alignment: 0.35,
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.gameButtonA) {
        widget.onTap();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowUp ||
          key == LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.ignored;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: _handleFocusChange,
      onKeyEvent: _handleKeyEvent,
      child: AnimatedScale(
        scale: _hasFocus ? 1.05 : 1.0,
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
                    ? kPinkSoft
                    : (widget.isSelected
                        ? kPinkPrimary
                        : kPinkSoft.withOpacity(0.24)),
                width: _hasFocus ? 2.5 : (widget.isSelected ? 2.0 : 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: _hasFocus
                      ? kPinkPrimary.withOpacity(0.58)
                      : kPinkPrimary
                          .withOpacity(widget.isSelected ? 0.42 : 0.12),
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

Widget _buildHeartButton({
  required bool isFavorite,
  required VoidCallback onTap,
  double size = 22,
}) {
  return _TVFocusableCard(
    borderRadius: 20,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.45),
        shape: BoxShape.circle,
      ),
      child: Icon(
        isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: size,
        color: isFavorite ? kPinkPrimary : Colors.white70,
      ),
    ),
  );
}

Widget _buildChannelSubscribeButton({
  required VoidCallback onTap,
  required bool compact,
}) {
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Ink(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 15,
          vertical: compact ? 7 : 8,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              kPinkPrimary.withOpacity(0.32),
              const Color(0xFF281024),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: kPinkSoft.withOpacity(0.65),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: kPinkPrimary.withOpacity(0.28),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 20 : 22,
              height: compact ? 15 : 16,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [kPinkPrimary, kPinkSoft],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Center(
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              'Subscreve',
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 12.5 : 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildTVTopCapsuleNav({
  required int selectedTab,
  required ValueChanged<int> onSelectTab,
  required VoidCallback onSubscribe,
}) {
  final items = ['Início', 'Charts', 'Pesquisa', 'Favoritos'];
  return ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: kGlassPill,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: kPinkSoft.withOpacity(0.22)),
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
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: active
                          ? kPinkPrimary.withOpacity(0.24)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      items[index],
                      style: TextStyle(
                        color: active ? Colors.white : Colors.white70,
                        fontSize: 13.5,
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
              child: _buildChannelSubscribeButton(
                onTap: onSubscribe,
                compact: false,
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
  bool Function(KMCollectionItem item)? isItemFavorite,
  void Function(KMCollectionItem item)? onToggleFavorite,
  bool autofocusFirst = false,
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
          height: artSize + 64,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final bool canFavorite =
                  onToggleFavorite != null && item.type == KMCollectionType.album;
              final bool fav = isItemFavorite?.call(item) ?? false;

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
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _TVFocusableCard(
                              autofocus: autofocusFirst && index == 0,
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
                          if (canFavorite)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: _buildHeartButton(
                                isFavorite: fav,
                                onTap: () => onToggleFavorite!(item),
                                size: 18,
                              ),
                            ),
                        ],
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

Widget buildRecentShortsVerticalFeed({
  required String sectionTitle,
  required List<KMTrack> items,
  required KMTrack? currentTrack,
  required String emptyMessage,
  required bool isTVMode,
  required bool isLoadingMore,
  required void Function(int index) onSelectIndex,
  bool autofocusFirst = false,
}) {
  final int crossAxisCount = isTVMode ? 4 : 2;
  final double childAspectRatio = isTVMode ? 0.72 : 0.68;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 14),
        child: Row(
          children: [
            Text(
              sectionTitle,
              style: TextStyle(
                color: Colors.white,
                fontSize: isTVMode ? 22 : 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '(${items.length})',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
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
      else ...[
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 14,
            mainAxisSpacing: 16,
            childAspectRatio: childAspectRatio,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final isPlaying = currentTrack == item;
            return _TVFocusableCard(
              autofocus: autofocusFirst && index == 0,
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
                            Colors.black.withOpacity(0.86),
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
                            color: isPlaying ? kPinkPrimary : Colors.white24,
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
                              color: isPlaying ? kPinkPrimary : Colors.white,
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
            );
          },
        ),
        if (isLoadingMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: CircularProgressIndicator(color: kPinkPrimary),
            ),
          ),
      ],
    ],
  );
}

Widget buildTopMostListenedSection({
  required List<KMTrack> tracks,
  required KMTrack? currentTrack,
  required bool isTVMode,
  required void Function(int index) onSelectTrack,
  required bool Function(KMTrack track) isTrackFavorite,
  required void Function(KMTrack track) onToggleFavorite,
  String sectionTitle = 'Top Mais Ouvidas',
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
                sectionTitle,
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
            final isFav = isTrackFavorite(track);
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
                      _buildHeartButton(
                        isFavorite: isFav,
                        onTap: () => onToggleFavorite(track),
                      ),
                      const SizedBox(width: 8),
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
  static const int _shortsBatchSize = 8;

  final yt.YoutubeExplode _yt = yt.YoutubeExplode();
  final _cacheStorage = _AppCacheStorage();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _homeScrollController = ScrollController();
  Timer? _searchDebounce;

  String _channelTitle = 'Kabana Master Music';
  int _subscriberCount = 0;
  int _videoCount = 0;

  List<KMTrack> _allRecentShorts = [];
  List<KMTrack> _visibleRecentShorts = [];
  List<KMCollectionItem> _featuredPlaylists = [];
  List<KMCollectionItem> _featuredArtists = [];
  List<KMCollectionItem> _featuredAlbums = [];
  List<KMTrack> _topMostListened = [];
  List<KMTrack> _searchResults = [];
  List<KMCollectionItem> _searchAlbums = [];

  final List<KMTrack> _favoriteTracks = [];
  final List<KMCollectionItem> _favoriteAlbums = [];

  List<KMTrack> _currentActiveList = [];
  int _currentTrackIndex = -1;
  String _activeCollectionTitle = '';

  bool _isLoading = true;
  bool _isLoadingMoreShorts = false;
  bool _isSearching = false;
  bool _isLoadingPlayer = false;
  bool _isDraggingTimeline = false;
  bool _isPlayerMinimized = false;
  bool _isPlayerExpanded = false;
  double _dragPositionMs = 0;
  int _selectedTab = 0;

  VideoPlayerController? _controller;
  KMTrack? _currentTrack;

  @override
  void initState() {
    super.initState();
    _homeScrollController.addListener(_onHomeScroll);
    _initFromCacheAndRefresh();
  }

  Future<void> _initFromCacheAndRefresh() async {
    await _restoreCachedData();
    await _loadAllData();
  }

  Future<void> _restoreCachedData() async {
    final stored = await _cacheStorage.readAll();
    if (stored.isEmpty || !mounted) return;

    final rawFavTracks = stored['favoriteTracks'];
    final rawFavAlbums = stored['favoriteAlbums'];
    final rawShorts = stored['recentShorts'];
    final rawPlaylists = stored['featuredPlaylists'];
    final rawArtists = stored['featuredArtists'];
    final rawAlbums = stored['featuredAlbums'];
    final rawTopTracks = stored['topMostListened'];

    final parsedFavTracks = <KMTrack>[];
    if (rawFavTracks is List) {
      for (final item in rawFavTracks) {
        if (item is Map<String, dynamic>) {
          final t = KMTrack.fromJson(item);
          if (t.title.isNotEmpty) parsedFavTracks.add(t);
        }
      }
    }

    final parsedFavAlbums = <KMCollectionItem>[];
    if (rawFavAlbums is List) {
      for (final item in rawFavAlbums) {
        if (item is Map<String, dynamic>) {
          final a = KMCollectionItem.fromJson(item);
          if (a.title.isNotEmpty) parsedFavAlbums.add(a);
        }
      }
    }

    final parsedShorts = <KMTrack>[];
    if (rawShorts is List) {
      for (final item in rawShorts) {
        if (item is Map<String, dynamic>) {
          final t = KMTrack.fromJson(item);
          if (t.title.isNotEmpty) parsedShorts.add(t);
        }
      }
    }

    List<KMCollectionItem> parseColList(dynamic raw) {
      final list = <KMCollectionItem>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map<String, dynamic>) {
            final c = KMCollectionItem.fromJson(item);
            if (c.title.isNotEmpty) list.add(c);
          }
        }
      }
      return list;
    }

    List<KMTrack> parseTrackList(dynamic raw) {
      final list = <KMTrack>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map<String, dynamic>) {
            final t = KMTrack.fromJson(item);
            if (t.title.isNotEmpty) list.add(t);
          }
        }
      }
      return list;
    }

    setState(() {
      _favoriteTracks
        ..clear()
        ..addAll(parsedFavTracks);
      _favoriteAlbums
        ..clear()
        ..addAll(parsedFavAlbums);
      if (stored['channelTitle'] != null &&
          stored['channelTitle'].toString().isNotEmpty) {
        _channelTitle = stored['channelTitle'].toString();
      }
      _subscriberCount =
          int.tryParse(stored['subscriberCount']?.toString() ?? '0') ?? 0;
      _videoCount = int.tryParse(stored['videoCount']?.toString() ?? '0') ?? 0;

      if (parsedShorts.isNotEmpty) {
        _allRecentShorts = parsedShorts;
        final initialCount = parsedShorts.length < _shortsBatchSize
            ? parsedShorts.length
            : _shortsBatchSize;
        _visibleRecentShorts = parsedShorts.sublist(0, initialCount);
      }
      final cachedPlaylists = parseColList(rawPlaylists);
      if (cachedPlaylists.isNotEmpty) _featuredPlaylists = cachedPlaylists;
      final cachedArtists = parseColList(rawArtists);
      if (cachedArtists.isNotEmpty) _featuredArtists = cachedArtists;
      final cachedAlbums = parseColList(rawAlbums);
      if (cachedAlbums.isNotEmpty) _featuredAlbums = cachedAlbums;
      final cachedTop = parseTrackList(rawTopTracks);
      if (cachedTop.isNotEmpty) _topMostListened = cachedTop;
    });
  }

  Future<void> _persistFavoritesToCache() async {
    await _cacheStorage.writePatch({
      'favoriteTracks': _favoriteTracks.map((t) => t.toJson()).toList(),
      'favoriteAlbums': _favoriteAlbums.map((a) => a.toJson()).toList(),
    });
  }

  Future<void> _persistCatalogAndStatsToCache() async {
    await _cacheStorage.writePatch({
      'channelTitle': _channelTitle,
      'subscriberCount': _subscriberCount,
      'videoCount': _videoCount,
      'recentShorts': _allRecentShorts.map((t) => t.toJson()).toList(),
      'featuredPlaylists':
          _featuredPlaylists.map((c) => c.toJson()).toList(),
      'featuredArtists': _featuredArtists.map((c) => c.toJson()).toList(),
      'featuredAlbums': _featuredAlbums.map((c) => c.toJson()).toList(),
      'topMostListened': _topMostListened.map((t) => t.toJson()).toList(),
    });
  }

  bool _isTrackFavorite(KMTrack track) {
    return _favoriteTracks.any((t) => t.favoriteKey == track.favoriteKey);
  }

  void _toggleFavoriteTrack(KMTrack track) {
    setState(() {
      final existingIndex =
          _favoriteTracks.indexWhere((t) => t.favoriteKey == track.favoriteKey);
      if (existingIndex >= 0) {
        _favoriteTracks.removeAt(existingIndex);
      } else {
        _favoriteTracks.insert(0, track);
      }
    });
    _persistFavoritesToCache();
  }

  bool _isAlbumFavorite(KMCollectionItem album) {
    return _favoriteAlbums.any((a) => a.favoriteKey == album.favoriteKey);
  }

  void _toggleFavoriteAlbum(KMCollectionItem album) {
    setState(() {
      final existingIndex =
          _favoriteAlbums.indexWhere((a) => a.favoriteKey == album.favoriteKey);
      if (existingIndex >= 0) {
        _favoriteAlbums.removeAt(existingIndex);
      } else {
        _favoriteAlbums.insert(0, album);
      }
    });
    _persistFavoritesToCache();
  }

  void _onHomeScroll() {
    if (_selectedTab != 0) return;
    if (!_homeScrollController.hasClients) return;
    final pos = _homeScrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMoreShortsIfAvailable();
    }
  }

  Future<void> _loadMoreShortsIfAvailable() async {
    if (_isLoadingMoreShorts) return;
    if (_visibleRecentShorts.length >= _allRecentShorts.length) return;

    setState(() => _isLoadingMoreShorts = true);
    await Future.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;

    final nextEnd = (_visibleRecentShorts.length + _shortsBatchSize)
        .clamp(0, _allRecentShorts.length);
    setState(() {
      _visibleRecentShorts = _allRecentShorts.sublist(0, nextEnd);
      _isLoadingMoreShorts = false;
    });
  }

  void _onSelectTab(int tabIndex) {
    if (!mounted) return;
    setState(() {
      _selectedTab = tabIndex;
      if (_currentTrack != null) {
        _isPlayerMinimized = true;
        _isPlayerExpanded = false;
      }
    });
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    try {
      final channelFuture = _syncChannelStatsAndShorts();
      final chartFuture = _loadDeezerChartBundle();

      final channelSync = await channelFuture;
      final chartBundle = await chartFuture;

      if (mounted) {
        final recentList = channelSync.shorts.isNotEmpty
            ? channelSync.shorts
            : _allRecentShorts;
        final initialCount = recentList.length < _shortsBatchSize
            ? recentList.length
            : _shortsBatchSize;
        setState(() {
          _channelTitle = channelSync.channelTitle;
          if (channelSync.subscriberCount > 0) {
            _subscriberCount = channelSync.subscriberCount;
          }
          if (channelSync.videoCount > 0) {
            _videoCount = channelSync.videoCount;
          }
          _allRecentShorts = recentList;
          _visibleRecentShorts = recentList.sublist(0, initialCount);
          if (chartBundle.playlists.isNotEmpty) {
            _featuredPlaylists = chartBundle.playlists;
          }
          if (chartBundle.artists.isNotEmpty) {
            _featuredArtists = chartBundle.artists;
          }
          if (chartBundle.albums.isNotEmpty) {
            _featuredAlbums = chartBundle.albums;
          }
          if (chartBundle.topTracks.isNotEmpty) {
            _topMostListened = chartBundle.topTracks;
          }
          _isLoading = false;
        });
        await _persistCatalogAndStatsToCache();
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

  Future<_ChannelSyncData> _syncChannelStatsAndShorts() async {
    String channelTitle = 'Kabana Master Music';
    int subscribers = 0;
    int totalVideos = 0;
    final List<KMTrack> shorts = [];
    final apiKey = _youtubeShortsApiKey.trim();

    if (apiKey.isNotEmpty) {
      try {
        final channelUri = Uri.parse(
          'https://www.googleapis.com/youtube/v3/channels?part=contentDetails,snippet,statistics&forHandle=kmmusichits&key=$apiKey',
        );
        final channelRes = await http.get(channelUri);
        if (channelRes.statusCode == 200) {
          final chJson = json.decode(channelRes.body);
          final chItems = chJson['items'] as List<dynamic>? ?? [];
          if (chItems.isNotEmpty) {
            final first = chItems.first;
            channelTitle =
                (first['snippet']?['title'] ?? 'Kabana Master Music')
                    .toString();
            subscribers = int.tryParse(
                    first['statistics']?['subscriberCount']?.toString() ??
                        '0') ??
                0;
            totalVideos = int.tryParse(
                    first['statistics']?['videoCount']?.toString() ?? '0') ??
                0;

            final uploadsPlaylistId = first['contentDetails']
                    ?['relatedPlaylists']?['uploads']
                ?.toString();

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
                    final Map<String, dynamic> byId = {
                      for (final v in vidItems)
                        (v['id']?.toString() ?? ''): v,
                    };

                    for (final id in videoIds) {
                      final v = byId[id];
                      if (v == null) continue;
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
                            viewCount: views,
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

    if (shorts.isEmpty || subscribers == 0 || totalVideos == 0) {
      try {
        final channel = await _yt.channels.getByHandle('@kmmusichits');
        channelTitle = channel.title;
        if (subscribers == 0) {
          subscribers = channel.subscribersCount ?? 0;
        }
        var count = 0;
        await for (final video in _yt.channels.getUploads(channel.id)) {
          count++;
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
          }
          if (count >= 25) break;
        }
        if (totalVideos == 0) {
          totalVideos = count;
        }
      } catch (_) {}
    }

    if (shorts.isEmpty) {
      final scraped = await _scrapeChannelShortsHtml();
      shorts.addAll(scraped);
    }

    if (subscribers == 0 || totalVideos == 0) {
      final htmlCounts = await _scrapeChannelCountsFromHtml();
      if (subscribers == 0 && htmlCounts.$1 != null) {
        subscribers = htmlCounts.$1!;
      }
      if (totalVideos == 0 && htmlCounts.$2 != null) {
        totalVideos = htmlCounts.$2!;
      }
    }

    if (totalVideos == 0 && shorts.isNotEmpty) {
      totalVideos = shorts.length;
    }

    return _ChannelSyncData(
      channelTitle: channelTitle,
      subscriberCount: subscribers,
      videoCount: totalVideos,
      shorts: shorts,
    );
  }

  Future<(int?, int?)> _scrapeChannelCountsFromHtml() async {
    try {
      final res = await http.get(
        Uri.parse('https://www.youtube.com/@kmmusichits'),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          'Accept-Language': 'pt-PT,pt;q=0.9,en;q=0.8',
        },
      );
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final body = res.body;
        final subMatch = RegExp(
                    r'"subscriberCountText"\s*:\s*\{\s*"simpleText"\s*:\s*"([^"]+)"')
                .firstMatch(body) ??
            RegExp(r'"label"\s*:\s*"([^"]*subscritores[^"]*)"',
                    caseSensitive: false)
                .firstMatch(body);
        final vidMatch = RegExp(
                r'"videosCountText"\s*:\s*\{\s*"runs"\s*:\s*\[\s*\{\s*"text"\s*:\s*"([^"]+)"')
            .firstMatch(body);

        int? parsedSubs;
        if (subMatch != null) {
          parsedSubs = _parseCompactNumber(subMatch.group(1) ?? '');
        }
        int? parsedVids;
        if (vidMatch != null) {
          final digitsOnly =
              (vidMatch.group(1) ?? '').replaceAll(RegExp(r'[^0-9]'), '');
          parsedVids = int.tryParse(digitsOnly);
        }
        return (parsedSubs, parsedVids);
      }
    } catch (_) {}
    return (null, null);
  }

  int? _parseCompactNumber(String raw) {
    final lower = raw.toLowerCase().replaceAll('\u00a0', ' ').trim();
    final numMatch = RegExp(r'([\d.,]+)').firstMatch(lower);
    if (numMatch == null) return null;
    var numStr = numMatch.group(1)!;
    if (lower.contains('mil') || lower.contains('k')) {
      numStr = numStr.replaceAll(',', '.');
      final val = double.tryParse(numStr);
      if (val != null) return (val * 1000).round();
    }
    if (lower.contains('m')) {
      numStr = numStr.replaceAll(',', '.');
      final val = double.tryParse(numStr);
      if (val != null) return (val * 1000000).round();
    }
    return int.tryParse(numStr.replaceAll(RegExp(r'[^0-9]'), ''));
  }

  Future<List<KMTrack>> _scrapeChannelShortsHtml() async {
    final List<KMTrack> results = [];
    final Set<String> seenIds = {};
    final urls = [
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
                  artist: _channelTitle,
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
                    artist: _channelTitle,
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
        setState(() {
          _searchResults = [];
          _searchAlbums = [];
        });
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final encoded = Uri.encodeComponent(query);
      final tracksFuture = http
          .get(Uri.parse('https://api.deezer.com/search?q=$encoded&limit=20'));
      final albumsFuture = http.get(
          Uri.parse('https://api.deezer.com/search/album?q=$encoded&limit=15'));

      final responses = await Future.wait([tracksFuture, albumsFuture]);
      List<KMTrack> searchList = [];
      List<KMCollectionItem> albumList = [];

      if (responses[0].statusCode == 200) {
        final decoded = json.decode(responses[0].body);
        final rawData = decoded['data'];
        if (rawData is List) {
          searchList = _parseDeezerTracks(rawData, 'Pesquisa');
        }
      }

      if (responses[1].statusCode == 200) {
        final decodedAlbums = json.decode(responses[1].body);
        final rawAlbums = decodedAlbums['data'];
        if (rawAlbums is List) {
          for (final item in rawAlbums) {
            final title = (item['title'] ?? '').toString().trim();
            if (title.isEmpty) continue;
            albumList.add(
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

      if (mounted) {
        setState(() {
          _searchResults = searchList;
          _searchAlbums = albumList;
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
      _isPlayerMinimized = false;
      _isPlayerExpanded = false;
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
        _isPlayerMinimized = false;
        _isPlayerExpanded = false;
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
    _homeScrollController.dispose();
    _searchDebounce?.cancel();
    _controller?.dispose();
    _yt.close();
    super.dispose();
  }

  Widget _buildChannelHeaderIdentity({required bool isTVMode}) {
    final subsText = _formatPortugueseCount(
        _subscriberCount, 'subscritor', 'subscritores');
    final vidsText = _formatPortugueseCount(_videoCount, 'vídeo', 'vídeos');

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildKMEmblem(size: isTVMode ? 46 : 40),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'KM',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isTVMode ? 24 : 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.0,
                    shadows: [
                      Shadow(
                        color: kPinkPrimary.withOpacity(0.55),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: kPinkPrimary.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kPinkSoft.withOpacity(0.32)),
                  ),
                  child: const Text(
                    '@kmmusichits',
                    style: TextStyle(
                      color: kPinkSoft,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '$subsText · $vidsText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFloatingSpotifyMiniPlayer({
    required bool hasInitializedVideo,
    required int durationMs,
    required double sliderMax,
    required double sliderValue,
    required double currentAspectRatio,
    required bool isTVMode,
  }) {
    final track = _currentTrack!;
    final bool isPlaying = hasInitializedVideo && _controller!.value.isPlaying;
    final double progressFraction =
        durationMs > 0 ? (sliderValue / sliderMax).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(isTVMode ? 28 : 14, 4, isTVMode ? 28 : 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF231322).withOpacity(0.95),
                  const Color(0xFF14111C).withOpacity(0.96),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kPinkPrimary.withOpacity(0.42)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.72),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
                  child: Row(
                    children: [
                      _TVFocusableCard(
                        borderRadius: 12,
                        onTap: () => setState(() => _isPlayerMinimized = false),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: SizedBox(
                            width: track.isShort ? 44 : 70,
                            height: 48,
                            child: _isLoadingPlayer || !hasInitializedVideo
                                ? Image.network(
                                    track.coverUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        Container(color: Colors.white12),
                                  )
                                : FittedBox(
                                    fit: BoxFit.cover,
                                    child: SizedBox(
                                      width: currentAspectRatio * 48,
                                      height: 48,
                                      child: VideoPlayer(_controller!),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () =>
                              setState(() => _isPlayerMinimized = false),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _TVFocusableCard(
                        borderRadius: 24,
                        onTap: hasInitializedVideo ? _togglePlayPause : () {},
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: kPinkPrimary.withOpacity(0.18),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: kPinkSoft,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _TVFocusableCard(
                        borderRadius: 20,
                        onTap: () => setState(() {
                          _isPlayerMinimized = false;
                          _isPlayerExpanded = true;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.07),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.open_in_full_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _TVFocusableCard(
                        borderRadius: 20,
                        onTap: _closePlayer,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white60,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(18)),
                  child: LinearProgressIndicator(
                    value: progressFraction,
                    minHeight: 3,
                    backgroundColor: Colors.white12,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(kPinkPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
    final double effectivePlayerHeight = _isPlayerExpanded
        ? (MediaQuery.of(context).size.height * 0.56).clamp(280.0, 560.0)
        : playerHeight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _TVFocusableCard(
                autofocus: isTVMode,
                borderRadius: 20,
                onTap: () => setState(() => _isPlayerMinimized = true),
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
                      Icon(Icons.minimize_rounded,
                          color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Diminuir',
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
              _TVFocusableCard(
                borderRadius: 20,
                onTap: () =>
                    setState(() => _isPlayerExpanded = !_isPlayerExpanded),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _isPlayerExpanded
                        ? kPinkPrimary.withOpacity(0.28)
                        : kCardDark,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isPlayerExpanded
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isPlayerExpanded ? 'Normal' : 'Expandir',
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
                    _buildHeartButton(
                      isFavorite: _isTrackFavorite(track),
                      onTap: () => _toggleFavoriteTrack(track),
                    ),
                    IconButton(
                      tooltip: 'Anterior',
                      icon: const Icon(Icons.skip_previous_rounded,
                          color: Colors.white),
                      onPressed:
                          _currentTrackIndex > 0 ? _playPreviousTrack : null,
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
                          _buildHeartButton(
                            isFavorite: _isTrackFavorite(item),
                            onTap: () => _toggleFavoriteTrack(item),
                          ),
                          const SizedBox(width: 8),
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

  Widget _buildSearchTabContent(bool isTVMode) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: kCardDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: isTVMode ? 520 : double.infinity,
            child: TextField(
              autofocus: isTVMode,
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Pesquisar música, artista ou álbum',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: kPinkSoft),
                filled: true,
                fillColor: const Color(0xFF1F1C29),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: const BorderSide(color: kPinkPrimary),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide(color: kPinkPrimary.withOpacity(0.25)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (_isSearching)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(color: kPinkPrimary),
              ),
            )
          else ...[
            if (_searchAlbums.isNotEmpty) ...[
              buildSpotifyShelfRow(
                sectionTitle: 'Álbuns Encontrados',
                items: _searchAlbums,
                isTVMode: isTVMode,
                isCircleItems: false,
                onSelectItem: _onSelectDeezerCollection,
                isItemFavorite: _isAlbumFavorite,
                onToggleFavorite: _toggleFavoriteAlbum,
              ),
              const SizedBox(height: 24),
            ],
            if (_searchResults.isNotEmpty)
              buildTopMostListenedSection(
                sectionTitle: 'Músicas Encontradas',
                tracks: _searchResults,
                currentTrack: _currentTrack,
                isTVMode: isTVMode,
                onSelectTrack: (index) => _playTrackAtIndex(
                  _searchResults,
                  index,
                  listTitle: 'Pesquisa',
                ),
                isTrackFavorite: _isTrackFavorite,
                onToggleFavorite: _toggleFavoriteTrack,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildFavoritesTabContent(bool isTVMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildSpotifyShelfRow(
          autofocusFirst: isTVMode && _favoriteAlbums.isNotEmpty,
          sectionTitle: 'Álbuns Favoritos',
          items: _favoriteAlbums,
          isTVMode: isTVMode,
          isCircleItems: false,
          onSelectItem: _onSelectDeezerCollection,
          isItemFavorite: _isAlbumFavorite,
          onToggleFavorite: _toggleFavoriteAlbum,
        ),
        const SizedBox(height: 26),
        buildTopMostListenedSection(
          sectionTitle: 'Músicas Favoritas',
          tracks: _favoriteTracks,
          currentTrack: _currentTrack,
          isTVMode: isTVMode,
          onSelectTrack: (index) => _playTrackAtIndex(
            _favoriteTracks,
            index,
            listTitle: 'Favoritos',
          ),
          isTrackFavorite: _isTrackFavorite,
          onToggleFavorite: _toggleFavoriteTrack,
        ),
      ],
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
                type: BottomNavigationBarType.fixed,
                currentIndex: _selectedTab,
                onTap: _onSelectTab,
                backgroundColor: const Color(0xFF070609),
                selectedItemColor: kPinkPrimary,
                unselectedItemColor: Colors.white54,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 11.5,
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
                  BottomNavigationBarItem(
                    icon: Icon(Icons.favorite_rounded),
                    label: 'Favoritos',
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
                            child: _buildChannelHeaderIdentity(isTVMode: true),
                          ),
                          buildTVTopCapsuleNav(
                            selectedTab: _selectedTab,
                            onSelectTab: _onSelectTab,
                            onSubscribe: _openSubscribeLink,
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: _buildChannelHeaderIdentity(isTVMode: false),
                          ),
                          const SizedBox(width: 8),
                          _buildChannelSubscribeButton(
                            onTap: _openSubscribeLink,
                            compact: true,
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
                          child: (_currentTrack != null && !_isPlayerMinimized)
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
                                  controller: _homeScrollController,
                                  physics: const BouncingScrollPhysics(),
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 12, 24, 28),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_selectedTab == 0)
                                        buildRecentShortsVerticalFeed(
                                          autofocusFirst: isTVMode,
                                          sectionTitle: 'Shorts Mais Recentes',
                                          items: _visibleRecentShorts,
                                          currentTrack: _currentTrack,
                                          emptyMessage:
                                              'Sem Shorts recentes encontrados.',
                                          isTVMode: isTVMode,
                                          isLoadingMore: _isLoadingMoreShorts,
                                          onSelectIndex: (idx) =>
                                              _playTrackAtIndex(
                                                  _visibleRecentShorts, idx,
                                                  listTitle:
                                                      'Shorts Mais Recentes'),
                                        ),
                                      if (_selectedTab == 1) ...[
                                        buildSpotifyShelfRow(
                                          autofocusFirst: isTVMode,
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
                                          isItemFavorite: _isAlbumFavorite,
                                          onToggleFavorite: _toggleFavoriteAlbum,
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
                                          isTrackFavorite: _isTrackFavorite,
                                          onToggleFavorite: _toggleFavoriteTrack,
                                        ),
                                      ],
                                      if (_selectedTab == 2)
                                        _buildSearchTabContent(isTVMode),
                                      if (_selectedTab == 3)
                                        _buildFavoritesTabContent(isTVMode),
                                    ],
                                  ),
                                ),
                        ),
                      ),
              ),
              if (_currentTrack != null && _isPlayerMinimized)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: _buildFloatingSpotifyMiniPlayer(
                    hasInitializedVideo: hasInitializedVideo,
                    durationMs: durationMs,
                    sliderMax: sliderMax,
                    sliderValue: sliderValue,
                    currentAspectRatio: currentAspectRatio,
                    isTVMode: isTVMode,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
