import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/ai_models.dart';

/// Formats an ISO-8601 news timestamp as a concise relative string.
String formatNewsRelativeTime(String publishedAt) {
  final raw = publishedAt.trim();
  if (raw.isEmpty) return 'Recently';
  try {
    final dt = DateTime.parse(raw).toLocal();
    return timeago.format(dt);
  } catch (_) {
    return raw;
  }
}

/// Formats an ISO-8601 news timestamp as a readable date/time string.
String formatNewsFullDate(String publishedAt) {
  final raw = publishedAt.trim();
  if (raw.isEmpty) return '';
  try {
    final dt = DateTime.parse(raw).toLocal();
    return DateFormat('MMM d, yyyy • h:mm a').format(dt);
  } catch (_) {
    return raw;
  }
}

/// Displays a news article image with loading shimmer and branded cricket fallback.
class NewsArticleImage extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final double borderRadius;
  final double iconSize;
  final String? badgeLabel;

  const NewsArticleImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.borderRadius = 12,
    this.iconSize = 30,
    this.badgeLabel,
  });

  bool get _hasValidUrl {
    final raw = imageUrl?.trim() ?? '';
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);

    Widget fallback = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          colors: isDark
              ? [
                  AppTheme.primaryOrange.withValues(alpha: 0.28),
                  const Color(0xFF1F2430),
                ]
              : [
                  AppTheme.primaryOrange.withValues(alpha: 0.22),
                  AppTheme.deepOrange.withValues(alpha: 0.65),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(8.w),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.sports_cricket_rounded,
                  color: AppTheme.primaryOrange,
                  size: iconSize,
                ),
                if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
                  SizedBox(height: 6.h),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 220.w),
                    child: Text(
                      badgeLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : const Color(0xFF5A371E),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (!_hasValidUrl) {
      return fallback;
    }

    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        imageUrl!.trim(),
        width: width,
        height: height,
        fit: BoxFit.cover,
        // Use HTML <img> on web: third-party news hosts rarely send CORS headers for XHR.
        webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return Container(
            width: width,
            height: height,
            color: isDark ? AppTheme.darkContainer : Colors.grey.shade200,
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
          );
        },
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

/// Detail screen showing full info, image, source link, and related world cricket stories.
class NewsDetailScreen extends StatelessWidget {
  final NewsArticle article;
  final List<NewsArticle> relatedArticles;
  final String categoryLabel;

  const NewsDetailScreen({
    super.key,
    required this.article,
    this.relatedArticles = const [],
    this.categoryLabel = 'World Cricket',
  });

  List<NewsArticle> get _filteredRelated => relatedArticles
      .where((item) => item.id != article.id && item.title != article.title)
      .take(4)
      .toList();

  Future<void> _openOriginalArticle(BuildContext context) async {
    final rawUrl = article.url.trim();
    if (rawUrl.isEmpty) return;

    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid article link')),
        );
      }
      return;
    }

    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open article link')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open article link')),
        );
      }
    }
  }

  Future<void> _shareArticle() async {
    final shareText = article.url.isNotEmpty
        ? '${article.title}\n\n${article.url}'
        : '${article.title}\n\n${article.summary}';
    await SharePlus.instance.share(ShareParams(text: shareText));
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final relativeTime = formatNewsRelativeTime(article.publishedAt);
    final fullDate = formatNewsFullDate(article.publishedAt);
    final hasDistinctContent = (article.content?.trim().isNotEmpty ?? false) &&
        article.content!.trim() != article.summary.trim();
    final related = _filteredRelated;

    return Scaffold(
      backgroundColor: th.scaffoldBg,
      appBar: AppBar(
        backgroundColor: th.appBarBg,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.primaryOrange),
        title: Text(
          'Cricket News',
          style: TextStyle(
            color: th.appBarTitle,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: AppTheme.primaryOrange),
            tooltip: 'Share news',
            onPressed: _shareArticle,
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 32.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero Image Banner
            Stack(
              children: [
                NewsArticleImage(
                  imageUrl: article.imageUrl,
                  width: double.infinity,
                  height: 220.h,
                  borderRadius: 18.r,
                  iconSize: 48.sp,
                  badgeLabel: article.source,
                ),
                Positioned(
                  left: 12.w,
                  top: 12.h,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20.r),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.public_rounded,
                          color: AppTheme.primaryOrange,
                          size: 14.sp,
                        ),
                        SizedBox(width: 5.w),
                        Text(
                          categoryLabel,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),

            // Source & Timestamp Chips
            Wrap(
              spacing: 8.w,
              runSpacing: 6.h,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(
                    article.source,
                    style: TextStyle(
                      color: AppTheme.primaryOrange,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.access_time_rounded,
                        size: 14.sp, color: th.textSecondary),
                    SizedBox(width: 4.w),
                    Flexible(
                      child: Text(
                        relativeTime,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: th.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (fullDate.isNotEmpty && fullDate != relativeTime) ...[
              SizedBox(height: 6.h),
              Text(
                fullDate,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  color: th.textSecondary,
                ),
              ),
            ],
            SizedBox(height: 12.h),

            // Headline
            Text(
              article.title,
              style: TextStyle(
                fontSize: 21.sp,
                fontWeight: FontWeight.bold,
                color: th.textPrimary,
                height: 1.3,
              ),
            ),

            if (article.author != null && article.author!.trim().isNotEmpty) ...[
              SizedBox(height: 10.h),
              Row(
                children: [
                  Icon(Icons.person_outline_rounded,
                      size: 16.sp, color: th.textSecondary),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(
                      'By ${article.author!.trim()}',
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        color: th.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            SizedBox(height: 16.h),

            // Story Info Container
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: th.cardBg,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: th.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    article.summary.trim().isNotEmpty
                        ? article.summary.trim()
                        : 'Open the full article below for complete match reports, highlights, and updates from ${article.source}.',
                    style: TextStyle(
                      fontSize: 15.sp,
                      color: th.textPrimary,
                      height: 1.55,
                    ),
                  ),
                  if (hasDistinctContent) ...[
                    SizedBox(height: 12.h),
                    Divider(color: th.dividerColor),
                    SizedBox(height: 12.h),
                    Text(
                      article.content!.trim(),
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: th.textSecondary,
                        height: 1.55,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (article.url.trim().isNotEmpty) ...[
              SizedBox(height: 18.h),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _openOriginalArticle(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryOrange,
                    padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.open_in_new_rounded, color: Colors.white),
                      SizedBox(width: 8.w),
                      Flexible(
                        child: Text(
                          'Read Full Article on ${article.source}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5.sp,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (related.isNotEmpty) ...[
              SizedBox(height: 26.h),
              Text(
                'Related Cricket News',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: th.textPrimary,
                  letterSpacing: 0.4,
                ),
              ),
              SizedBox(height: 12.h),
              ...related.map(
                (item) => Padding(
                  padding: EdgeInsets.only(bottom: 10.h),
                  child: Material(
                    color: th.cardBg,
                    borderRadius: BorderRadius.circular(14.r),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14.r),
                      onTap: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NewsDetailScreen(
                              article: item,
                              relatedArticles: relatedArticles,
                              categoryLabel: categoryLabel,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: EdgeInsets.all(12.w),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(color: th.borderColor),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            NewsArticleImage(
                              imageUrl: item.imageUrl,
                              width: 72.w,
                              height: 72.w,
                              borderRadius: 10.r,
                              iconSize: 24.sp,
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5.sp,
                                      fontWeight: FontWeight.w600,
                                      color: th.textPrimary,
                                      height: 1.3,
                                    ),
                                  ),
                                  SizedBox(height: 6.h),
                                  Wrap(
                                    spacing: 8.w,
                                    runSpacing: 4.h,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        item.source,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.sp,
                                          color: AppTheme.primaryOrange,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        formatNewsRelativeTime(item.publishedAt),
                                        style: TextStyle(
                                          fontSize: 11.sp,
                                          color: th.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
