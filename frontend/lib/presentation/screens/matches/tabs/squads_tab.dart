import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/match_model.dart';
import 'package:scorepatner/data/models/team_model.dart';
import 'package:scorepatner/data/services/firebase_data_service.dart';
import 'package:scorepatner/data/services/test_match_engine.dart';
import 'package:scorepatner/presentation/screens/profile/player_profile_screen.dart';
import 'package:scorepatner/presentation/widgets/player_avatar_widget.dart';

class PlayerInfo {
  final String name;
  final String id;
  final String role;
  final bool isCaptain;
  final bool isViceCaptain;
  final String profileImageUrl;

  const PlayerInfo(
    this.name,
    this.id, {
    this.role = '',
    this.isCaptain = false,
    this.isViceCaptain = false,
    this.profileImageUrl = '',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerInfo &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name.trim().toLowerCase() == other.name.trim().toLowerCase();

  @override
  int get hashCode => Object.hash(id, name.trim().toLowerCase());
}

/// Builds the full squad list for Team 1 or Team 2 by combining the registered
/// [team] roster with anyone who participated in the [match] (main innings,
/// Super Over, or Test innings), deduplicating by user ID and name.
List<PlayerInfo> buildMatchTeamSquad({
  required MatchModel match,
  required bool isTeam1,
  TeamModel? team,
}) {
  final List<PlayerInfo> result = [];
  final Map<String, int> indexById = {};
  final Map<String, int> indexByName = {};

  bool isTemporaryId(String id) {
    return id.isEmpty ||
        id.startsWith('p_') ||
        id.startsWith('manual_') ||
        id.startsWith('player_');
  }

  void addOrMerge({
    required String id,
    required String name,
    String role = '',
    bool isCaptain = false,
    bool isViceCaptain = false,
    String profileImageUrl = '',
  }) {
    final cleanId = id.trim();
    final cleanName = name.trim();
    if (cleanName.isEmpty && cleanId.isEmpty) return;

    final nameKey = cleanName.toLowerCase();
    int? existingIdx;
    if (cleanId.isNotEmpty && indexById.containsKey(cleanId)) {
      existingIdx = indexById[cleanId];
    } else if (nameKey.isNotEmpty && indexByName.containsKey(nameKey)) {
      existingIdx = indexByName[nameKey];
    }

    if (existingIdx != null) {
      final cur = result[existingIdx];
      final preferIncomingId =
          isTemporaryId(cur.id) && !isTemporaryId(cleanId);
      final nextId = preferIncomingId ? cleanId : (cur.id.isNotEmpty ? cur.id : cleanId);
      result[existingIdx] = PlayerInfo(
        cur.name.isNotEmpty ? cur.name : cleanName,
        nextId,
        role: cur.role.isNotEmpty ? cur.role : role,
        isCaptain: cur.isCaptain || isCaptain,
        isViceCaptain: cur.isViceCaptain || isViceCaptain,
        profileImageUrl: cur.profileImageUrl.isNotEmpty
            ? cur.profileImageUrl
            : profileImageUrl,
      );
      if (nextId.isNotEmpty) indexById[nextId] = existingIdx;
      return;
    }

    final idx = result.length;
    result.add(PlayerInfo(
      cleanName.isNotEmpty ? cleanName : 'Player',
      cleanId,
      role: role,
      isCaptain: isCaptain,
      isViceCaptain: isViceCaptain,
      profileImageUrl: profileImageUrl,
    ));
    if (cleanId.isNotEmpty) indexById[cleanId] = idx;
    if (nameKey.isNotEmpty) indexByName[nameKey] = idx;
  }

  // 1. Registered full squad from TeamModel (includes players who didn't bat/bowl yet)
  if (team != null) {
    for (final p in team.players) {
      addOrMerge(
        id: p.userId,
        name: p.name,
        role: p.role,
        isCaptain: p.isCaptain ||
            (team.captainId.isNotEmpty && team.captainId == p.userId),
        isViceCaptain: p.isViceCaptain ||
            (team.viceCaptainId.isNotEmpty && team.viceCaptainId == p.userId),
        profileImageUrl: p.profileImageUrl,
      );
    }
  }

  final captainId = (isTeam1 ? match.team1CaptainId : match.team2CaptainId) ?? '';
  final vcId = (isTeam1 ? match.team1VCId : match.team2VCId) ?? '';

  // 2. Match participants (batters & bowlers from current + main + Test innings)
  void addFromTeamScore(TeamScore score) {
    for (final b in score.batters) {
      addOrMerge(
        id: b.playerId,
        name: b.playerName,
        isCaptain: captainId.isNotEmpty && b.playerId == captainId,
        isViceCaptain: vcId.isNotEmpty && b.playerId == vcId,
      );
    }
    for (final bw in score.bowlers) {
      addOrMerge(
        id: bw.playerId,
        name: bw.playerName,
        isCaptain: captainId.isNotEmpty && bw.playerId == captainId,
        isViceCaptain: vcId.isNotEmpty && bw.playerId == vcId,
      );
    }
  }

  final teamKey = isTeam1 ? 'team1' : 'team2';
  final primaryScore = isTeam1 ? match.team1Score : match.team2Score;
  addFromTeamScore(primaryScore);

  final mainScore = match.mainMatchScores?[teamKey];
  if (mainScore != null) {
    addFromTeamScore(mainScore);
  }

  if (match.matchFormat == 'Test') {
    for (final inn in TestMatchEngine.resolveInnings(match)) {
      if (inn.teamKey == teamKey) {
        for (final b in inn.score.batters) {
          addOrMerge(id: b.playerId, name: b.playerName);
        }
      } else {
        for (final bw in inn.bowlers) {
          addOrMerge(id: bw.playerId, name: bw.playerName);
        }
      }
    }
  }

  return result;
}

class SquadsTab extends StatefulWidget {
  final MatchModel match;

  const SquadsTab({super.key, required this.match});

  @override
  State<SquadsTab> createState() => _SquadsTabState();
}

class _SquadsTabState extends State<SquadsTab> {
  TeamModel? _team1;
  TeamModel? _team2;
  Map<String, String> _profilePhotos = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchTeams();
  }

  @override
  void didUpdateWidget(SquadsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.match.team1Id != widget.match.team1Id ||
        oldWidget.match.team2Id != widget.match.team2Id) {
      _fetchTeams();
    }
  }

  Future<void> _fetchTeams() async {
    FirebaseDataService? service;
    TeamModel? team1;
    TeamModel? team2;

    try {
      service = FirebaseDataService.instance;
      final fetched = await Future.wait([
        widget.match.team1Id.isNotEmpty
            ? service.getTeamById(widget.match.team1Id)
            : Future<TeamModel?>.value(null),
        widget.match.team2Id.isNotEmpty
            ? service.getTeamById(widget.match.team2Id)
            : Future<TeamModel?>.value(null),
      ]);
      team1 = fetched[0];
      team2 = fetched[1];
    } catch (_) {
      // Fallback to match score players below if team fetch or Firebase fails
    }

    final squad1 = buildMatchTeamSquad(
      match: widget.match,
      isTeam1: true,
      team: team1,
    );
    final squad2 = buildMatchTeamSquad(
      match: widget.match,
      isTeam1: false,
      team: team2,
    );

    final Map<String, String> photos = {};
    final Set<String> lookupIds = {};
    for (final p in [...squad1, ...squad2]) {
      if (p.profileImageUrl.isNotEmpty && p.id.isNotEmpty) {
        photos[p.id] = p.profileImageUrl;
      } else if (p.id.isNotEmpty &&
          !p.id.startsWith('p_') &&
          !p.id.startsWith('manual_') &&
          !p.id.startsWith('player_')) {
        final cached = PlayerAvatarWidget.getCachedPhoto(p.id);
        if (cached != null && cached.isNotEmpty) {
          photos[p.id] = cached;
        } else {
          lookupIds.add(p.id);
        }
      }
    }

    if (service != null && lookupIds.isNotEmpty) {
      await Future.wait(lookupIds.map((id) async {
        try {
          final user = await service!.findUserByAnyId(id);
          if (user != null && user.profileImageUrl.isNotEmpty) {
            photos[id] = user.profileImageUrl;
          }
        } catch (_) {}
      }));
    }

    if (mounted) {
      setState(() {
        _team1 = team1;
        _team2 = team2;
        _profilePhotos = photos;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final team1Players = buildMatchTeamSquad(
      match: widget.match,
      isTeam1: true,
      team: _team1,
    );
    final team2Players = buildMatchTeamSquad(
      match: widget.match,
      isTeam1: false,
      team: _team2,
    );

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: ThemeHelper.of(context).cardBg,
            child: TabBar(
              labelColor: AppTheme.primaryOrange,
              unselectedLabelColor: ThemeHelper.of(context).textSecondary,
              indicatorColor: AppTheme.primaryOrange,
              labelStyle: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.sp,
                letterSpacing: 0.5,
              ),
              unselectedLabelStyle: TextStyle(
                fontWeight: FontWeight.normal,
                fontSize: 12.sp,
                letterSpacing: 0.5,
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: [
                Tab(text: widget.match.team1Name.toUpperCase()),
                Tab(text: widget.match.team2Name.toUpperCase()),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildTeamList(context, team1Players, _team1),
                _buildTeamList(context, team2Players, _team2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamList(
    BuildContext context,
    List<PlayerInfo> players,
    TeamModel? team,
  ) {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: AppTheme.primaryOrange),
      );
    }
    if (players.isEmpty) {
      return Center(
        child: Text(
          'No squad players added yet',
          style: TextStyle(
            color: ThemeHelper.of(context).textSecondary,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(16.w),
      itemCount: players.length,
      itemBuilder: (ctx, index) {
        final player = players[index];

        TeamPlayer? fullPlayer;
        if (team != null && player.id.isNotEmpty) {
          for (final tp in team.players) {
            if (tp.userId == player.id) {
              fullPlayer = tp;
              break;
            }
          }
        }

        String role = player.role.isNotEmpty
            ? player.role
            : (fullPlayer?.role ?? 'Player');
        if (role.isEmpty) role = 'Player';

        String displayName = player.name.toUpperCase();
        final isCaptain = player.isCaptain ||
            (fullPlayer?.isCaptain ?? false) ||
            (team != null && team.captainId.isNotEmpty && team.captainId == player.id);
        final isViceCaptain = player.isViceCaptain ||
            (fullPlayer?.isViceCaptain ?? false) ||
            (team != null && team.viceCaptainId.isNotEmpty && team.viceCaptainId == player.id);

        if (isCaptain) {
          displayName += ' (C)';
        } else if (isViceCaptain) {
          displayName += ' (VC)';
        }

        final photoUrl = _profilePhotos[player.id] ??
            (player.profileImageUrl.isNotEmpty ? player.profileImageUrl : null);

        return Card(
          color: ThemeHelper.of(context).cardBg,
          child: ListTile(
            contentPadding:
                EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
            leading: PlayerAvatarWidget(
              profileImageUrl: photoUrl,
              playerId: player.id,
              playerName: player.name,
              size: 42.sp,
              enableProfileView: true,
            ),
            title: Text(
              displayName,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: ThemeHelper.of(context).textPrimary,
                fontSize: 14.sp,
                letterSpacing: 0.5,
                decoration: TextDecoration.underline,
                decorationColor: AppTheme.primaryOrange.withValues(alpha: 0.3),
                decorationStyle: TextDecorationStyle.dotted,
              ),
            ),
            subtitle: Text(
              role.toUpperCase(),
              style: TextStyle(
                color: ThemeHelper.of(context).textSecondary,
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
            onTap: () => _navigateToPlayerProfile(context, player.id),
          ),
        );
      },
    );
  }

  Future<void> _navigateToPlayerProfile(
    BuildContext context,
    String playerId,
  ) async {
    if (playerId.isEmpty) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: AppTheme.primaryOrange),
      ),
    );

    try {
      final user = await FirebaseDataService.instance.findUserByAnyId(playerId);
      if (!context.mounted) return;
      Navigator.pop(context);

      if (user != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlayerProfileScreen(player: user),
          ),
        );
      } else {
        if (playerId.startsWith('p_') ||
            playerId.startsWith('manual_') ||
            playerId.startsWith('player_')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Player profile not available for manually added players'),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Player profile not found')),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error loading profile')),
        );
      }
    }
  }
}
