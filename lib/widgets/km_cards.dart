import 'package:flutter/material.dart';
import '../models/km_track.dart';

const Color kPinkPrimary = Color(0xFFFF2E93);
const Color kPinkSoft = Color(0xFFFF79B0);
const Color kBgBlack = Color(0xFF09090C);
const Color kCardDark = Color(0xFF14131A);

BoxDecoration buildKMCoverGlowDecoration({
  required bool active,
  required double radius,
}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: active ? kPinkPrimary : kPinkSoft.withOpacity(0.35),
      width: active ? 2.0 : 1.0,
    ),
    boxShadow: [
      BoxShadow(
        color: kPinkPrimary.withOpacity(active ? 0.55 : 0.22),
        blurRadius: active ? 22 : 14,
        spreadRadius: active ? 1.5 : 0,
      ),
    ],
  );
}

Widget buildKMNavButton({
  required String label,
  required bool isSelected,
  required VoidCallback onPressed,
}) {
  return Focus(
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: isSelected ? kPinkPrimary.withOpacity(0.18) : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected ? kPinkPrimary : Colors.transparent,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: kPinkPrimary.withOpacity(0.35),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        onPressed: onPressed,
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    ),
  );
}

Widget buildKMShortsCarousel({
  required String sectionTitle,
  required List<KMTrack> items,
  required KMTrack? currentTrack,
  required String emptyMessage,
  required void Function(int index) onSelectIndex,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
    decoration: BoxDecoration(
      color: kCardDark,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          sectionTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          )
        else
          SizedBox(
            height: 236,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final isPlaying = currentTrack == item;
                return Focus(
                  child: Container(
                    width: 120,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onSelectIndex(index),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: 9 / 16,
                            child: Container(
                              decoration: buildKMCoverGlowDecoration(
                                active: isPlaying,
                                radius: 12,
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
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            maxLines: 1,
                            textAlign: TextAlign.center,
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
    ),
  );
}

Widget buildSpotifyPlaylistGrid({
  required List<KMPlaylist> playlists,
  required KMPlaylist? selectedPlaylist,
  required void Function(KMPlaylist playlist) onSelectPlaylist,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: kCardDark,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
    ),
    child: Column(
      children: [
        const Text(
          'Playlists & Charts',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: playlists.map((playlist) {
            final bool isSelected = selectedPlaylist?.id == playlist.id;
            return Focus(
              child: SizedBox(
                width: 164,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelectPlaylist(playlist),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF241420)
                          : const Color(0xFF1A1822),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? kPinkPrimary : Colors.white12,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        AspectRatio(
                          aspectRatio: 1 / 1,
                          child: Container(
                            decoration: buildKMCoverGlowDecoration(
                              active: isSelected,
                              radius: 10,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.network(
                                playlist.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: Colors.white10),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          playlist.name,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          playlist.subtitle,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    ),
  );
}

Widget buildPlaylistTracksList({
  required KMPlaylist playlist,
  required KMTrack? currentTrack,
  required void Function(int index) onSelectTrack,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: kCardDark,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kPinkPrimary.withOpacity(0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          playlist.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${playlist.tracks.length} faixas',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        const SizedBox(height: 14),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: playlist.tracks.length,
          itemBuilder: (context, index) {
            final track = playlist.tracks[index];
            final bool isPlaying = currentTrack == track;
            return Focus(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: isPlaying
                      ? const Color(0xFF241420)
                      : const Color(0xFF1A1822),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isPlaying ? kPinkPrimary : Colors.white10,
                  ),
                ),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  leading: Container(
                    width: 52,
                    height: 52,
                    decoration: buildKMCoverGlowDecoration(
                      active: isPlaying,
                      radius: 8,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Image.network(
                        track.coverUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(color: Colors.white10),
                      ),
                    ),
                  ),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                  trailing: Icon(
                    isPlaying ? Icons.equalizer : Icons.play_circle_fill,
                    size: 26,
                    color: isPlaying ? kPinkPrimary : kPinkSoft,
                  ),
                  onTap: () => onSelectTrack(index),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}
