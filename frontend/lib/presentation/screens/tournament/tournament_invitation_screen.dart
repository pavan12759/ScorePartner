import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_utils.dart';
import '../../../data/models/team_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/tournament/select_team_bottom_sheet.dart';
import '../auth/login_screen.dart';

/// Screen shown when a player opens a tournament invite link.
/// Validates the token, displays tournament info, and allows team selection for registration.
class TournamentInvitationScreen extends StatefulWidget {
  final String tournamentId;
  final String inviteToken;

  const TournamentInvitationScreen({
    super.key,
    required this.tournamentId,
    required this.inviteToken,
  });

  @override
  State<TournamentInvitationScreen> createState() =>
      _TournamentInvitationScreenState();
}

class _TournamentInvitationScreenState
    extends State<TournamentInvitationScreen> {
  final FirebaseDataService _dataService = FirebaseDataService.instance;

  bool _isLoading = true;
  TournamentModel? _tournament;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _validateAndLoad();
  }

  Future<void> _validateAndLoad() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final tournament = await _dataService.validateTournamentInviteToken(
        widget.tournamentId,
        widget.inviteToken,
      );

      if (!mounted) return;
      if (tournament == null) {
        setState(() {
          _errorMessage =
              'This invite link is invalid, expired, or has been revoked.';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _tournament = tournament;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Something went wrong. Please try again.';
        _isLoading = false;
      });
    }
  }

  void _showSelectTeamBottomSheet() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please login to register a team'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SelectTeamBottomSheet(tournament: _tournament!),
    );
  }

  Future<void> _openLogin() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final isLoggedIn = Provider.of<AuthProvider>(context).user != null;

    return Scaffold(
      backgroundColor: th.isDark ? AppTheme.deepBlack : const Color(0xFFF6F6F8),
      appBar: AppBar(
        title: const Text(
          'Tournament Invitation',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: AppTheme.primaryOrange,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryOrange),
            )
          : _errorMessage != null
              ? _buildErrorState(th)
              : _tournament != null
                  ? TournamentInvitationBody(
                      tournament: _tournament!,
                      isLoggedIn: isLoggedIn,
                      onRegisterPressed: _showSelectTeamBottomSheet,
                      onLoginPressed: _openLogin,
                    )
                  : const SizedBox.shrink(),
    );
  }

  Widget _buildErrorState(ThemeHelper th) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.link_off_rounded, size: 56, color: Colors.red[400]),
              ),
              const SizedBox(height: 20),
              Text(
                'Invalid Invite Link',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: th.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(fontSize: 14, color: th.textSecondary, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.maybePop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Go Back',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive, themed invitation card and CTA body for a tournament invite.
class TournamentInvitationBody extends StatelessWidget {
  final TournamentModel tournament;
  final bool isLoggedIn;
  final VoidCallback onRegisterPressed;
  final VoidCallback onLoginPressed;

  const TournamentInvitationBody({
    super.key,
    required this.tournament,
    required this.isLoggedIn,
    required this.onRegisterPressed,
    required this.onLoginPressed,
  });

  ImageProvider? _resolveImage(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('data:')) {
      final bytes = ImageUtils.decodeBase64DataUrl(trimmed);
      return bytes != null ? MemoryImage(bytes) : null;
    }
    return NetworkImage(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final t = tournament;
    final cardColor = th.isDark ? AppTheme.cardDark : Colors.white;
    final tileColor = th.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF6F5F2);
    final spotsLeft = (t.maxTeams - t.registeredTeamIds.length).clamp(0, t.maxTeams);
    final isFull = t.registeredTeamIds.length >= t.maxTeams;
    final progress = t.maxTeams > 0
        ? (t.registeredTeamIds.length / t.maxTeams).clamp(0.0, 1.0)
        : 0.0;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Invitation Card
                Container(
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: th.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: th.isDark
                            ? Colors.black.withValues(alpha: 0.45)
                            : Colors.black.withValues(alpha: 0.07),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeroSection(t, cardColor, spotsLeft, isFull),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                        child: Column(
                          children: [
                            // Tournament Name
                            Text(
                              t.name,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                height: 1.22,
                                letterSpacing: -0.3,
                                color: th.textPrimary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),

                            // Location + Date + Ball Type centered pills
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                if (t.location.trim().isNotEmpty)
                                  _buildMetaPill(
                                    icon: Icons.location_on_rounded,
                                    label: t.location,
                                    th: th,
                                    tileColor: tileColor,
                                  ),
                                _buildMetaPill(
                                  icon: Icons.calendar_today_rounded,
                                  label: DateFormat('dd MMM yyyy').format(t.startDate),
                                  th: th,
                                  tileColor: tileColor,
                                ),
                                if (t.ballType.trim().isNotEmpty)
                                  _buildMetaPill(
                                    icon: Icons.sports_baseball_rounded,
                                    label: _formatBallType(t.ballType),
                                    th: th,
                                    tileColor: tileColor,
                                  ),
                              ],
                            ),

                            if (t.organizerName.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'Hosted by ${t.organizerName}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: th.textSecondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],

                            const SizedBox(height: 18),

                            // 2x2 Key Tournament Stats Grid
                            Row(
                              children: [
                                Expanded(
                                  child: _buildStatTile(
                                    icon: Icons.sports_cricket_rounded,
                                    iconColor: AppTheme.primaryOrange,
                                    label: 'FORMAT',
                                    value: '${t.format.toUpperCase()} · ${t.overs} Overs',
                                    tileColor: tileColor,
                                    th: th,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildStatTile(
                                    icon: Icons.groups_rounded,
                                    iconColor: const Color(0xFF3B82F6),
                                    label: 'TEAMS',
                                    value: '${t.registeredTeamIds.length} / ${t.maxTeams} Joined',
                                    tileColor: tileColor,
                                    th: th,
                                    progress: progress,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildStatTile(
                                    icon: Icons.payments_rounded,
                                    iconColor: const Color(0xFF10B981),
                                    label: 'ENTRY FEE',
                                    value: t.entryFee <= 0
                                        ? 'Free'
                                        : '₹${t.entryFee.toStringAsFixed(0)}',
                                    tileColor: tileColor,
                                    th: th,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildStatTile(
                                    icon: Icons.emoji_events_rounded,
                                    iconColor: const Color(0xFFF59E0B),
                                    label: 'PRIZE POOL',
                                    value: t.prizePool <= 0
                                        ? 'Trophy'
                                        : '₹${t.prizePool.toStringAsFixed(0)}',
                                    tileColor: tileColor,
                                    th: th,
                                  ),
                                ),
                              ],
                            ),

                            if (t.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: tileColor,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  t.description.trim(),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: th.textSecondary,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Primary CTA
                SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: !isLoggedIn
                        ? onLoginPressed
                        : isFull
                            ? null
                            : onRegisterPressed,
                    icon: Icon(
                      !isLoggedIn
                          ? Icons.login_rounded
                          : isFull
                              ? Icons.event_busy_rounded
                              : Icons.group_add_rounded,
                      size: 22,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isFull
                            ? 'Tournament Full'
                            : isLoggedIn
                                ? 'Select Team to Register'
                                : 'Login to Register',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      disabledBackgroundColor: th.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.grey[300],
                      foregroundColor: Colors.white,
                      disabledForegroundColor: th.textSecondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: isFull ? 0 : 4,
                      shadowColor: AppTheme.primaryOrange.withValues(alpha: 0.35),
                    ),
                  ),
                ),

                if (!isLoggedIn) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: th.textSecondary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Sign in to pick your team and submit registration',
                          style: TextStyle(fontSize: 12.5, color: th.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatBallType(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return '${trimmed[0].toUpperCase()}${trimmed.substring(1)} Ball';
  }

  Widget _buildHeroSection(
    TournamentModel t,
    Color cardColor,
    int spotsLeft,
    bool isFull,
  ) {
    final bannerImage = _resolveImage(t.bannerUrl);
    final logoImage = _resolveImage(t.logoUrl);

    return SizedBox(
      height: 186,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (bannerImage != null)
            Image(
              image: bannerImage,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildDefaultBackdrop(),
            )
          else
            _buildDefaultBackdrop(),

          // Top-to-bottom blend so any uploaded banner fades cleanly into the card
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.45, 1.0],
                colors: [
                  Colors.black.withValues(alpha: 0.30),
                  Colors.black.withValues(alpha: 0.18),
                  cardColor,
                ],
              ),
            ),
          ),

          // Top badges row
          Positioned(
            top: 14,
            left: 14,
            right: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _buildHeroBadge(
                      icon: Icons.mail_outline_rounded,
                      label: 'OFFICIAL INVITE',
                      bgColor: Colors.black.withValues(alpha: 0.55),
                      fgColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: _buildHeroBadge(
                      icon: isFull ? Icons.lock_outline_rounded : Icons.verified_rounded,
                      label: isFull
                          ? 'FULL'
                          : '$spotsLeft ${spotsLeft == 1 ? 'SPOT' : 'SPOTS'} LEFT',
                      bgColor: (isFull ? Colors.red[600]! : const Color(0xFF16A34A))
                          .withValues(alpha: 0.90),
                      fgColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Centered Trophy / Tournament Logo Avatar anchored at bottom of hero
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 68,
              height: 68,
              margin: const EdgeInsets.only(bottom: 4),
              decoration: BoxDecoration(
                color: cardColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.45),
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child: logoImage != null
                    ? Image(
                        image: logoImage,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _buildTrophyBadge(),
                      )
                    : _buildTrophyBadge(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultBackdrop() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.primaryOrange.withValues(alpha: 0.85),
            AppTheme.deepOrange.withValues(alpha: 0.65),
          ],
        ),
      ),
    );
  }

  Widget _buildTrophyBadge() {
    return Container(
      color: AppTheme.primaryOrange.withValues(alpha: 0.12),
      child: const Icon(
        Icons.emoji_events_rounded,
        color: AppTheme.primaryOrange,
        size: 34,
      ),
    );
  }

  Widget _buildHeroBadge({
    required IconData icon,
    required String label,
    required Color bgColor,
    required Color fgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fgColor,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetaPill({
    required IconData icon,
    required String label,
    required ThemeHelper th,
    required Color tileColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tileColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.primaryOrange),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: th.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required Color tileColor,
    required ThemeHelper th,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: tileColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: th.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: th.textPrimary,
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: th.isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(iconColor),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
