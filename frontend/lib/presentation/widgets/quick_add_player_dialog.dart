import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/match_model.dart';
import '../../../data/models/team_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/player_search_service.dart';
import 'player_avatar_widget.dart';

typedef ScoringPlayerLookup = Future<PlayerSearchResult> Function(String query);

/// Result returned from [QuickAddPlayerDialog] for either a registered user
/// (found via SPP ID or mobile number) or a manually entered guest player.
class QuickAddPlayerResult {
  final String playerId;
  final String name;
  final String spPId;
  final String mobileNumber;
  final String profileImageUrl;
  final bool isRegistered;

  const QuickAddPlayerResult({
    required this.playerId,
    required this.name,
    this.spPId = '',
    this.mobileNumber = '',
    this.profileImageUrl = '',
    this.isRegistered = false,
  });

  static String buildManualId(String name, {String prefix = 'p'}) {
    final safeName = name.trim().replaceAll(RegExp(r'\s+'), '_');
    return '${prefix}_${safeName}_${DateTime.now().millisecondsSinceEpoch}';
  }

  TeamPlayer toTeamPlayer({String role = 'Player'}) {
    return TeamPlayer(
      userId: playerId,
      spPId: spPId,
      name: name,
      mobileNumber: mobileNumber,
      role: role,
      isRegistered: isRegistered,
      profileImageUrl: profileImageUrl,
    );
  }

  BatterStats toBatterStats() {
    return BatterStats(
      playerId: playerId,
      playerName: name,
    );
  }

  BowlerStats toBowlerStats() {
    return BowlerStats(
      playerId: playerId,
      playerName: name,
    );
  }
}

/// Reusable dialog to add a player during match setup or live scoring.
///
/// Looks up registered players by SPP ID or 10-digit mobile number when entered;
/// if no ScorePartner account matches (or lookup is skipped), falls back cleanly
/// to adding the player manually by name.
class QuickAddPlayerDialog extends StatefulWidget {
  final String title;
  final String? initialQuery;
  final String manualIdPrefix;
  final ScoringPlayerLookup? playerLookup;

  const QuickAddPlayerDialog({
    super.key,
    required this.title,
    this.initialQuery,
    this.manualIdPrefix = 'p',
    this.playerLookup,
  });

  static Future<QuickAddPlayerResult?> show(
    BuildContext context, {
    required String title,
    String? initialQuery,
    String manualIdPrefix = 'p',
    ScoringPlayerLookup? playerLookup,
  }) {
    return showDialog<QuickAddPlayerResult>(
      context: context,
      builder: (_) => QuickAddPlayerDialog(
        title: title,
        initialQuery: initialQuery,
        manualIdPrefix: manualIdPrefix,
        playerLookup: playerLookup,
      ),
    );
  }

  /// Consistent list tile rendered inside scoring player picker dialogs.
  static Widget buildAddTile({
    required BuildContext context,
    required String roleLabel,
    String? subtitle,
    String manualIdPrefix = 'p',
    ScoringPlayerLookup? playerLookup,
    required ValueChanged<QuickAddPlayerResult> onAdded,
  }) {
    return ListTile(
      leading: const CircleAvatar(
        backgroundColor: AppTheme.primaryOrange,
        child: Icon(Icons.person_add, color: Colors.white),
      ),
      title: Text(
        'Add $roleLabel Manually',
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryOrange,
        ),
      ),
      subtitle: Text(
        subtitle ?? 'Enter SPP ID, mobile number, or name',
      ),
      onTap: () async {
        final added = await show(
          context,
          title: 'Add $roleLabel',
          manualIdPrefix: manualIdPrefix,
          playerLookup: playerLookup,
        );
        if (added != null && context.mounted) {
          onAdded(added);
        }
      },
    );
  }

  @override
  State<QuickAddPlayerDialog> createState() => _QuickAddPlayerDialogState();
}

class _QuickAddPlayerDialogState extends State<QuickAddPlayerDialog> {
  final TextEditingController _lookupController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();

  bool _isSearching = false;
  UserModel? _matchedUser;
  String? _statusMessage;
  bool _statusIsSuccess = false;
  bool _attemptedLookupMiss = false;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    if (initial.isNotEmpty) {
      if (PlayerSearchService.detectSearchMethod(initial) !=
          PlayerSearchMethod.unknown) {
        _lookupController.text = initial;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _runLookup();
        });
      } else {
        _nameController.text = initial;
      }
    }
  }

  @override
  void dispose() {
    _lookupController.dispose();
    _nameController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  ScoringPlayerLookup get _lookupFn =>
      widget.playerLookup ?? PlayerSearchService.instance.searchPlayer;

  Future<bool> _runLookup() async {
    final query = _lookupController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _matchedUser = null;
        _statusMessage = null;
        _statusIsSuccess = false;
        _attemptedLookupMiss = false;
      });
      return false;
    }

    setState(() {
      _isSearching = true;
      _matchedUser = null;
      _statusMessage = null;
      _statusIsSuccess = false;
      _attemptedLookupMiss = false;
      _nameError = null;
    });

    try {
      final result = await _lookupFn(query);
      if (!mounted) return false;

      if (result.isSuccess && result.player != null) {
        final user = result.player!;
        setState(() {
          _matchedUser = user;
          _nameController.text = user.name;
          _statusIsSuccess = true;
          _attemptedLookupMiss = false;
          _statusMessage = user.spPId.isNotEmpty
              ? 'Found ${user.name} (${user.spPId})'
              : 'Found ${user.name}';
          _isSearching = false;
        });
        return true;
      }

      setState(() {
        _matchedUser = null;
        _statusIsSuccess = false;
        _attemptedLookupMiss = true;
        _statusMessage =
            '${result.errorMessage ?? 'No registered player found'} — enter Player Name below to add manually.';
        _isSearching = false;
      });
      return false;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _matchedUser = null;
        _statusIsSuccess = false;
        _attemptedLookupMiss = true;
        _statusMessage =
            'Lookup unavailable — enter Player Name below to add manually.';
        _isSearching = false;
      });
      return false;
    }
  }

  Future<void> _submit() async {
    if (_isSearching) return;

    final lookupQuery = _lookupController.text.trim();
    final typedName = _nameController.text.trim();

    // Auto-check SPP ID / mobile if user tapped Add directly after typing it.
    if (_matchedUser == null &&
        lookupQuery.isNotEmpty &&
        !_attemptedLookupMiss) {
      final found = await _runLookup();
      if (!mounted) return;
      if (!found && _nameController.text.trim().isEmpty) {
        setState(() {
          _nameError = 'Not found in ScorePartner — enter name to add manually';
        });
        _nameFocusNode.requestFocus();
        return;
      }
    }

    final resolvedUser = _matchedUser;
    final finalName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (resolvedUser?.name ?? typedName);

    if (resolvedUser != null) {
      Navigator.pop(
        context,
        QuickAddPlayerResult(
          playerId: resolvedUser.uid,
          name: resolvedUser.name.isNotEmpty ? resolvedUser.name : finalName,
          spPId: resolvedUser.spPId,
          mobileNumber: resolvedUser.phoneNumber,
          profileImageUrl: resolvedUser.profileImageUrl,
          isRegistered: true,
        ),
      );
      return;
    }

    if (finalName.isEmpty) {
      setState(() {
        _nameError = 'Please enter player name';
      });
      _nameFocusNode.requestFocus();
      return;
    }

    final normalizedPhone =
        PlayerSearchService.normalizeIndianPhone(lookupQuery) ?? '';

    Navigator.pop(
      context,
      QuickAddPlayerResult(
        playerId: QuickAddPlayerResult.buildManualId(
          finalName,
          prefix: widget.manualIdPrefix,
        ),
        name: finalName,
        mobileNumber: normalizedPhone,
        isRegistered: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _lookupController,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      labelText: 'SPP ID or Mobile (Optional)',
                      hintText: 'e.g. SPP12345678 or 9876543210',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setState(() {
                        if (_matchedUser != null) {
                          _matchedUser = null;
                        }
                        _attemptedLookupMiss = false;
                        _statusMessage = null;
                        _nameError = null;
                      });
                    },
                    onSubmitted: (_) => _runLookup(),
                  ),
                ),
                SizedBox(width: 8.w),
                Padding(
                  padding: EdgeInsets.only(top: 4.h),
                  child: IconButton(
                    tooltip: 'Search registered player',
                    onPressed: _isSearching ? null : _runLookup,
                    icon: _isSearching
                        ? SizedBox(
                            width: 18.w,
                            height: 18.w,
                            child: const CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search, color: AppTheme.primaryOrange),
                  ),
                ),
              ],
            ),
            if (_matchedUser != null) ...[
              SizedBox(height: 10.h),
              Container(
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10.r),
                  border: Border.all(color: Colors.green.shade400),
                ),
                child: Row(
                  children: [
                    if (_matchedUser!.profileImageUrl.isNotEmpty)
                      PlayerAvatarWidget(
                        profileImageUrl: _matchedUser!.profileImageUrl,
                        playerId: _matchedUser!.uid,
                        playerName: _matchedUser!.name,
                        size: 36,
                        enableProfileView: false,
                      )
                    else
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.green.shade600,
                        child: Text(
                          _matchedUser!.name.isNotEmpty
                              ? _matchedUser!.name[0].toUpperCase()
                              : 'P',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _matchedUser!.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: th.textPrimary,
                            ),
                          ),
                          if (_matchedUser!.spPId.isNotEmpty ||
                              _matchedUser!.phoneNumber.isNotEmpty)
                            Text(
                              [
                                if (_matchedUser!.spPId.isNotEmpty)
                                  _matchedUser!.spPId,
                                if (_matchedUser!.phoneNumber.isNotEmpty)
                                  _matchedUser!.phoneNumber,
                              ].join(' • '),
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: Colors.green.shade700,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.verified, color: Colors.green.shade600, size: 18.sp),
                  ],
                ),
              ),
            ] else if (_statusMessage != null) ...[
              SizedBox(height: 8.h),
              Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: _statusIsSuccess
                      ? Colors.green.shade700
                      : Colors.orange.shade800,
                ),
              ),
            ],
            SizedBox(height: 12.h),
            TextField(
              controller: _nameController,
              focusNode: _nameFocusNode,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Player Name',
                hintText: 'Enter name if not registered',
                errorText: _nameError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_nameError != null) {
                  setState(() => _nameError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSearching ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryOrange,
            foregroundColor: Colors.white,
          ),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
