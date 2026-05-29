import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';

class BookCover extends StatelessWidget {
  final String source;
  final String title;
  final String? author;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool showGeneratedLocalCover;

  const BookCover({
    super.key,
    required this.source,
    required this.title,
    this.author,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.showGeneratedLocalCover = false,
  });

  bool get _isLocalCover => source.startsWith('local-cover:');

  @override
  Widget build(BuildContext context) {
    if (_isLocalCover) {
      if (showGeneratedLocalCover) {
        return _GeneratedCover(
          title: title,
          author: author,
          width: width,
          height: height,
        );
      }

      final coverName = source.replaceFirst('local-cover:', '').trim();
      return Image.asset(
        'assets/images/${coverName.isEmpty ? 'place' : coverName}.png',
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => Image.asset(
          'assets/images/place.png',
          fit: fit,
          width: width,
          height: height,
        ),
      );
    }

    return CachedNetworkImage(
      imageUrl: source,
      placeholder: (context, url) => LoadingWidget(isImage: height != null),
      errorWidget: (context, url, error) => Image.asset(
        'assets/images/place.png',
        fit: fit,
        width: width,
        height: height,
      ),
      fit: fit,
      width: width,
      height: height,
    );
  }
}

class _GeneratedCover extends StatelessWidget {
  final String title;
  final String? author;
  final double? width;
  final double? height;

  const _GeneratedCover({
    required this.title,
    this.author,
    this.width,
    this.height,
  });

  static const _palettes = [
    [Color(0xFFEBF4F6), Color(0xFF2C6E91), Color(0xFF1E2022)],
    [Color(0xFFF8E8D8), Color(0xFF9A3412), Color(0xFF2B2118)],
    [Color(0xFFE8E7F2), Color(0xFF5B5F97), Color(0xFF16161D)],
    [Color(0xFFEAF3DF), Color(0xFF3A6B35), Color(0xFF162312)],
    [Color(0xFFFFF3C8), Color(0xFF9B5A00), Color(0xFF302313)],
    [Color(0xFFE8EFFA), Color(0xFF1F4E79), Color(0xFF111827)],
  ];

  @override
  Widget build(BuildContext context) {
    final palette = _palettes[title.hashCode.abs() % _palettes.length];
    final bg = palette[0];
    final accent = palette[1];
    final ink = palette[2];

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.18),
                ),
              ),
            ),
            const Spacer(),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ink,
                fontSize: height != null && height! < 100 ? 11 : 16,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 8),
            Container(height: 2, color: accent),
            const SizedBox(height: 8),
            Text(
              author ?? '',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: height != null && height! < 100 ? 8 : 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}
