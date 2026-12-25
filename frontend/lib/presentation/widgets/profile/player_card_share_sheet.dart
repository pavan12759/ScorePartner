import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_utils.dart';
import '../../../data/models/user_model.dart';
import '../rank_badge.dart';
import 'player_characteristics_strip.dart';

/// Resolves the canonical share key for a player (prefers uppercase SPP ID, falls back to UID).
String resolvePlayerShareKey(UserModel player) {
  final spp = player.spPId.trim().toUpperCase();
  if (spp.isNotEmpty) return spp;
  return player.uid.trim();
}

/// Builds the canonical shareable URL for a player profile card.
String buildPlayerProfileUrl(UserModel player) {
  final key = resolvePlayerShareKey(player);
  return AppConstants.playerUrl(key.isEmpty ? 'player' : key);
}

/// Builds a rich share caption containing player stats and their clickable profile link.
String buildPlayerCardShareCaption(UserModel player, String profileUrl) {
  final name = player.name.trim().isNotEmpty ? player.name.trim() : 'ScorePartner Player';
  final key = resolvePlayerShareKey(player);
  final role = player.role.trim().isNotEmpty ? player.role.trim().toUpperCase() : 'CRICKETER';
  final stats = player.combinedStats;

  return '🏏 $name${key.isNotEmpty ? ' ($key)' : ''} • $role\n'
      '⭐ ${player.stars} Stars | ${stats.matches} Matches • ${stats.runs} Runs • ${stats.wickets} Wickets\n\n'
      'View Player Card & Profile:\n$profileUrl';
}

/// Opens a bottom sheet showing the player's shareable trading card, profile link, and share actions.
Future<void> showPlayerCardShareSheet(
  BuildContext context,
  UserModel player, {
  int? followerCount,
  int? followingCount,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PlayerCardShareSheet(
      player: player,
      followerCount: followerCount,
      followingCount: followingCount,
    ),
  );
}

/// Visual exportable ScorePartner Player Trading Card with embedded QR and profile link.
class PlayerShareCard extends StatelessWidget {
  final UserModel player;
  final String profileUrl;
  final int? followerCount;
  final int? followingCount;

  const PlayerShareCard({
    super.key,
    required this.player,
    required this.profileUrl,
    this.followerCount,
    this.followingCount,
  });

  @override
  Widget build(BuildContext context) {
    final key = resolvePlayerShareKey(player);
    final roleTitle =
        player.role.trim().isNotEmpty ? player.role.trim().toUpperCase() : 'CRICKETER';
    final locationLabel =
        player.location.trim().isNotEmpty ? player.location.trim().toUpperCase() : 'INDIA';
    final stats = player.combinedStats;
    final displayName =
        player.name.trim().isNotEmpty ? player.name.trim() : 'ScorePartner Player';

    return Theme(
      data: AppTheme.darkTheme,
      child: Material(
        color: Colors.transparent,
        child: Container(
        width: 356,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF101628),
              Color(0xFF1B2340),
              Color(0xFF2B1712),
            ],
            stops: [0.0, 0.62, 1.0],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: AppTheme.primaryOrange.withValues(alpha: 0.6),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header branding strip
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sports_cricket_rounded,
                        color: AppTheme.primaryOrange,
                        size: 16,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'SCOREPARTNER',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.3,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                    if (player.isVerified) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 11,
                              color: Color(0xFF34D399),
                            ),
                            SizedBox(width: 3),
                            Text(
                              'VERIFIED',
                              style: TextStyle(
                                color: Color(0xFF34D399),
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF6B00), Color(0xFFEC4899)],
                        ),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded, size: 11, color: Colors.white),
                          SizedBox(width: 2),
                          Text(
                            'PLAYER CARD',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ),

            const SizedBox(height: 14),

            // Identity section
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  padding: const EdgeInsets.all(2.5),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFFFF6B00),
                        Color(0xFFEC4899),
                        Color(0xFF7C3AED),
                      ],
                    ),
                  ),
                  child: ClipOval(
                    child: Container(
                      color: const Color(0xFF1E293B),
                      child: ImageUtils.buildProfileImage(
                        player.profileImageUrl,
                        67,
                        fallbackIcon: Icons.person_rounded,
                        fallbackColor: Colors.white70,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$roleTitle • $locationLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: Color(0xFFFFD700),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${player.stars} STARS',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          RankBadge(
                            stars: player.stars,
                            unlockedTitles: player.unlockedTitles,
                            compact: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            PlayerCharacteristicsStrip(player: player),

            const SizedBox(height: 12),

            // Career Stats Strip
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Row(
                children: [
                  _buildStatTile('${stats.matches}', 'MATCHES'),
                  _statDivider(),
                  _buildStatTile('${stats.runs}', 'RUNS'),
                  _statDivider(),
                  _buildStatTile('${stats.wickets}', 'WICKETS'),
                  _statDivider(),
                  _buildStatTile('${stats.bestScore}', 'BEST'),
                ],
              ),
            ),

            if (followerCount != null || followingCount != null) ...[
              const SizedBox(height: 8),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (followerCount != null)
                      Text(
                        '$followerCount Followers',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (followerCount != null && followingCount != null)
                      Text(
                        '•',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    if (followingCount != null)
                      Text(
                        '$followingCount Following',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Footer: ID + Profile Link + Scannable QR Code
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (key.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange.withValues(
                                alpha: 0.18,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'ID: $key',
                              style: const TextStyle(
                                color: AppTheme.primaryOrange,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          profileUrl,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Scan QR or open link for full stats',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: QrImageView(
                      data: profileUrl,
                      version: QrVersions.auto,
                      size: 62,
                      padding: EdgeInsets.zero,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.circle,
                        color: Color(0xFFF25218),
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.circle,
                        color: Color(0xFF101628),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildStatTile(String value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statDivider() {
    return Container(
      width: 1,
      height: 24,
      color: Colors.white.withValues(alpha: 0.14),
    );
  }
}

/// Interactive modal sheet previewing PlayerShareCard + profile link with one-tap Copy & Share.
class PlayerCardShareSheet extends StatefulWidget {
  final UserModel player;
  final int? followerCount;
  final int? followingCount;
  @visibleForTesting
  final Future<Uint8List?> Function()? captureCardOverride;
  @visibleForTesting
  final Future<void> Function(
    Uint8List? cardBytes,
    String caption,
    String profileUrl,
  )? shareOverride;

  const PlayerCardShareSheet({
    super.key,
    required this.player,
    this.followerCount,
    this.followingCount,
    this.captureCardOverride,
    this.shareOverride,
  });

  @override
  State<PlayerCardShareSheet> createState() => _PlayerCardShareSheetState();
}

class _PlayerCardShareSheetState extends State<PlayerCardShareSheet> {
  final ScreenshotController _screenshotController = ScreenshotController();
  bool _isSharing = false;
  bool _copied = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyLink(String profileUrl) async {
    try {
      await Clipboard.setData(ClipboardData(text: profileUrl));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Player profile link copied!'),
        duration: Duration(seconds: 2),
      ),
    );
    _copiedResetTimer?.cancel();
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _shareCardAndLink(String profileUrl) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    final caption = buildPlayerCardShareCaption(widget.player, profileUrl);
    final key = resolvePlayerShareKey(widget.player);
    final safeName = widget.player.name
        .trim()
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .replaceAll(RegExp(r'\s+'), '_');
    final fileName =
        'player_${safeName.isNotEmpty ? safeName : key}_card.png';

    try {
      Uint8List? cardBytes;
      if (widget.captureCardOverride != null) {
        cardBytes = await widget.captureCardOverride!();
      } else {
        cardBytes = await _screenshotController.capture(
          pixelRatio: 3.0,
          delay: const Duration(milliseconds: 60),
        );
      }

      if (widget.shareOverride != null) {
        await widget.shareOverride!(cardBytes, caption, profileUrl);
        return;
      }

      if (cardBytes != null && cardBytes.isNotEmpty) {
        final XFile cardFile;
        if (kIsWeb) {
          cardFile = XFile.fromData(
            cardBytes,
            mimeType: 'image/png',
            name: fileName,
          );
        } else {
          final dir = await getTemporaryDirectory();
          final filePath = '${dir.path}/$fileName';
          final file = File(filePath);
          await file.writeAsBytes(cardBytes);
          cardFile = XFile(filePath);
        }
        await SharePlus.instance.share(
          ShareParams(
            files: [cardFile],
            text: caption,
            subject: '${widget.player.name} • ScorePartner Player Card',
          ),
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: caption,
            subject: '${widget.player.name} • ScorePartner Player Card',
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Error sharing player card: $e');
      if (widget.shareOverride != null) {
        await widget.shareOverride!(null, caption, profileUrl);
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: caption,
            subject: '${widget.player.name} • ScorePartner Player Card',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final profileUrl = buildPlayerProfileUrl(widget.player);
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.90;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        decoration: BoxDecoration(
          color: th.scaffoldBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: th.borderColor),
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: th.dividerColor,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.badge_rounded,
                    color: AppTheme.primaryOrange,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Player Card & Link',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: th.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: th.textSecondary),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Visual Player Card Preview + Capture Target
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Screenshot(
                    controller: _screenshotController,
                    child: PlayerShareCard(
                      player: widget.player,
                      profileUrl: profileUrl,
                      followerCount: widget.followerCount,
                      followingCount: widget.followingCount,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Shareable Profile Link Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: th.cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.30),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.link_rounded,
                        color: AppTheme.primaryOrange,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PLAYER PROFILE LINK',
                            style: TextStyle(
                              color: th.textSecondary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            profileUrl,
                            key: const ValueKey<String>(
                              'share_sheet_profile_link_text',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: th.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey<String>('share_sheet_copy_link_btn'),
                      onPressed: () => _copyLink(profileUrl),
                      icon: Icon(
                        _copied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 16,
                        color: _copied
                            ? const Color(0xFF10B981)
                            : AppTheme.primaryOrange,
                      ),
                      label: Text(
                        _copied ? 'Copied' : 'Copy',
                        style: TextStyle(
                          color: _copied
                              ? const Color(0xFF10B981)
                              : AppTheme.primaryOrange,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Primary Share Card & Link CTA
              ElevatedButton(
                key: const ValueKey<String>('share_card_and_link_btn'),
                onPressed:
                    _isSharing ? null : () => _shareCardAndLink(profileUrl),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isSharing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    else
                      const Icon(Icons.share_rounded, size: 19),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _isSharing ? 'Preparing Card...' : 'Share Card & Link',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
