import 'package:flutter/material.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/user_model.dart';
import 'package:scorepatner/data/services/player_search_service.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';

/// Reusable widget that asks whether umpires are wanted for a match and lets
/// organizers search & add registered umpires by SP-P ID or mobile number.
class UmpirePickerSection extends StatefulWidget {
  final bool needsUmpire;
  final ValueChanged<bool> onNeedsUmpireChanged;
  final List<MatchUmpire> umpires;
  final ValueChanged<List<MatchUmpire>> onUmpiresChanged;
  final bool showToggle;
  final bool compact;
  final Future<PlayerSearchResult> Function(String query)? searchPlayer;

  const UmpirePickerSection({
    super.key,
    required this.needsUmpire,
    required this.onNeedsUmpireChanged,
    required this.umpires,
    required this.onUmpiresChanged,
    this.showToggle = true,
    this.compact = false,
    this.searchPlayer,
  });

  @override
  State<UmpirePickerSection> createState() => _UmpirePickerSectionState();
}

class _UmpirePickerSectionState extends State<UmpirePickerSection> {
  static const List<String> _roles = [
    'On-Field Umpire',
    'Square Leg Umpire',
    'Third Umpire',
  ];

  final TextEditingController _queryController = TextEditingController();
  bool _isSearching = false;
  UserModel? _foundUser;
  String? _searchError;
  String _selectedRole = _roles.first;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _lookupUmpire() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchError = 'Enter an SP-P ID or 10-digit mobile number';
        _foundUser = null;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchError = null;
      _foundUser = null;
    });

    try {
      final searcher =
          widget.searchPlayer ?? PlayerSearchService.instance.searchPlayer;
      final result = await searcher(query);
      if (!mounted) return;
      if (result.isSuccess && result.player != null) {
        setState(() {
          _foundUser = result.player;
          _searchError = null;
        });
      } else {
        setState(() {
          _foundUser = null;
          _searchError =
              result.errorMessage ?? 'No registered user found for "$query"';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _foundUser = null;
          _searchError = 'Lookup failed. Check connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _addFoundUmpire() {
    final user = _foundUser;
    if (user == null) return;

    final alreadyAdded = widget.umpires.any(
      (u) =>
          (user.uid.isNotEmpty && u.userId == user.uid) ||
          (user.spPId.isNotEmpty &&
              u.spPId.toUpperCase() == user.spPId.toUpperCase()),
    );
    if (alreadyAdded) {
      setState(() {
        _searchError = '${user.name} is already added as an umpire';
      });
      return;
    }

    final added = MatchUmpire(
      userId: user.uid,
      name: user.name,
      spPId: user.spPId,
      profileImageUrl: user.profileImageUrl,
      role: _selectedRole,
    );
    widget.onUmpiresChanged([...widget.umpires, added]);
    _queryController.clear();
    setState(() {
      _foundUser = null;
      _searchError = null;
    });
  }

  void _removeUmpire(MatchUmpire umpire) {
    final updated = widget.umpires
        .where((u) => !(u.userId == umpire.userId && u.name == umpire.name))
        .toList();
    widget.onUmpiresChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final showPickerBody = !widget.showToggle || widget.needsUmpire;

    return Container(
      padding: EdgeInsets.all(widget.compact ? 12 : 16),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.needsUmpire
              ? AppTheme.primaryOrange.withValues(alpha: 0.45)
              : th.borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showToggle) ...[
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.gavel_rounded,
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
                        'Do you want Umpire(s)?',
                        style: TextStyle(
                          fontSize: widget.compact ? 13.5 : 15,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                      Text(
                        'Add via SP-P ID or mobile so players can review them',
                        style: TextStyle(
                          fontSize: 11,
                          color: th.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('No Umpire')),
                    selected: !widget.needsUmpire,
                    selectedColor: th.containerColor,
                    onSelected: (_) => widget.onNeedsUmpireChanged(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Yes, Add Umpire')),
                    selected: widget.needsUmpire,
                    selectedColor:
                        AppTheme.primaryOrange.withValues(alpha: 0.2),
                    onSelected: (_) => widget.onNeedsUmpireChanged(true),
                  ),
                ),
              ],
            ),
          ],

          if (showPickerBody) ...[
            if (widget.showToggle) const SizedBox(height: 14),

            // Role pills
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _roles.map((role) {
                final selected = role == _selectedRole;
                return ChoiceChip(
                  label: Text(role, style: const TextStyle(fontSize: 11)),
                  selected: selected,
                  selectedColor: AppTheme.primaryOrange.withValues(alpha: 0.2),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _selectedRole = role),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),

            // Search input + lookup button
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _lookupUmpire(),
                    decoration: InputDecoration(
                      labelText: 'Umpire SP-P ID or Mobile Number',
                      hintText: 'e.g. SPP12345678 or 9876543210',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      filled: true,
                      fillColor: th.containerColor,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isSearching ? null : _lookupUmpire,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSearching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Find',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                ),
              ],
            ),

            if (_searchError != null) ...[
              const SizedBox(height: 8),
              Text(
                _searchError!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],

            if (_foundUser != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    PlayerAvatarWidget(
                      profileImageUrl: _foundUser!.profileImageUrl.isNotEmpty
                          ? _foundUser!.profileImageUrl
                          : null,
                      playerId: _foundUser!.uid,
                      playerName: _foundUser!.name,
                      size: 38,
                      enableProfileView: false,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _foundUser!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: th.textPrimary,
                            ),
                          ),
                          Text(
                            [
                              if (_foundUser!.spPId.isNotEmpty)
                                _foundUser!.spPId,
                              if (_foundUser!.phoneNumber.isNotEmpty)
                                PlayerSearchService.maskPhoneNumber(
                                  _foundUser!.phoneNumber,
                                ),
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: th.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _addFoundUmpire,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (widget.umpires.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Assigned Umpires (${widget.umpires.length})',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: th.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              ...widget.umpires.map(
                (ump) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: th.containerColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: th.borderColor),
                  ),
                  child: Row(
                    children: [
                      PlayerAvatarWidget(
                        profileImageUrl: ump.profileImageUrl.isNotEmpty
                            ? ump.profileImageUrl
                            : null,
                        playerId: ump.userId,
                        playerName: ump.name,
                        size: 32,
                        enableProfileView: false,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ump.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: th.textPrimary,
                              ),
                            ),
                            Text(
                              [
                                ump.role,
                                if (ump.spPId.isNotEmpty) ump.spPId,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: th.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _removeUmpire(ump),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Colors.redAccent,
                        ),
                        tooltip: 'Remove umpire',
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
