import 'dart:async';
import 'dart:convert';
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
}

class _TVFocusableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool isSelected;
  final double borderRadius;

  const _TVFocusableCard({
    Key? key,
    required this.child,
    required this.onTap,
    this.isSelected = false,
    this.borderRadius = 18,
  }) : super(key: key);

  @override
  State<_TVFocusableCard> createState() => _TVFocusableCardState();
}

class _TVFocusableCardState extends State<_TVFocusableCard> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) => setState(() => _hasFocus = focused),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedScale(
        scale: _hasFocus ? 1.04 : 1.0,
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
                    ? Colors.white
                    : (widget.isSelected
                        ? kPinkPrimary
                        : kPinkSoft.withOpacity(0.26)),
                width: _hasFocus ? 2.5 : (widget.isSelected ? 2.0 : 1.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: _hasFocus
                      ? kPinkPrimary.withOpacity(0.55)
                      : kPinkPrimary.withOpacity(widget.isSelected ? 0.45 : 0.14),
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

Widget buildTVTopCapsuleNav({
  required int selectedTab,
  required ValueChanged<int> onSelectTab,
  required VoidCallback onSubscribe,
}) {
  final items = ['Início', 'Charts', 'Pesquisa'];
  return ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: kGlassPill,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: Colors.white12),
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
                        horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white.withOpacity(0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      items[index],
                      style: TextStyle(
                        color: active ? Colors.white : Colors.white70,
                        fontSize: 14,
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
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: kPinkPrimary.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notifications_active_outlined,
                        size: 15, color: kPinkSoft),
                    SizedBox(width: 6),
                    Text(
                      'Subscrever',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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

Widget buildSpotifyShelfRow({
  required String sectionTitle,
  required List<KMCollectionItem> items,
  required bool isTVMode,
  required bool isCircleItems,
  required void Function(KMCollectionItem item) onSelectItem,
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
          height: artSize + 62,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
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
                      child: _TVFocusableCard(
                        borderRadius: isCircleItems ? artSize / 2 : 16,
                        onTap: () => onSelectItem(item),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                              isCircleItems ? artSize / 2 : 15),
                          child: Image.network(
                            item.coverUrl,
                            fit: BoxFit.cover,
                            error
