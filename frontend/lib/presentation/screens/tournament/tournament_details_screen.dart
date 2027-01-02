import 'package:flutter/material.dart';
import 'package:scorepatner/presentation/widgets/common/scorepartner_app_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/deep_link_parser.dart';
import '../../../data/models/team_model.dart';
import '../../widgets/tournament_banner_generator.dart';
import '../../widgets/tournament/tournament_flowchart_view.dart';
import '../../widgets/tournament/tournament_points_table.dart';
import '../../widgets/tournament/tournament_badges_posters_tab.dart';
import '../../widgets/team_logo_widget.dart';
import '../teams/team_details_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:image_picker/image_picker.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:intl/intl.dart';
import '../../../data/models/match_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../../data/services/player_search_service.dart';
import '../../../data/services/test_match_engine.dart';
import '../../../data/services/tournament_fixture_engine.dart';
import '../../../data/services/tournament_summary_engine.dart';
import '../../widgets/tournament/tournament_summary_sheet.dart';
import '../../providers/auth_provider.dart';
import '../matches/live_scoring_screen.dart';
import '../matches/match_detail_screen.dart';
import '../matches/create_match_screen.dart'; // Added
import 'tournament_join_requests_screen.dart'; // Added
import '../../widgets/toss_selection_dialog.dart';
import '../../widgets/match_config_dialog.dart';
import '../../widgets/manage_admins_dialog.dart';
import '../../widgets/qr_scanner_screen.dart';
import '../ground/ground_profile_screen.dart';
import '../profile/player_profile_screen.dart';
import '../../../data/models/user_model.dart';
import '../../widgets/player_avatar_widget.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart';

/// Enhanced Tournament Details Screen with Fixtures, Points Table, Stats, MVP
class TournamentDetailsScreen extends StatefulWidget {
  final TournamentModel tournament;

  const TournamentDetailsScreen({super.key, required this.tournament});

  @override
  State<TournamentDetailsScreen> createState() => _TournamentDetailsScreenState();
}

class _TournamentDetailsScreenState extends State<TournamentDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Map<String, TeamModel> _teamsMap = {};
  final Map<String, Future<MatchModel?>> _fixtureMatchFutures = {};
  bool _isLoadingTeams = true;
  late TournamentModel _tournament;
  
  String _teamsSearchQuery = '';
  String _selectedGroupFilter = 'All';
  String? _expandedTeamPointsId;
  bool _showFixturesFlowchart = false;
  int? _teamsPoolCount;

  int get _activeTeamsPoolCount =>
      (_teamsPoolCount ?? (_tournament.groups?.length ?? 1)).clamp(1, 8);

  Future<void> _saveTournamentGroups(
    Map<String, List<String>> newGroups, {
    bool resetPoolCount = false,
  }) async {
    setState(() {
      _tournament = _tournament.copyWith(groups: newGroups);
      if (resetPoolCount) {
        _teamsPoolCount = newGroups.isEmpty ? 1 : newGroups.length.clamp(1, 8);
      }
    });
    final ok = await FirebaseDataService.instance.updateTournament(
      _tournament.id,
      {'groups': newGroups},
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to save group changes. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
    _tabController = TabController(length: 7, vsync: this);
    _loadTeams();
    
    // Auto-migrate old match data to populate empty bestBowling/Economy arrays
    _runMigrationAndReload();
    
    // Increment views
    FirebaseDataService.instance.incrementTournamentViews(widget.tournament.id);
  }
  
  Future<void> _runMigrationAndReload() async {
    // Fetch fresh tournament data without scanning the whole database on every open
    final updatedTournament = await FirebaseDataService.instance.getTournamentById(widget.tournament.id);
    if (updatedTournament != null && mounted) {
      setState(() {
        _fixtureMatchFutures.clear();
        _tournament = updatedTournament;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTeams() async {
    final teams = <String, TeamModel>{};
    for (final teamId in _tournament.registeredTeamIds) {
      final team = await FirebaseDataService.instance.getTeamById(teamId);
      if (team != null) {
        teams[teamId] = team;
      }
    }
    if (mounted) {
      setState(() {
        _teamsMap = teams;
        _isLoadingTeams = false;
      });
    }
  }

  Future<void> _generateFixtures({
    bool shuffle = false,
    bool openFlowchart = true,
    int? groupCount,
    bool preserveGroups = true,
  }) async {
    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppTheme.primaryOrange),
                SizedBox(height: 16.h),
                const Text('Generating match flowchart...'),
              ],
            ),
          ),
        ),
      ),
    );
    
    try {
      // Refresh tournament + teams so recently added teams are always included
      final latestTournament =
          await FirebaseDataService.instance.getTournamentById(_tournament.id) ??
              _tournament;
      final teams = <TeamModel>[];
      final refreshedTeamsMap = Map<String, TeamModel>.from(_teamsMap);
      for (final teamId in latestTournament.registeredTeamIds) {
        final existing = refreshedTeamsMap[teamId];
        if (existing != null) {
          teams.add(existing);
        } else {
          final fetched = await FirebaseDataService.instance.getTeamById(teamId);
          if (fetched != null) {
            refreshedTeamsMap[teamId] = fetched;
            teams.add(fetched);
          }
        }
      }

      if (teams.length < 2) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Add at least 2 teams before generating flowchart'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // Generate fixtures
      final isGroupFormat = latestTournament.format.toLowerCase() == 'group';
      final effectiveGroupCount =
          groupCount ?? latestTournament.groups?.length;
      final fixtures = await FirebaseDataService.instance.generateFixtures(
        tournamentId: latestTournament.id,
        format: latestTournament.format,
        teams: teams,
        startDate: latestTournament.startDate,
        shuffle: shuffle,
        groupCount: isGroupFormat ? effectiveGroupCount : null,
        customGroups: (isGroupFormat && !shuffle && preserveGroups)
            ? latestTournament.groups
            : null,
      );
      
      // Reload tournament data
      final updatedTournament =
          await FirebaseDataService.instance.getTournamentById(_tournament.id);
      
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        
        if (updatedTournament != null) {
          setState(() {
            _tournament = updatedTournament;
            _teamsMap = refreshedTeamsMap;
            _showFixturesFlowchart = openFlowchart;
          });
          if (openFlowchart && _tabController.index != 1) {
            _tabController.animateTo(1);
          }
          
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✅ Generated ${fixtures.length} matches for ${updatedTournament.format.toUpperCase()} flowchart',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showGenerateFlowchartSheet() {
    final hasActiveMatches = _tournament.fixtures.any((f) {
      final st = f.status.toLowerCase();
      return st == 'live' || st == 'completed' || st == 'finished';
    });
    final isGroupFormat = _tournament.format.toLowerCase() == 'group';
    final teamCount = _tournament.registeredTeamIds.length;
    final maxPools = (teamCount ~/ 2).clamp(1, 8);
    final currentPools =
        (_tournament.groups?.length ?? 1).clamp(1, maxPools);
    int selectedPools = currentPools;

    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      builder: (sheetCtx) {
        final th = ThemeHelper.of(sheetCtx);
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 20.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: const Icon(
                          Icons.account_tree_rounded,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Generate Team Match Flowchart',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w800,
                                color: th.textPrimary,
                              ),
                            ),
                            Text(
                              '$teamCount Teams • ${_tournament.format.toUpperCase()} format',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: th.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (isGroupFormat && teamCount >= 2) ...[
                    SizedBox(height: 14.h),
                    Text(
                      'Number of Groups / Pools',
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        fontWeight: FontWeight.w700,
                        color: th.textPrimary,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Wrap(
                      spacing: 8.w,
                      runSpacing: 6.h,
                      children: [
                        for (int n = 1; n <= maxPools; n++)
                          ChoiceChip(
                            label: Text(n == 1 ? '1 Group' : '$n Pools'),
                            selected: selectedPools == n,
                            onSelected: (sel) {
                              if (sel) setSheetState(() => selectedPools = n);
                            },
                            selectedColor: AppTheme.primaryOrange,
                            labelStyle: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w700,
                              color: selectedPools == n
                                  ? Colors.white
                                  : th.textPrimary,
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (hasActiveMatches) ...[
                    SizedBox(height: 12.h),
                    Container(
                      padding: EdgeInsets.all(10.w),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10.r),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.amber,
                            size: 18,
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              'Regenerating will replace existing tournament fixtures.',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: th.isDark
                                    ? Colors.amber[200]
                                    : Colors.amber[900],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: 16.h),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _generateFixtures(
                              shuffle: false,
                              openFlowchart: true,
                              groupCount: isGroupFormat ? selectedPools : null,
                              preserveGroups: selectedPools == currentPools &&
                                  _tournament.groups != null,
                            );
                          },
                          icon: const Icon(Icons.format_list_numbered_rounded),
                          label: const Text('Keep Order'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: th.textPrimary,
                            padding: EdgeInsets.symmetric(vertical: 13.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _generateFixtures(
                              shuffle: true,
                              openFlowchart: true,
                              groupCount: isGroupFormat ? selectedPools : null,
                              preserveGroups: false,
                            );
                          },
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle Draw'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: 13.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _shareViaApps() {
    final t = _tournament;
    final shareText = '''
🏏 Join my tournament "${t.name}" on ScorePartner!

📍 Location: ${t.location}
📅 Date: ${_formatDate(t.startDate)} - ${_formatDate(t.endDate)}
🎯 Format: ${t.format.toUpperCase()} • ${t.overs} Overs
🏆 Prize Pool: ₹${t.prizePool.toStringAsFixed(0)}
👥 Teams: ${t.registeredTeamIds.length}/${t.maxTeams}

Click here to join or view:
${AppConstants.tournamentUrl(t.id)}
''';

    Share.share(shareText, subject: 'Join ${t.name} on ScorePartner');
  }

  void _showEditTournamentDialog() {
    final nameController = TextEditingController(text: _tournament.name);
    final locationController = TextEditingController(text: _tournament.location);
    final descriptionController = TextEditingController(text: _tournament.description);
    final entryFeeController = TextEditingController(text: _tournament.entryFee.toStringAsFixed(0));
    final prizePoolController = TextEditingController(text: _tournament.prizePool.toStringAsFixed(0));
    DateTime startDate = _tournament.startDate;
    DateTime endDate = _tournament.endDate;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final th = ThemeHelper.of(dialogCtx);
          return AlertDialog(
            title: const Text('Edit Tournament'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Tournament Name',
                      prefixIcon: Icon(Icons.emoji_events, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: locationController,
                    decoration: const InputDecoration(
                      labelText: 'Location',
                      prefixIcon: Icon(Icons.location_on, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8.r),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: startDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                startDate = picked;
                                if (endDate.isBefore(startDate)) {
                                  endDate = startDate;
                                }
                              });
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Start Date',
                              prefixIcon: Icon(Icons.calendar_today, size: 18, color: AppTheme.primaryOrange),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                            child: Text(
                              DateFormat('dd MMM yyyy').format(startDate),
                              style: TextStyle(fontSize: 13.sp, color: th.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8.r),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                              firstDate: startDate,
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              setDialogState(() => endDate = picked);
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'End Date',
                              prefixIcon: Icon(Icons.event, size: 18, color: AppTheme.primaryOrange),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                            child: Text(
                              DateFormat('dd MMM yyyy').format(endDate),
                              style: TextStyle(fontSize: 13.sp, color: th.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: descriptionController,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      prefixIcon: Icon(Icons.description, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 3,
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: entryFeeController,
                    decoration: const InputDecoration(
                      labelText: 'Entry Fee (₹)',
                      prefixIcon: Icon(Icons.payments, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: prizePoolController,
                    decoration: const InputDecoration(
                      labelText: 'Prize Pool (₹)',
                      prefixIcon: Icon(Icons.emoji_events, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(dialogCtx);
                  final updates = {
                    'name': nameController.text.trim(),
                    'location': locationController.text.trim(),
                    'description': descriptionController.text.trim(),
                    'startDate': startDate.toIso8601String(),
                    'endDate': endDate.toIso8601String(),
                    'entryFee': double.tryParse(entryFeeController.text) ?? 0,
                    'prizePool': double.tryParse(prizePoolController.text) ?? 0,
                  };
                  try {
                    final ok = await FirebaseDataService.instance.updateTournament(
                      _tournament.id,
                      updates,
                    );
                    if (!mounted) return;
                    if (ok) {
                      setState(() {
                        _tournament = _tournament.copyWith(
                          name: updates['name'] as String,
                          location: updates['location'] as String,
                          description: updates['description'] as String,
                          startDate: startDate,
                          endDate: endDate,
                          entryFee: updates['entryFee'] as double,
                          prizePool: updates['prizePool'] as double,
                        );
                      });
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok
                            ? '✅ Tournament updated successfully'
                            : '❌ Failed to update tournament'),
                        backgroundColor: ok ? Colors.green : Colors.red,
                      ),
                    );
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('❌ Error: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showManageAdmins() {
    showDialog(
      context: context,
      builder: (context) => ManageAdminsDialog(
        tournamentId: _tournament.id,
        organizerId: _tournament.organizerId,
        currentAdminIds: _tournament.adminIds,
        onAdminsUpdated: (newAdminIds) {
          // Tournament will refresh automatically via stream
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ Admins updated successfully')),
          );
        },
      ),
    );
  }

  void _showDeleteTournamentDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Tournament'),
        content: Text('Are you sure you want to delete "${_tournament.name}"? This will permanently delete the tournament and all its matches. This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext); // Close dialog

              // Show loading indicator using the outer context
              if (!mounted) return;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (loadingContext) => const Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange)),
              );

              final success = await FirebaseDataService.instance.deleteTournament(_tournament.id);

              if (mounted) {
                // Pop the loading indicator using screen context
                Navigator.of(context).pop(); 

                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Tournament deleted successfully')),
                  );
                  Navigator.of(context).pop(); // Go back to previous screen
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Failed to delete tournament'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveBannerBytes(
    Uint8List finalBytes, {
    String successMessage = '✅ Background image updated!',
  }) async {
    if (!mounted) return;
    final th = ThemeHelper.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          color: th.cardBg,
          child: Padding(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppTheme.primaryOrange),
                SizedBox(height: 16.h),
                Text(
                  'Updating background...',
                  style: TextStyle(color: th.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final dataUrl = 'data:image/png;base64,${base64Encode(finalBytes)}';
      if (dataUrl.length > 900000) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Image too large. Please choose a smaller image.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      await FirebaseDataService.instance.updateTournament(
        _tournament.id,
        {'bannerUrl': dataUrl},
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _showChangeBackgroundSheet() async {
    final th = ThemeHelper.of(context);
    final hasCustomBanner =
        _tournament.bannerUrl != null && _tournament.bannerUrl!.isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: th.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 20.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: th.textSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  'Tournament Background',
                  style: TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w800,
                    color: th.textPrimary,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  'Generate an AI cricket banner or upload from gallery',
                  style: TextStyle(fontSize: 12.5.sp, color: th.textSecondary),
                ),
                SizedBox(height: 16.h),
                ListTile(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 6.h,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14.r),
                    side: BorderSide(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.35),
                    ),
                  ),
                  tileColor: AppTheme.primaryOrange
                      .withValues(alpha: th.isDark ? 0.14 : 0.07),
                  leading: Container(
                    width: 44.w,
                    height: 44.w,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primaryOrange, Color(0xFFFF8F3F)],
                      ),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 22.sp,
                    ),
                  ),
                  title: Text(
                    'AI Generated Banner',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: th.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Uses tournament name & location with bat, ball & wickets',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: th.textSecondary,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.primaryOrange,
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _showAiBannerGeneratorSheet();
                  },
                ),
                SizedBox(height: 10.h),
                ListTile(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 4.h,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14.r),
                    side: BorderSide(
                      color: th.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  leading: Container(
                    width: 44.w,
                    height: 44.w,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Icon(
                      Icons.photo_library_rounded,
                      color: const Color(0xFF3B82F6),
                      size: 22.sp,
                    ),
                  ),
                  title: Text(
                    'Choose from Gallery',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: th.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Pick a photo from your device (800×400)',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: th.textSecondary,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: th.textSecondary,
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndUploadBanner();
                  },
                ),
                if (hasCustomBanner) ...[
                  SizedBox(height: 10.h),
                  ListTile(
                    contentPadding: EdgeInsets.symmetric(horizontal: 12.w),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    leading: Icon(
                      Icons.restart_alt_rounded,
                      color: Colors.redAccent,
                    ),
                    title: const Text(
                      'Reset to Default Gradient',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await FirebaseDataService.instance.updateTournament(
                        _tournament.id,
                        {'bannerUrl': ''},
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Background reset to default'),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAiBannerGeneratorSheet() async {
    final nameCtrl = TextEditingController(text: _tournament.name);
    final locCtrl = TextEditingController(
      text: _tournament.location.isNotEmpty
          ? _tournament.location
          : 'Cricket Ground',
    );
    var selectedStyle = TournamentBannerGenerator.pickSmartStyle(
      _tournament.name,
      _tournament.location,
    );
    var selectedScene = TournamentBannerGenerator.pickSmartScene(
      _tournament.name,
      _tournament.location,
    );
    var seed = 0;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ThemeHelper.of(context).cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      builder: (sheetCtx) {
        final th = ThemeHelper.of(sheetCtx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20.w,
                12.h,
                20.w,
                MediaQuery.of(ctx).viewInsets.bottom + 20.h,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: th.textSecondary.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 14.h),
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          color: AppTheme.primaryOrange,
                          size: 22.sp,
                        ),
                        SizedBox(width: 8.w),
                        Expanded(
                          child: Text(
                            'AI Banner Studio',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w800,
                              color: th.textPrimary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            setModalState(() {
                              seed += 1;
                              selectedStyle =
                                  TournamentBannerGenerator.pickSmartStyle(
                                nameCtrl.text,
                                locCtrl.text,
                                variation: seed,
                              );
                              selectedScene =
                                  TournamentBannerGenerator.pickSmartScene(
                                nameCtrl.text,
                                locCtrl.text,
                                variation: seed,
                              );
                            });
                          },
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 16.sp,
                            color: AppTheme.primaryOrange,
                          ),
                          label: const Text(
                            'Regenerate',
                            style: TextStyle(
                              color: AppTheme.primaryOrange,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 10.h),
                    TournamentBannerPreview(
                      tournamentName: nameCtrl.text,
                      location: locCtrl.text,
                      style: selectedStyle,
                      scene: selectedScene,
                      seed: seed,
                    ),
                    SizedBox(height: 12.h),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: TournamentBannerScene.values.map((scene) {
                          final isSelected = scene == selectedScene;
                          return Padding(
                            padding: EdgeInsets.only(right: 8.w),
                            child: ChoiceChip(
                              avatar: Icon(
                                scene.icon,
                                size: 15.sp,
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.primaryOrange,
                              ),
                              label: Text(
                                scene.label,
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      isSelected ? Colors.white : th.textPrimary,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: AppTheme.primaryOrange,
                              backgroundColor: th.containerColor,
                              onSelected: (_) {
                                setModalState(() => selectedScene = scene);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: TournamentBannerGenerator.styles.map((style) {
                          final isSelected = style.id == selectedStyle.id;
                          return Padding(
                            padding: EdgeInsets.only(right: 8.w),
                            child: ChoiceChip(
                              label: Text(
                                style.label,
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      isSelected ? Colors.white : th.textPrimary,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: style.accent,
                              backgroundColor: th.containerColor,
                              onSelected: (_) {
                                setModalState(() => selectedStyle = style);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    TextField(
                      controller: nameCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Tournament Name',
                        prefixIcon: const Icon(Icons.emoji_events_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        filled: true,
                        fillColor: th.containerColor,
                      ),
                    ),
                    SizedBox(height: 10.h),
                    TextField(
                      controller: locCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Location / Ground',
                        prefixIcon: const Icon(Icons.location_on_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        filled: true,
                        fillColor: th.containerColor,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final renderName = nameCtrl.text.trim();
                          final renderLoc = locCtrl.text.trim();
                          Navigator.pop(sheetCtx);
                          final bytes =
                              await TournamentBannerGenerator.renderBannerToBytes(
                            tournamentName: renderName,
                            location: renderLoc,
                            style: selectedStyle,
                            scene: selectedScene,
                            seed: seed,
                          );
                          if (bytes.isEmpty || !mounted) return;
                          await _saveBannerBytes(
                            bytes,
                            successMessage:
                                '✨ AI tournament banner applied!',
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                        ),
                        icon: const Icon(Icons.check_circle_rounded),
                        label: Text(
                          'Use This Background',
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    locCtrl.dispose();
  }

  Future<void> _pickAndUploadBanner() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 400,
        imageQuality: 80,
      );

      if (pickedFile == null) return;

      final Uint8List rawBytes = await pickedFile.readAsBytes();
      debugPrint('📸 Banner image raw size: ${rawBytes.length} bytes');

      // Resize to 800x400 for banner
      Uint8List finalBytes = rawBytes;
      try {
        final codec = await ui.instantiateImageCodec(
          rawBytes,
          targetWidth: 800,
          targetHeight: 400,
        );
        final frame = await codec.getNextFrame();
        final byteData =
            await frame.image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          finalBytes = byteData.buffer.asUint8List();
          debugPrint('📸 Resized to 800x400: ${finalBytes.length} bytes');
        }
      } catch (e) {
        debugPrint('⚠️ Resize failed, using original: $e');
      }

      await _saveBannerBytes(finalBytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showQRCode() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.qr_code, color: AppTheme.primaryOrange),
            SizedBox(width: 8.w),
            Expanded(
              child: Text(
                _tournament.name,
                style: TextStyle(fontSize: 16.sp),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                constraints: BoxConstraints(maxWidth: 220.w, maxHeight: 220.w),
                padding: EdgeInsets.all(10.w),
                decoration: BoxDecoration(
                  color: ThemeHelper.of(context).cardBg,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(color: ThemeHelper.of(context).dividerColor!),
                ),
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: QrImageView(
                    data: AppConstants.tournamentUrl(_tournament.id),
                    version: QrVersions.auto,
                    size: 200.sp,
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                'Tournament ID: ${_tournament.id}',
                style: TextStyle(fontSize: 11.sp, color: ThemeHelper.of(context).textSecondary),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8.h),
              const Text(
                'Scan to join tournament',
                style: TextStyle(color: AppTheme.primaryOrange, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TournamentModel?>(
      stream: FirebaseDataService.instance.streamTournament(_tournament.id),
      initialData: _tournament,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(body: Center(child: Text('Error loading tournament')));
        }
        
        if (snapshot.connectionState == ConnectionState.active && !snapshot.hasData) {
          // Document was deleted. Return a placeholder or empty Scaffold while the deletion pop finishes.
          return Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        if (snapshot.hasData && snapshot.data != null) {
          _tournament = snapshot.data!;
        }
        return Scaffold(
          backgroundColor: ThemeHelper.of(context).scaffoldBg,
          body: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final hasBanner = _tournament.bannerUrl != null &&
                  _tournament.bannerUrl!.isNotEmpty;
              final statusText = _tournament.effectiveStatus.toUpperCase();
              final statusDotColor = _getStatusDotColor(_tournament.effectiveStatus);

              return [
                SliverAppBar(
                  expandedHeight: 304,
                  pinned: true,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  surfaceTintColor: Colors.transparent,
                  backgroundColor:
                      ScorePartnerHeaderPalette.solidFallback(isDark: isDark),
                  foregroundColor: Colors.white,
                  iconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
                  actionsIconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
                  systemOverlayStyle:
                      ScorePartnerHeaderPalette.lightSystemOverlayStyle,
                  leadingWidth: 58,
                  leading: Center(
                    child: ScorePartnerGlassIconButton.back(
                      context,
                      useDarkScrim: hasBanner,
                    ),
                  ),
                  titleSpacing: 4,
                  title: Builder(
                    builder: (context) {
                      final opacity = _collapsedTitleOpacity(
                        context,
                        fallbackScrolled: innerBoxIsScrolled,
                      );
                      return AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: opacity,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _tournament.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: statusDotColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    '$statusText • ${_tournament.registeredTeamIds.length} Teams',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.9),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  actions: [
                    Center(
                      child: ScorePartnerGlassIconButton(
                        icon: Icons.share_rounded,
                        tooltip: 'Share Tournament',
                        useDarkScrim: hasBanner,
                        onPressed: _shareViaApps,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Consumer<AuthProvider>(
                      builder: (context, auth, _) {
                        final userId = auth.user?.uid;
                        final isOrganizer = userId == _tournament.organizerId;
                        final isAdmin = _tournament.adminIds.contains(userId);
                        final canManage = isOrganizer || isAdmin;
                        return PopupMenuButton<String>(
                          tooltip: 'More options',
                          padding: EdgeInsets.zero,
                          onSelected: (value) async {
                            switch (value) {
                              case 'copy_link':
                                final link =
                                    AppConstants.tournamentUrl(_tournament.id);
                                await Clipboard.setData(
                                  ClipboardData(text: link),
                                );
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Tournament link copied!'),
                                    ),
                                  );
                                }
                                break;

                              case 'qr_code':
                                _showQRCode();
                                break;
                              case 'manage_admins':
                                _showManageAdmins();
                                break;
                              case 'summary_sheet':
                                showTournamentSummarySheet(
                                  context,
                                  tournament: _tournament,
                                  teamsMap: _teamsMap,
                                );
                                break;
                              case 'view_join_requests':
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        TournamentJoinRequestsScreen(
                                      tournament: _tournament,
                                    ),
                                  ),
                                );
                                break;
                              case 'edit_tournament':
                                _showEditTournamentDialog();
                                break;
                              case 'change_background':
                                _showChangeBackgroundSheet();
                                break;
                              case 'delete_tournament':
                                _showDeleteTournamentDialog();
                                break;
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'copy_link',
                              child: ListTile(
                                leading: Icon(
                                  Icons.copy,
                                  color: AppTheme.primaryOrange,
                                ),
                                title: Text('Copy Link'),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'qr_code',
                              child: ListTile(
                                leading: Icon(
                                  Icons.qr_code,
                                  color: AppTheme.primaryOrange,
                                ),
                                title: Text('Show QR Code'),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            if (isOrganizer)
                              const PopupMenuItem(
                                value: 'manage_admins',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.admin_panel_settings,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  title: Text('Manage Admins'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (canManage &&
                                TournamentSummaryEngine.isFinalMatchCompleted(
                                  _tournament,
                                  const [],
                                ))
                              const PopupMenuItem(
                                value: 'summary_sheet',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.summarize_rounded,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  title: Text('Summary Sheet'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (canManage)
                              const PopupMenuItem(
                                value: 'view_join_requests',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.group_add,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  title: Text('Join Requests'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (canManage)
                              const PopupMenuItem(
                                value: 'edit_tournament',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.edit,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  title: Text('Edit Tournament'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (canManage)
                              const PopupMenuItem(
                                value: 'change_background',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.image,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  title: Text('Change Background'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (canManage)
                              const PopupMenuItem(
                                value: 'delete_tournament',
                                child: ListTile(
                                  leading:
                                      Icon(Icons.delete, color: Colors.red),
                                  title: Text(
                                    'Delete Tournament',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.only(right: 10, left: 2),
                            child: Center(
                              child: ScorePartnerGlassIconBox(
                                icon: Icons.more_vert_rounded,
                                useDarkScrim: hasBanner,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  flexibleSpace: Stack(
                    fit: StackFit.expand,
                    children: [
                      FlexibleSpaceBar(
                        centerTitle: false,
                        collapseMode: CollapseMode.pin,
                        background: _AnimatedTournamentHeader(
                          tournamentName: _tournament.name,
                          location: _tournament.location,
                          status: _tournament.effectiveStatus,
                          teamsCount: _tournament.registeredTeamIds.length,
                          maxTeams: _tournament.maxTeams,
                          views: _tournament.views,
                          bannerUrl: _tournament.bannerUrl,
                        ),
                      ),
                      Builder(
                        builder: (context) {
                          final opacity = _collapsedTitleOpacity(
                            context,
                            fallbackScrolled: innerBoxIsScrolled,
                          );
                          if (opacity <= 0.01) return const SizedBox.shrink();
                          return Opacity(
                            opacity: opacity,
                            child: ScorePartnerHeaderBackdrop(
                              isDark: isDark,
                              showBorderHairline: true,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(60),
                    child: _buildNavigationPills(),
                  ),
                ),
              ];
            },
            body: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildFixturesTab(),
                _buildTeamsTab(),
                _buildPointsTable(),
                _buildStatsTab(),
                _buildMVPTab(),
                _buildBadgesAndPostersTab(),
              ],
            ),
          ),
        );
      },
    );
  }

  double _collapsedTitleOpacity(
    BuildContext context, {
    required bool fallbackScrolled,
  }) {
    final settings =
        context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    if (settings == null || settings.maxExtent <= settings.minExtent) {
      return fallbackScrolled ? 1.0 : 0.0;
    }
    final fraction = ((settings.maxExtent - settings.currentExtent) /
            (settings.maxExtent - settings.minExtent))
        .clamp(0.0, 1.0);
    return ((fraction - 0.55) / 0.30).clamp(0.0, 1.0);
  }

  Color _getStatusDotColor(String status) {
    switch (status.toLowerCase()) {
      case 'live':
        return const Color(0xFF4ADE80);
      case 'upcoming':
        return const Color(0xFF60A5FA);
      case 'registration':
        return const Color(0xFFC084FC);
      case 'completed':
        return const Color(0xFFCBD5E1);
      default:
        return Colors.white;
    }
  }

  Widget _buildBadgesAndPostersTab() {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final userId = auth.user?.uid;
        final canManage = userId != null &&
            (userId == _tournament.organizerId ||
                _tournament.adminIds.contains(userId));
        return TournamentBadgesPostersTab(
          tournament: _tournament,
          teamsMap: _teamsMap,
          canManage: canManage,
        );
      },
    );
  }

  List<Map<String, dynamic>> get _navItems => [
    {'icon': Icons.description_rounded, 'label': 'Overview', 'tabIndex': 0},
    {'icon': Icons.calendar_month_rounded, 'label': 'Fixtures', 'tabIndex': 1},
    {'icon': Icons.groups_rounded, 'label': 'Teams', 'tabIndex': 2},
    {'icon': Icons.table_chart_rounded, 'label': 'Table', 'tabIndex': 3},
    {'icon': Icons.bar_chart_rounded, 'label': 'Stats', 'tabIndex': 4},
    {'icon': Icons.star_rounded, 'label': 'MVPs', 'tabIndex': 5},
    {'icon': Icons.workspace_premium_rounded, 'label': 'Badges & Posters', 'tabIndex': 6},
  ];

  Widget _buildNavigationPills() {
    final th = ThemeHelper.of(context);
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, child) {
        return Container(
          height: 60,
          decoration: BoxDecoration(
            color: th.scaffoldBg,
            border: Border(
              bottom: BorderSide(
                color: th.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            itemCount: _navItems.length,
            itemBuilder: (context, index) {
              final item = _navItems[index];
              return _buildNavPill(item);
            },
          ),
        );
      },
    );
  }

  Widget _buildNavPill(Map<String, dynamic> item) {
    final th = ThemeHelper.of(context);
    final isSelected = _tabController.index == item['tabIndex'];

    return Padding(
      padding: EdgeInsets.only(right: 8.w),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(100.r),
          onTap: () {
            _tabController.animateTo(item['tabIndex']);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? const LinearGradient(
                      colors: [AppTheme.primaryOrange, Color(0xFFFF7A2F)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: isSelected ? null : th.cardBg,
              borderRadius: BorderRadius.circular(100.r),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.30),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
              border: Border.all(
                color: isSelected
                    ? Colors.transparent
                    : (th.isDark
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.black.withValues(alpha: 0.07)),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  item['icon'],
                  color: isSelected ? Colors.white : th.textSecondary,
                  size: 16.sp,
                ),
                SizedBox(width: 6.w),
                Text(
                  item['label'],
                  style: TextStyle(
                    color: isSelected ? Colors.white : th.textPrimary,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 12.5.sp,
                    letterSpacing: isSelected ? 0.2 : 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== OVERVIEW TAB ====================
  Widget _buildOverviewTab() {
    final t = _tournament;
    final th = ThemeHelper.of(context);
    final statusColor = _getStatusColor(t.effectiveStatus);
    final bool isLeather = t.ballType.toLowerCase().contains('leather');
    final String matchTypeLabel = t.matchFormat == 'Test'
        ? 'Test Match'
        : '${t.matchFormat.isNotEmpty ? t.matchFormat : "T20"} • ${t.overs} Ov';
    final int completedCount =
        t.fixtures.where((f) => f.status == 'completed').length;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 28.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ======== Quick Tournament Snapshot ========
          _buildQuickStats(t, completedCount),
          SizedBox(height: 16.h),

          // ======== Tournament Details Bento Card ========
          Container(
            decoration: BoxDecoration(
              color: th.cardBg,
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: th.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: th.isDark
                      ? Colors.black.withValues(alpha: 0.28)
                      : Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.all(16.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36.w,
                        height: 36.w,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppTheme.primaryOrange.withValues(alpha: 0.20),
                              AppTheme.primaryOrange.withValues(alpha: 0.08),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(11.r),
                        ),
                        child: Icon(
                          Icons.sports_cricket_rounded,
                          size: 19.sp,
                          color: AppTheme.primaryOrange,
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tournament Details',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w800,
                                color: th.textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Text(
                              '${t.format.toUpperCase()} • $matchTypeLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w600,
                                color: th.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: 11.w, vertical: 5.h),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(100.r),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.40),
                          ),
                        ),
                        child: Text(
                          t.effectiveStatus.toUpperCase(),
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 10.5.sp,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16.h),

                  _buildTwoColumnRow(
                    left: _buildGridDetailItem(
                      Icons.admin_panel_settings_rounded,
                      'Organizer',
                      t.organizerName.isNotEmpty ? t.organizerName : 'Unknown',
                      isOrganizer: true,
                      organizerId: t.organizerId,
                    ),
                    right: _buildGridDetailItem(
                      Icons.account_tree_rounded,
                      'Format',
                      t.format.toUpperCase(),
                    ),
                  ),
                  SizedBox(height: 10.h),

                  _buildTwoColumnRow(
                    left: _buildGridDetailItem(
                      Icons.timer_rounded,
                      'Match Type',
                      matchTypeLabel,
                    ),
                    right: _buildGridDetailItem(
                      Icons.sports_baseball_rounded,
                      'Ball Type',
                      isLeather ? 'LEATHER' : 'TENNIS',
                      accentColor: isLeather
                          ? const Color(0xFFE53935)
                          : const Color(0xFF00C853),
                    ),
                  ),
                  SizedBox(height: 10.h),

                  Consumer<AuthProvider>(
                    builder: (context, auth, _) {
                      final uid = auth.user?.uid;
                      final canEditDates = uid == t.organizerId || t.adminIds.contains(uid);
                      return InkWell(
                        borderRadius: BorderRadius.circular(14.r),
                        onTap: canEditDates ? _showEditTournamentDialog : null,
                        child: _buildTwoColumnRow(
                          left: _buildGridDetailItem(
                            Icons.calendar_today_rounded,
                            canEditDates ? 'Start Date (Edit)' : 'Start Date',
                            _formatDate(t.startDate),
                          ),
                          right: _buildGridDetailItem(
                            Icons.event_available_rounded,
                            canEditDates ? 'End Date (Edit)' : 'End Date',
                            _formatDate(t.endDate),
                          ),
                        ),
                      );
                    },
                  ),
                  SizedBox(height: 10.h),

                  _buildTwoColumnRow(
                    left: _buildGridDetailItem(
                      Icons.groups_rounded,
                      'Teams',
                      '${t.registeredTeamIds.length} / ${t.maxTeams} Joined',
                    ),
                    right: _buildGridDetailItem(
                      Icons.category_rounded,
                      'Category',
                      _getCategoryDisplayName(t.category),
                    ),
                  ),

                  if (t.powerPlayOvers > 0 && t.matchFormat != 'Test') ...[
                    SizedBox(height: 12.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                          horizontal: 12.w, vertical: 9.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange
                            .withValues(alpha: th.isDark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: AppTheme.primaryOrange.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.flash_on_rounded,
                            size: 16.sp,
                            color: AppTheme.primaryOrange,
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              'Power Play: First ${t.powerPlayOvers} Overs (Max 2 outside circle)',
                              style: TextStyle(
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 16.h),

          // ======== Prize & Entry Card ========
          Container(
            decoration: BoxDecoration(
              color: th.cardBg,
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: th.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: th.isDark
                      ? Colors.black.withValues(alpha: 0.28)
                      : Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.all(16.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36.w,
                        height: 36.w,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFB300).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(11.r),
                        ),
                        child: Icon(
                          Icons.emoji_events_rounded,
                          size: 19.sp,
                          color: const Color(0xFFFFA000),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Text(
                        'Prize & Entry',
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 14.h),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMoneyCard(
                          th,
                          label: 'ENTRY FEE',
                          value: t.entryFee <= 0
                              ? 'FREE'
                              : '₹${t.entryFee.toStringAsFixed(0)}',
                          icon: Icons.payments_rounded,
                          accent: AppTheme.primaryOrange,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: _buildMoneyCard(
                          th,
                          label: 'PRIZE POOL',
                          value: '₹${t.prizePool.toStringAsFixed(0)}',
                          icon: Icons.emoji_events_rounded,
                          accent: const Color(0xFFFFA000),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (t.description.isNotEmpty) ...[
            SizedBox(height: 16.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: th.cardBg,
                borderRadius: BorderRadius.circular(20.r),
                border: Border.all(
                  color: th.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
                boxShadow: [
                  BoxShadow(
                    color: th.isDark
                        ? Colors.black.withValues(alpha: 0.25)
                        : Colors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.notes_rounded,
                        size: 18.sp,
                        color: AppTheme.primaryOrange,
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        'About Tournament',
                        style: TextStyle(
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 10.h),
                  Text(
                    t.description,
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      height: 1.5,
                      color: th.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMoneyCard(
    ThemeHelper th, {
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: th.isDark ? 0.18 : 0.12),
            accent.withValues(alpha: th.isDark ? 0.06 : 0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Icon(icon, size: 15.sp, color: accent),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: th.textSecondary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 21.sp,
              fontWeight: FontWeight.w900,
              color: accent,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }

  /// Two-column row helper for the tournament details grid
  Widget _buildTwoColumnRow({required Widget left, required Widget right}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        SizedBox(width: 10.w),
        Expanded(child: right),
      ],
    );
  }

  /// Single Bento grid detail tile: icon badge + uppercase micro-label + bold value
  Widget _buildGridDetailItem(
    IconData icon,
    String label,
    String value, {
    bool isOrganizer = false,
    String? organizerId,
    Color? accentColor,
  }) {
    final th = ThemeHelper.of(context);
    final accent = accentColor ?? AppTheme.primaryOrange;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: th.isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8F9FC),
        borderRadius: BorderRadius.circular(13.r),
        border: Border.all(
          color: th.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32.w,
            height: 32.w,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9.r),
            ),
            child: Icon(icon, size: 16.sp, color: accent),
          ),
          SizedBox(width: 9.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5.sp,
                    color: th.textSecondary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 2.h),
                isOrganizer
                    ? GestureDetector(
                        onTap: () =>
                            _navigateToOrganizerProfile(organizerId ?? ''),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            ),
                            SizedBox(width: 2.w),
                            Icon(
                              Icons.arrow_outward_rounded,
                              size: 12.sp,
                              color: AppTheme.primaryOrange,
                            ),
                          ],
                        ),
                      )
                    : Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.w800,
                          color: th.textPrimary,
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats(TournamentModel t, int completedCount) {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Teams',
            '${t.registeredTeamIds.length}/${t.maxTeams}',
            Icons.groups_rounded,
            const Color(0xFF3B82F6),
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: _buildStatCard(
            'Fixtures',
            '${t.fixtures.length}',
            Icons.sports_cricket_rounded,
            AppTheme.primaryOrange,
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: _buildStatCard(
            'Done',
            '$completedCount',
            Icons.verified_rounded,
            const Color(0xFF00C853),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
      String label, String value, IconData icon, Color accent) {
    final th = ThemeHelper.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: th.isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: th.isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(8.w),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: accent, size: 20.sp),
          ),
          SizedBox(height: 8.h),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 19.sp,
              fontWeight: FontWeight.w900,
              color: th.textPrimary,
            ),
          ),
          SizedBox(height: 2.h),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: th.textSecondary,
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToCreateMatch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateMatchScreen(
          tournament: _tournament,
          tournamentTeams: _teamsMap.values.toList(),
        ),
      ),
    ).then((_) => _runMigrationAndReload());
  }

  // ==================== FIXTURES TAB ====================
  Widget _buildFixturesTab() {
    final fixtures = _tournament.fixtures;

    if (fixtures.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sports_cricket, size: 64.sp, color: ThemeHelper.of(context).textSecondary),
            SizedBox(height: 16.h),
            Text(
              'No Fixtures Yet',
              style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold, color: ThemeHelper.of(context).textSecondary),
            ),
            SizedBox(height: 8.h),
            Text(
              'Generate fixtures to start the tournament',
                style: TextStyle(color: ThemeHelper.of(context).textSecondary),
            ),
            SizedBox(height: 24.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_tournament.registeredTeamIds.length >= 2)
                  ElevatedButton.icon(
                    onPressed: _showGenerateFlowchartSheet,
                    icon: const Icon(Icons.account_tree_rounded),
                    label: const Text('Generate Flowchart'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                    ),
                  ),
                SizedBox(width: 12.w),
                 Consumer<AuthProvider>(
                  builder: (context, auth, _) {
                    final userId = auth.user?.uid;
                    final canManage = userId == _tournament.organizerId || _tournament.adminIds.contains(userId);
                     if (!canManage) return SizedBox.shrink();
                     return OutlinedButton.icon(
                      onPressed: _navigateToCreateMatch,
                      icon: Icon(Icons.add),
                      label: const Text('Create Match'),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 12.h),
                      ),
                    );
                  }
                 )
              ],
            ),
            if (_tournament.registeredTeamIds.length < 2)
              Container(
                padding: EdgeInsets.all(16.w),
                margin: EdgeInsets.symmetric(horizontal: 32.w),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(color: Colors.amber.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: Colors.amber),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Text(
                        'Add at least 2 teams to generate fixtures',
                        style: TextStyle(color: Colors.amber[800]),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return StreamBuilder<List<MatchModel>>(
      stream: FirebaseDataService.instance.streamTournamentMatches(_tournament.id),
      builder: (context, snapshot) {
        final matches = snapshot.data ?? [];
        final Map<String, MatchModel> matchById = {
          for (var m in matches) m.id: m,
        };

        // Resolve completed winners / group & league qualifiers live for both List and Flowchart
        final resolvedFixtures =
            TournamentFixtureEngine.resolveKnockoutProgression(
          fixtures,
          liveMatchesById: matchById,
          pointsTable: _tournament.pointsTable,
        );

        // Group fixtures by round
        final Map<String, List<TournamentFixture>> fixturesByRound = {};
        for (final fixture in resolvedFixtures) {
          final round = fixture.groupName ?? fixture.round;
          fixturesByRound.putIfAbsent(round, () => []).add(fixture);
        }

        final authUserId = Provider.of<AuthProvider>(context, listen: false).user?.uid;
        final canManageFlow = authUserId == _tournament.organizerId ||
            _tournament.adminIds.contains(authUserId);

        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 6.h),
              child: Row(
                children: [
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.view_agenda_rounded, size: 16),
                        label: Text('List'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.account_tree_rounded, size: 16),
                        label: Text('Flowchart'),
                      ),
                    ],
                    selected: {_showFixturesFlowchart},
                    onSelectionChanged: (sel) {
                      setState(() => _showFixturesFlowchart = sel.first);
                    },
                  ),
                  const Spacer(),
                  if (canManageFlow && _tournament.registeredTeamIds.length >= 2)
                    TextButton.icon(
                      onPressed: _showGenerateFlowchartSheet,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Redraw'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _showFixturesFlowchart
                  ? TournamentFlowchartView(
                      tournamentName: _tournament.name,
                      format: _tournament.format,
                      teamsCount: _tournament.registeredTeamIds.length,
                      fixtures: fixtures,
                      matchesById: matchById,
                      pointsTable: _tournament.pointsTable,
                      canManage: canManageFlow,
                      onFixtureTap: (fixture, match) =>
                          _onFixtureTap(fixture, match: match),
                      onRegenerateTap: _showGenerateFlowchartSheet,
                    )
                  : Stack(
          children: [
            ListView.builder(
              padding: EdgeInsets.all(16.w),
              itemCount: fixturesByRound.length + 1, // +1 for padding at bottom
              itemBuilder: (context, index) {
                if (index == fixturesByRound.length) {
                  return SizedBox(height: 80.h); // Spacer for FAB
                }
                final round = fixturesByRound.keys.elementAt(index);
                final roundFixtures = fixturesByRound[round]!;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.5.h),
                      margin: EdgeInsets.only(bottom: 10.h, top: index == 0 ? 0 : 6.h),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20.r),
                        border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sports_cricket, size: 13.sp, color: AppTheme.primaryOrange),
                          SizedBox(width: 5.w),
                          Text(
                            round,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.sp,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                          SizedBox(width: 6.w),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.h),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange,
                              borderRadius: BorderRadius.circular(10.r),
                            ),
                            child: Text(
                              '${roundFixtures.length}',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...roundFixtures.map((fixture) {
                      MatchModel? match;
                      if (fixture.matchId != null && fixture.matchId!.isNotEmpty) {
                        match = matchById[fixture.matchId!];
                      }
                      if (match == null) {
                        for (final m in matches) {
                          if ((m.team1Id == fixture.team1Id && m.team2Id == fixture.team2Id) ||
                              (m.team1Id == fixture.team2Id && m.team2Id == fixture.team1Id)) {
                            match = m;
                            break;
                          }
                        }
                      }
                      return _buildFixtureCard(fixture, match: match);
                    }),
                    SizedBox(height: 10.h),
                  ],
                );
              },
            ),
            Positioned(
              bottom: 16.h,
              right: 16.w,
              child: Consumer<AuthProvider>(
                builder: (context, auth, _) {
                  final userId = auth.user?.uid;
                  final canManage = userId == _tournament.organizerId || _tournament.adminIds.contains(userId);
                  if (!canManage) return const SizedBox.shrink();
                  
                  return FloatingActionButton.extended(
                    onPressed: _navigateToCreateMatch,
                    icon: Icon(Icons.add, color: ThemeHelper.of(context).cardBg),
                    label: Text('Create Match', style: TextStyle(color: ThemeHelper.of(context).cardBg)),
                    backgroundColor: AppTheme.primaryOrange,
                  );
                },
              ),
            ),
          ],
        ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFixtureCard(TournamentFixture fixture, {MatchModel? match}) {
    if (match != null) {
      return _buildFixtureCardContent(fixture, match: match);
    }

    if (fixture.matchId != null && fixture.matchId!.isNotEmpty) {
      final status = fixture.status.toLowerCase();
      if (status == 'completed' || status == 'finished') {
        final cachedFuture = _fixtureMatchFutures.putIfAbsent(
          fixture.matchId!,
          () => FirebaseDataService.instance.getMatchByIdCached(fixture.matchId!),
        );
        return FutureBuilder<MatchModel?>(
          future: cachedFuture,
          builder: (context, snapshot) {
            return _buildFixtureCardContent(fixture, match: snapshot.data);
          },
        );
      }
      return StreamBuilder<MatchModel?>(
        stream: FirebaseDataService.instance.streamMatchForViewer(fixture.matchId!),
        builder: (context, snapshot) {
          return _buildFixtureCardContent(fixture, match: snapshot.data);
        },
      );
    }

    return _buildFixtureCardContent(fixture, match: null);
  }

  Widget _buildFixtureCardContent(TournamentFixture fixture, {MatchModel? match}) {
    final th = ThemeHelper.of(context);
    final isMatchLive = match != null && match.status.toLowerCase() == 'live';
    final isMatchCompleted = match != null &&
        (match.status.toLowerCase() == 'completed' || match.status.toLowerCase() == 'finished');
    final isFixtureLive = fixture.status.toLowerCase() == 'live';
    final isFixtureCompleted = fixture.status.toLowerCase() == 'completed';

    final isLive = isMatchLive || isFixtureLive;
    final isCompleted = isMatchCompleted || isFixtureCompleted;
    final isScheduled = !isLive &&
        !isCompleted &&
        (fixture.status.toLowerCase() == 'scheduled' || match?.status.toLowerCase() == 'scheduled');

    Color statusColor;
    Color statusBgColor;
    String statusText;
    IconData statusIcon;

    if (isLive) {
      statusColor = const Color(0xFF2E7D32);
      statusBgColor = const Color(0xFF2E7D32).withOpacity(0.12);
      statusText = 'LIVE';
      statusIcon = Icons.fiber_manual_record;
    } else if (isCompleted) {
      statusColor = Colors.grey[700]!;
      statusBgColor = Colors.grey.withOpacity(0.12);
      statusText = 'COMPLETED';
      statusIcon = Icons.check_circle_outline_rounded;
    } else if (isScheduled) {
      statusColor = const Color(0xFF0288D1);
      statusBgColor = const Color(0xFF0288D1).withOpacity(0.12);
      statusText = 'SCHEDULED';
      statusIcon = Icons.calendar_month_rounded;
    } else {
      statusColor = Colors.orange[800]!;
      statusBgColor = Colors.orange.withOpacity(0.12);
      statusText = 'PENDING';
      statusIcon = Icons.schedule_rounded;
    }

    final team1 = _teamsMap[fixture.team1Id];
    final team2 = _teamsMap[fixture.team2Id];

    // Determine winner
    String? effectiveWinnerId = fixture.winnerId;
    if (isCompleted && match != null) {
      if (match.winnerTeamId != null && match.winnerTeamId!.isNotEmpty) {
        effectiveWinnerId = match.winnerTeamId;
      } else if (match.winnerTeam != null && match.winnerTeam!.isNotEmpty) {
        if (match.winnerTeam == fixture.team1Name || match.winnerTeam == match.team1Name) {
          effectiveWinnerId = fixture.team1Id;
        } else if (match.winnerTeam == fixture.team2Name || match.winnerTeam == match.team2Name) {
          effectiveWinnerId = fixture.team2Id;
        }
      }
    }
    final bool isTeam1Winner = isCompleted && effectiveWinnerId != null && effectiveWinnerId == fixture.team1Id;
    final bool isTeam2Winner = isCompleted && effectiveWinnerId != null && effectiveWinnerId == fixture.team2Id;

    // Check if match teams are reversed
    final bool isMatchReversed =
        match != null && match.team1Id == fixture.team2Id && match.team2Id == fixture.team1Id;
    final TeamScore? team1MatchScore =
        match == null ? null : (isMatchReversed ? match.team2Score : match.team1Score);
    final TeamScore? team2MatchScore =
        match == null ? null : (isMatchReversed ? match.team1Score : match.team2Score);

    // Determine currently batting team
    bool isTeam1Batting = false;
    bool isTeam2Batting = false;
    if (isLive && match != null) {
      final currentBatting = match.currentBattingTeam.toLowerCase().trim();
      final currentBattingId = (currentBatting == 'team1'
          ? match.team1Id
          : (currentBatting == 'team2' ? match.team2Id : match.currentBattingTeam));

      if (currentBattingId == fixture.team1Id) {
        isTeam1Batting = true;
      } else if (currentBattingId == fixture.team2Id) {
        isTeam2Batting = true;
      } else if (currentBatting.contains(fixture.team1Name.toLowerCase())) {
        isTeam1Batting = true;
      } else if (currentBatting.contains(fixture.team2Name.toLowerCase())) {
        isTeam2Batting = true;
      }
    }

    final oversCount = match?.oversPerSide ?? (fixture.overs ?? _tournament.overs);
    final roundName = fixture.round.isNotEmpty ? fixture.round : 'Fixture';

    String? scheduledStr;
    if (fixture.scheduledDate != null) {
      scheduledStr = DateFormat('d MMM').format(fixture.scheduledDate!);
      if (fixture.scheduledTime != null) {
        final hour = fixture.scheduledTime!.hourOfPeriod == 0 ? 12 : fixture.scheduledTime!.hourOfPeriod;
        final minute = fixture.scheduledTime!.minute.toString().padLeft(2, '0');
        final period = fixture.scheduledTime!.period == DayPeriod.am ? 'AM' : 'PM';
        scheduledStr += ' • $hour:$minute $period';
      }
    }

    final venue = fixture.venue?.trim().isNotEmpty == true
        ? fixture.venue!.trim()
        : (_tournament.location.trim().isNotEmpty ? _tournament.location.trim() : null);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProvider.user?.uid;
    final canManage = userId == _tournament.organizerId || _tournament.adminIds.contains(userId);

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: isLive
              ? const Color(0xFF2E7D32).withOpacity(0.5)
              : (th.isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.06)),
          width: isLive ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: th.isDark ? Colors.black.withOpacity(0.3) : Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _onFixtureTap(fixture, match: match),
          borderRadius: BorderRadius.circular(16.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header Row (Status Pill + Round / Format Badges)
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(100.r),
                        border: Border.all(color: statusColor.withOpacity(0.3), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 6.w,
                              height: 6.h,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 4.w),
                          ] else ...[
                            Icon(statusIcon, size: 10.sp, color: statusColor),
                            SizedBox(width: 3.w),
                          ],
                          Text(
                            statusText,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 9.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    Flexible(
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.5.h),
                        decoration: BoxDecoration(
                          color: th.dividerColor.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(100.r),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            (match?.matchFormat == 'Test' || _tournament.matchFormat == 'Test')
                                ? (match != null && isLive
                                    ? '$roundName • ${TestMatchEngine.daySessionLabel(match)}'
                                    : '$roundName • ${match?.matchDurationDays ?? 5}d Test')
                                : (oversCount > 0 ? '$roundName • ${oversCount} Ov' : roundName),
                            style: TextStyle(
                              fontSize: 9.5.sp,
                              fontWeight: FontWeight.w600,
                              color: th.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 6.h),

                // 2. Teams Container
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    color: th.dividerColor.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Column(
                    children: [
                      // Team 1 Row
                      _buildFixtureTeamRow(
                        context,
                        th,
                        teamId: fixture.team1Id,
                        teamName: fixture.team1Name,
                        teamModel: team1,
                        match: match,
                        teamKey: 'team1',
                        teamScore: team1MatchScore,
                        staticScore: fixture.team1Score,
                        isBatting: isTeam1Batting,
                        isWinner: isTeam1Winner,
                        isUpcoming: !isLive && !isCompleted,
                        matchInnings: match?.currentInnings,
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 4.h),
                        child: Divider(
                          height: 1,
                          thickness: 0.8,
                          color: th.dividerColor.withOpacity(0.5),
                        ),
                      ),
                      // Team 2 Row
                      _buildFixtureTeamRow(
                        context,
                        th,
                        teamId: fixture.team2Id,
                        teamName: fixture.team2Name,
                        teamModel: team2,
                        match: match,
                        teamKey: 'team2',
                        teamScore: team2MatchScore,
                        staticScore: fixture.team2Score,
                        isBatting: isTeam2Batting,
                        isWinner: isTeam2Winner,
                        isUpcoming: !isLive && !isCompleted,
                        matchInnings: match?.currentInnings,
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 5.h),

                // 3. Equation / Result Banner Strip
                _buildFixtureEquationStrip(
                  match,
                  fixture,
                  isLive,
                  !isLive && !isCompleted,
                  isCompleted,
                ),

                SizedBox(height: 5.h),

                // 4. Downside: Tournament Name (prominent and fully visible)
                Row(
                  children: [
                    Icon(Icons.emoji_events, size: 12.sp, color: Colors.amber[700]),
                    SizedBox(width: 4.w),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_tournament.name} • $roundName',
                          style: TextStyle(
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w700,
                            color: th.isDark ? Colors.amber[300] : const Color(0xFFD97706),
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 4.h),

                // 5. Footer (Venue, Date/Time, Manage Action)
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (venue != null) ...[
                            Icon(Icons.location_on_outlined, size: 12.sp, color: th.textSecondary),
                            SizedBox(width: 3.w),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  venue,
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: th.textSecondary,
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                            if (scheduledStr != null) ...[
                              SizedBox(width: 4.w),
                              Text('•', style: TextStyle(fontSize: 10.sp, color: th.textSecondary)),
                              SizedBox(width: 4.w),
                            ],
                          ],
                          if (scheduledStr != null) ...[
                            Icon(Icons.calendar_today_outlined, size: 11.sp, color: th.textSecondary),
                            SizedBox(width: 3.w),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  scheduledStr,
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: th.textSecondary,
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isLive
                              ? (canManage ? 'Resume' : 'Live')
                              : (isCompleted ? 'Scorecard' : (canManage ? 'Start' : 'View')),
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                        SizedBox(width: 2.w),
                        Icon(Icons.arrow_forward_rounded, size: 12.sp, color: AppTheme.primaryOrange),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFixtureEquationStrip(
    MatchModel? match,
    TournamentFixture fixture,
    bool isLive,
    bool isUpcoming,
    bool isCompleted,
  ) {
    String message = '';
    IconData icon = Icons.info_outline;
    Color color = AppTheme.primaryOrange;
    Color bgColor = AppTheme.primaryOrange.withOpacity(0.08);
    Color borderColor = AppTheme.primaryOrange.withOpacity(0.25);

    if (isLive) {
      color = const Color(0xFF2E7D32);
      bgColor = const Color(0xFF2E7D32).withOpacity(0.08);
      borderColor = const Color(0xFF2E7D32).withOpacity(0.25);
      icon = Icons.flash_on_rounded;

      if (match != null) {
        if (match.matchFormat == 'Test') {
          message = TestMatchEngine.computeSituation(match).headline;
        } else if (match.currentInnings == 2 && match.target != null && match.target! > 0) {
          final runsReq = match.runsRequired;
          final ballsRem = match.ballsRemaining;
          if (runsReq <= 0) {
            message = 'Scores level! Need 1 run to win';
          } else if (ballsRem > 0) {
            message = 'Need $runsReq off $ballsRem balls (Target: ${match.target})';
          } else {
            message = 'Target: ${match.target} • Match in balance';
          }
        } else if (match.currentRunRate > 0) {
          message = 'CRR: ${match.currentRunRate.toStringAsFixed(2)} • 1st Innings in progress';
        } else {
          message = 'Match in progress • Live';
        }
      } else {
        message = 'Match in progress • Tap to view live scorecard';
      }
    } else if (isCompleted) {
      color = const Color(0xFF2E7D32);
      bgColor = Colors.green.withOpacity(0.08);
      borderColor = Colors.green.withOpacity(0.25);
      icon = Icons.emoji_events;

      if (match != null) {
        if (match.matchFormat == 'Test') {
          message = TestMatchEngine.formatMatchResult(match);
        } else {
          final winner = match.winnerTeam;
          final margin = match.winningMargin;
          if (winner == 'Match Tied') {
            message = 'Match Tied';
          } else if (winner != null && winner.isNotEmpty) {
            message = margin.isNotEmpty ? '$winner won by $margin' : '$winner won';
          } else if (match.result != null && match.result!.winner.isNotEmpty) {
            message = match.result!.margin.isNotEmpty
                ? '${match.result!.winner} won by ${match.result!.margin}'
                : '${match.result!.winner} won';
          } else {
            message = 'Match Completed';
          }
        }
      } else if (fixture.winnerId != null && fixture.winnerId!.isNotEmpty) {
        final winnerName = fixture.winnerId == fixture.team1Id ? fixture.team1Name : fixture.team2Name;
        message = '$winnerName Won';
      } else {
        message = 'Match Completed';
      }
    } else {
      // Scheduled / Pending
      color = const Color(0xFF0288D1);
      bgColor = const Color(0xFF0288D1).withOpacity(0.08);
      borderColor = const Color(0xFF0288D1).withOpacity(0.25);
      icon = Icons.calendar_month_rounded;
      if (fixture.scheduledDate != null) {
        String dateStr = DateFormat('EEE, d MMM').format(fixture.scheduledDate!);
        if (fixture.scheduledTime != null) {
          final hour = fixture.scheduledTime!.hourOfPeriod == 0 ? 12 : fixture.scheduledTime!.hourOfPeriod;
          final minute = fixture.scheduledTime!.minute.toString().padLeft(2, '0');
          final period = fixture.scheduledTime!.period == DayPeriod.am ? 'AM' : 'PM';
          dateStr += ' at $hour:$minute $period';
        }
        message = 'Scheduled • $dateStr';
      } else {
        message = 'Fixture scheduled • Yet to start';
      }
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.5.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.r),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 12.sp, color: color),
          SizedBox(width: 4.w),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 10.5.sp,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFixtureTeamRow(
    BuildContext context,
    ThemeHelper th, {
    required String teamId,
    required String teamName,
    TeamModel? teamModel,
    MatchModel? match,
    String? teamKey,
    TeamScore? teamScore,
    String? staticScore,
    required bool isBatting,
    required bool isWinner,
    required bool isUpcoming,
    int? matchInnings,
  }) {
    Widget buildScoreWidget() {
      if (match != null && match.matchFormat == 'Test' && teamKey != null) {
        final teamInns = TestMatchEngine.resolveInnings(match)
            .where((i) => i.teamKey == teamKey)
            .toList();
        if (teamInns.isEmpty && !isBatting) {
          return isUpcoming
              ? Text('-', style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: th.textSecondary))
              : Text('Yet to bat', style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w600, fontStyle: FontStyle.italic, color: th.textSecondary.withOpacity(0.8)));
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              TestMatchEngine.groupedTeamScoreDisplay(match, teamKey),
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w800,
                color: isWinner ? (th.isDark ? Colors.amberAccent : AppTheme.primaryOrange) : (isBatting ? AppTheme.primaryOrange : th.textPrimary),
              ),
            ),
            if (isBatting && teamScore != null) ...[
              SizedBox(width: 3.w),
              Text('(${teamScore.oversDisplay})', style: TextStyle(fontSize: 10.sp, fontWeight: FontWeight.w500, color: th.textSecondary)),
            ],
          ],
        );
      }
      // 1. Live/streamed Match score
      if (teamScore != null) {
        final hasBatted = teamScore.runs > 0 || teamScore.wickets > 0 || teamScore.overs > 0;
        if (!hasBatted && !isBatting) {
          if (isUpcoming) {
            return Text(
              '-',
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: th.textSecondary,
              ),
            );
          }
          return Text(
            'Yet to bat',
            style: TextStyle(
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
              fontStyle: FontStyle.italic,
              color: th.textSecondary.withOpacity(0.8),
            ),
          );
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '${teamScore.runs}/${teamScore.wickets}',
              style: TextStyle(
                fontSize: 13.5.sp,
                fontWeight: FontWeight.w800,
                color: isWinner
                    ? (th.isDark ? Colors.amberAccent : AppTheme.primaryOrange)
                    : (isBatting ? AppTheme.primaryOrange : th.textPrimary),
              ),
            ),
            SizedBox(width: 3.w),
            Text(
              '(${teamScore.overs})',
              style: TextStyle(
                fontSize: 10.sp,
                fontWeight: FontWeight.w500,
                color: th.textSecondary,
              ),
            ),
          ],
        );
      }

      // 2. Static score string on fixture (e.g. "145/6 (18.2)")
      if (staticScore != null && staticScore.trim().isNotEmpty) {
        final trimmed = staticScore.trim();
        if (trimmed.contains('(') && trimmed.contains(')')) {
          final parts = trimmed.split('(');
          final scorePart = parts[0].trim();
          final oversPart = '(${parts[1].trim()}';
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                scorePart,
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w800,
                  color: isWinner
                      ? (th.isDark ? Colors.amberAccent : AppTheme.primaryOrange)
                      : th.textPrimary,
                ),
              ),
              SizedBox(width: 3.w),
              Text(
                oversPart,
                style: TextStyle(
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w500,
                  color: th.textSecondary,
                ),
              ),
            ],
          );
        }
        return Text(
          trimmed,
          style: TextStyle(
            fontSize: 13.5.sp,
            fontWeight: FontWeight.w800,
            color: isWinner
                ? (th.isDark ? Colors.amberAccent : AppTheme.primaryOrange)
                : th.textPrimary,
          ),
        );
      }

      // 3. Upcoming
      if (isUpcoming) {
        return Text(
          '-',
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: th.textSecondary,
          ),
        );
      }

      return const SizedBox.shrink();
    }

    return Row(
      children: [
        // Team Logo
        TeamLogoWidget(
          teamName: teamName,
          logoUrl: teamModel?.logoUrl,
          size: 26.sp,
        ),
        SizedBox(width: 8.w),

        // Team Name & Badges
        Expanded(
          child: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      teamName.isNotEmpty ? teamName : 'TBD',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: isWinner || isBatting ? FontWeight.w800 : FontWeight.w600,
                        color: isWinner
                            ? (th.isDark ? Colors.amberAccent : AppTheme.primaryOrange)
                            : (isBatting ? AppTheme.primaryOrange : th.textPrimary),
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
                if (isWinner) ...[
                  SizedBox(width: 4.w),
                  Icon(Icons.emoji_events, size: 12.sp, color: Colors.amber),
                ],
                if (isBatting) ...[
                  SizedBox(width: 5.w),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryOrange.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(4.r),
                      border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.3), width: 0.7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.sports_cricket, size: 9.sp, color: AppTheme.primaryOrange),
                        SizedBox(width: 2.5.w),
                        Text(
                          'Batting',
                          style: TextStyle(
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
        ),
        SizedBox(width: 6.w),

        // Score Display
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: buildScoreWidget(),
        ),
      ],
    );
  }

  void _onFixtureTap(TournamentFixture fixture, {MatchModel? match}) {
    final effectiveMatchId = match?.id ?? fixture.matchId;
    final isLive = (match != null && match.status.toLowerCase() == 'live') || fixture.status.toLowerCase() == 'live';
    final isCompleted = (match != null &&
            (match.status.toLowerCase() == 'completed' || match.status.toLowerCase() == 'finished')) ||
        fixture.status.toLowerCase() == 'completed';

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProvider.user?.uid;
    
    // Check if user is organizer or co-admin
    final isOrganizer = userId == _tournament.organizerId;
    final isAdmin = _tournament.adminIds.contains(userId);
    debugPrint('Admin Access Check: UserID=$userId, OrganizerID=${_tournament.organizerId}, IsAdmin=$isAdmin');
    final canManageMatches = isOrganizer || isAdmin;

    if (fixture.id.startsWith('__preview_')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            canManageMatches
                ? 'Projected playoff match — tap Redraw to save full playoff tree'
                : 'Playoff round will unlock after stage matches complete',
          ),
        ),
      );
      return;
    }

    if (!canManageMatches) {
      // For non-admins, just view match details if available
      if (effectiveMatchId != null && effectiveMatchId.isNotEmpty && (isLive || isCompleted)) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => MatchDetailScreen(matchId: effectiveMatchId)),
        );
      }
      return;
    }

    // Admin Actions
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(16.w),
                child: Text(
                  '${fixture.team1Name} vs ${fixture.team2Name}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.sp),
                ),
              ),
          const Divider(),
          if (!isCompleted)
             ListTile(
              leading: const Icon(Icons.play_arrow, color: Colors.green),
              title: Text(isLive ? 'Resume Match' : 'Start Match'),
              onTap: () {
                Navigator.pop(context);
                if (fixture.team1Id == 'TBD' || fixture.team2Id == 'TBD') {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text('Waiting for earlier match winner to advance to this slot'),
                    ),
                  );
                  return;
                }
                _startOrResumeMatch(fixture, existingMatch: match);
              },
            ),
          if (effectiveMatchId != null && effectiveMatchId.isNotEmpty)
             ListTile(
              leading: const Icon(Icons.visibility, color: Colors.blue),
              title: const Text('View Scorecard'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MatchDetailScreen(matchId: effectiveMatchId)),
                );
              },
            ),
          if (!isLive && !isCompleted)
             ListTile(
               leading: const Icon(Icons.edit_calendar_rounded, color: Colors.orange),
               title: const Text('Edit Date & Schedule'),
               onTap: () {
                 Navigator.pop(context);
                 _showEditFixtureDialog(fixture);
               },
             ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('Delete Match', style: TextStyle(color: Colors.red)),
            onTap: () {
              Navigator.pop(context);
              _confirmDeleteFixture(fixture);
            },
          ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditFixtureDialog(TournamentFixture fixture) {
    DateTime? selectedDate = fixture.scheduledDate;
    TimeOfDay? selectedTime = fixture.scheduledTime;
    final venueController = TextEditingController(
      text: fixture.venue?.trim().isNotEmpty == true
          ? fixture.venue!.trim()
          : _tournament.location,
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final th = ThemeHelper.of(dialogCtx);
          return AlertDialog(
            title: Text(
              'Edit Match Schedule',
              style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fixture.team1Name} vs ${fixture.team2Name}',
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w700,
                      color: th.textPrimary,
                    ),
                  ),
                  Text(
                    fixture.round,
                    style: TextStyle(fontSize: 11.5.sp, color: AppTheme.primaryOrange),
                  ),
                  SizedBox(height: 14.h),
                  InkWell(
                    borderRadius: BorderRadius.circular(10.r),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: dialogCtx,
                        initialDate: selectedDate ?? _tournament.startDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Match Date',
                        prefixIcon: const Icon(Icons.calendar_today, color: AppTheme.primaryOrange),
                        suffixIcon: selectedDate != null
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setDialogState(() => selectedDate = null),
                              )
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      child: Text(
                        selectedDate != null
                            ? DateFormat('EEE, dd MMM yyyy').format(selectedDate!)
                            : 'Select match date',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: selectedDate != null ? th.textPrimary : th.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  InkWell(
                    borderRadius: BorderRadius.circular(10.r),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: dialogCtx,
                        initialTime: selectedTime ?? const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedTime = picked);
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Match Time (Optional)',
                        prefixIcon: const Icon(Icons.access_time, color: AppTheme.primaryOrange),
                        suffixIcon: selectedTime != null
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setDialogState(() => selectedTime = null),
                              )
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      child: Text(
                        selectedTime != null
                            ? selectedTime!.format(dialogCtx)
                            : 'Select match time',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: selectedTime != null ? th.textPrimary : th.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: venueController,
                    decoration: const InputDecoration(
                      labelText: 'Venue / Ground',
                      prefixIcon: Icon(Icons.location_on, color: AppTheme.primaryOrange),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(dialogCtx);
                  final cleanVenue = venueController.text.trim();
                  final updatedFixture = TournamentFixture(
                    id: fixture.id,
                    matchId: fixture.matchId,
                    team1Id: fixture.team1Id,
                    team1Name: fixture.team1Name,
                    team2Id: fixture.team2Id,
                    team2Name: fixture.team2Name,
                    round: fixture.round,
                    roundNumber: fixture.roundNumber,
                    groupName: fixture.groupName,
                    scheduledDate: selectedDate,
                    scheduledTime: selectedTime,
                    venue: cleanVenue.isEmpty ? null : cleanVenue,
                    status: fixture.status,
                    winnerId: fixture.winnerId,
                    overs: fixture.overs,
                    team1Score: fixture.team1Score,
                    team2Score: fixture.team2Score,
                  );

                  final updatedFixtures = _tournament.fixtures
                      .map((f) => f.id == fixture.id ? updatedFixture : f)
                      .toList();

                  try {
                    final ok = await FirebaseDataService.instance.updateTournament(
                      _tournament.id,
                      {'fixtures': updatedFixtures.map((f) => f.toMap()).toList()},
                    );
                    if (ok &&
                        fixture.matchId != null &&
                        fixture.matchId!.isNotEmpty) {
                      await FirebaseDataService.instance.updateMatch(
                        fixture.matchId!,
                        {
                          if (selectedDate != null)
                            'scheduledDate': selectedDate!.toIso8601String(),
                          if (cleanVenue.isNotEmpty) 'ground': cleanVenue,
                        },
                      );
                    }
                    if (!mounted) return;
                    if (ok) {
                      setState(() {
                        _tournament = _tournament.copyWith(fixtures: updatedFixtures);
                      });
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok
                            ? '✅ Match schedule updated'
                            : '❌ Failed to update match schedule'),
                        backgroundColor: ok ? Colors.green : Colors.red,
                      ),
                    );
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('❌ Error: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmDeleteFixture(TournamentFixture fixture) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Match'),
        content: Text(
          'Are you sure you want to delete the match "${fixture.team1Name} vs ${fixture.team2Name}"?\n\nThis action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _deleteFixture(fixture);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteFixture(TournamentFixture fixture) async {
    try {
      final success = await FirebaseDataService.instance.deleteFixtureFromTournament(
        _tournament.id,
        fixture.id,
        matchId: fixture.matchId,
      );

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Match deleted successfully'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Failed to delete match'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _startOrResumeMatch(TournamentFixture fixture, {MatchModel? existingMatch}) async {
    final effectiveMatchId = existingMatch?.id ?? fixture.matchId;
    // If already started, go to live scoring
    if (effectiveMatchId != null && effectiveMatchId.isNotEmpty) {
       Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LiveScoringScreen(matchId: effectiveMatchId)),
      ).then((_) => setState(() {})); // Refresh on return
      return;
    }

    // Step 1: Match Configuration Dialog
    final matchConfig = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => MatchConfigDialog(
        team1Name: fixture.team1Name,
        team2Name: fixture.team2Name,
        defaultOvers: fixture.overs ?? _tournament.overs,
        defaultVenue: fixture.venue ?? _tournament.location,
        matchFormat: _tournament.matchFormat, // Pass format
      ),
    );

    if (matchConfig == null) return; // User cancelled

    final matchOvers = matchConfig['overs'] as int;
    final matchDurationDays = (matchConfig['matchDurationDays'] as int?) ?? 5;
    final reserveDays = (matchConfig['reserveDays'] as int?) ?? 0;
    final matchVenue = matchConfig['venue'] as String? ?? fixture.venue ?? _tournament.location;
    final matchLatitude = matchConfig['latitude'] as double?;
    final matchLongitude = matchConfig['longitude'] as double?;
    final needsUmpire = (matchConfig['needsUmpire'] as bool?) ?? false;
    final matchUmpires =
        (matchConfig['umpires'] as List<MatchUmpire>?) ?? const <MatchUmpire>[];

    // Step 2: Toss Selection
    final tossResult = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => TossSelectionDialog(
        team1Name: fixture.team1Name,
        team2Name: fixture.team2Name,
      ),
    );

    if (tossResult == null) return; // User cancelled

    final winnerIndex = tossResult['winnerIndex'] as int;
    final decision = tossResult['decision'] as String;
    
    // Determine Batting Team
    // If Team 1 won toss and chose bat -> Team 1 bats
    // If Team 1 won toss and chose field -> Team 2 bats
    // If Team 2 won toss and chose bat -> Team 2 bats
    // If Team 2 won toss and chose field -> Team 1 bats
    
    final tossWinnerId = winnerIndex == 0 ? fixture.team1Id : fixture.team2Id;
    
    String currentBattingTeam = 'team1';
    String bowlingTeam = 'team2';
    
    if (winnerIndex == 0) { // Team 1 won toss
      if (decision == 'bat') {
        currentBattingTeam = 'team1';
        bowlingTeam = 'team2';
      } else {
        currentBattingTeam = 'team2';
        bowlingTeam = 'team1';
      }
    } else { // Team 2 won toss
      if (decision == 'bat') {
        currentBattingTeam = 'team2';
        bowlingTeam = 'team1';
      } else {
        currentBattingTeam = 'team1';
        bowlingTeam = 'team2';
      }
    }

    // Combine scheduledDate + optional scheduledTime cleanly
    final DateTime effectiveScheduledDate = fixture.scheduledDate != null
        ? DateTime(
            fixture.scheduledDate!.year,
            fixture.scheduledDate!.month,
            fixture.scheduledDate!.day,
            fixture.scheduledTime?.hour ?? 0,
            fixture.scheduledTime?.minute ?? 0,
          )
        : DateTime.now();

    final currentUid =
        FirebaseAuth.instance.currentUser?.uid ?? _tournament.organizerId;

    // Create Match with configured overs and venue
    final match = MatchModel(
      id: '', 
      matchName: '${_tournament.name} - ${fixture.round}',
      tournamentId: _tournament.id,
      tournamentName: _tournament.name,
      team1Id: fixture.team1Id,
      team1Name: fixture.team1Name,
      team2Id: fixture.team2Id,
      team2Name: fixture.team2Name,
      ground: matchVenue,
      location: matchVenue,
      latitude: matchLatitude,
      longitude: matchLongitude,
      matchType: _tournament.ballType,
      oversPerSide: matchOvers,
      matchFormat: _tournament.matchFormat,
      matchDurationDays: _tournament.matchFormat == 'Test' ? matchDurationDays : 1,
      reserveDays: _tournament.matchFormat == 'Test' ? reserveDays : 0,
      testInnings: _tournament.matchFormat == 'Test'
          ? [
              TestInningsData(
                inningsNumber: 1,
                teamKey: currentBattingTeam,
                teamId: currentBattingTeam == 'team1' ? fixture.team1Id : fixture.team2Id,
                teamName: currentBattingTeam == 'team1' ? fixture.team1Name : fixture.team2Name,
                teamInningsNumber: 1,
              ),
            ]
          : const [],
      powerplayConfig: _tournament.matchFormat == 'Custom' && _tournament.powerPlayOvers > 0
          ? [
              PowerplayPhase(name: 'Powerplay', startOver: 1, endOver: _tournament.powerPlayOvers, maxFieldersOutside: 2),
              if (_tournament.powerPlayOvers < matchOvers)
                PowerplayPhase(name: 'Middle/Death Overs', startOver: _tournament.powerPlayOvers + 1, endOver: matchOvers, maxFieldersOutside: 5),
            ]
          : (MatchModel.getFormatDefaults(_tournament.matchFormat)['powerplay'] as List<PowerplayPhase>),
      status: 'live',
      currentInnings: 1,
      currentBattingTeam: currentBattingTeam,
      bowlingTeam: bowlingTeam,
      currentOver: 0,
      currentBall: 0,
      createdBy: currentUid,
      adminIds: {
        _tournament.organizerId,
        currentUid,
      }.where((id) => id.isNotEmpty).toList(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      scheduledDate: effectiveScheduledDate,
      team1Score: TeamScore(runs: 0, wickets: 0, overs: 0, batters: [], bowlers: []),
      team2Score: TeamScore(runs: 0, wickets: 0, overs: 0, batters: [], bowlers: []),
      ballByBall: [],
      tossWinnerId: tossWinnerId,
      tossDecision: decision,
      playerIds: [],
      needsUmpire: needsUmpire,
      umpires: matchUmpires,
    );

    // Show loading
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final createdMatch = await FirebaseDataService.instance.createMatch(match, currentUid);

    if (!mounted) return;
    Navigator.pop(context); // Hide loading

    if (createdMatch != null) {
      // Update Fixture in Tournament
      final updatedFixtures = _tournament.fixtures.map((f) {
        if (f.id == fixture.id) {
          return f.copyWith(
            matchId: createdMatch.id,
            status: 'live',
          );
        }
        return f;
      }).toList();
      
      // Prepare update data - also update status to 'ongoing' if tournament is still 'upcoming' or 'registration'
      final updateData = <String, dynamic>{
        'fixtures': updatedFixtures.map((e) => e.toMap()).toList(),
      };
      
      // Auto-update tournament status to ongoing when first match starts
      if (_tournament.status == 'upcoming' || _tournament.status == 'registration') {
        updateData['status'] = 'ongoing';
      }
      
      final success = await FirebaseDataService.instance.updateTournament(_tournament.id, updateData);

      if (success) {
        setState(() {
          _tournament = _tournament.copyWith(
            fixtures: updatedFixtures,
            status: (_tournament.status == 'upcoming' ||
                    _tournament.status == 'registration')
                ? 'ongoing'
                : _tournament.status,
          );
        });
        // Navigate to Live Scoring
        if (mounted) {
           Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => LiveScoringScreen(matchId: createdMatch.id)),
          ).then((_) {
             setState(() {}); 
          }); 
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update tournament fixtures')));
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to create match')));
    }
  }

  // ==================== TEAMS TAB ====================
  Widget _buildTeamsTab() {
    if (_isLoadingTeams) {
      return const Center(child: CircularProgressIndicator());
    }

    final th = ThemeHelper.of(context);
    final allRegisteredIds = _tournament.registeredTeamIds;

    if (allRegisteredIds.isEmpty) {
      return Stack(
        children: [
          _buildEmptyState(
            icon: Icons.groups_outlined,
            title: 'No Teams Registered',
            subtitle: 'Teams will appear here once registered to ${_tournament.name}',
          ),
          _buildAddTeamFAB(),
        ],
      );
    }

    // Filter teams by search query
    final filteredTeamIds = allRegisteredIds.where((teamId) {
      final team = _teamsMap[teamId];
      if (_teamsSearchQuery.trim().isEmpty) return true;
      final q = _teamsSearchQuery.toLowerCase().trim();
      final nameMatches = (team?.name ?? '').toLowerCase().contains(q);
      final captainMatches = (team?.captainName ?? '').toLowerCase().contains(q);
      return nameMatches || captainMatches;
    }).toList();

    // Map points table data by teamId for quick stats display
    final Map<String, TeamPoints> pointsMap = {
      for (var p in _tournament.pointsTable) p.teamId: p
    };

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 8.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Summary Card
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                      decoration: BoxDecoration(
                        color: th.cardBg,
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(
                          color: th.isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.06),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: th.isDark ? Colors.black.withOpacity(0.2) : Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: EdgeInsets.all(8.w),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryOrange.withOpacity(0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.groups_rounded, size: 20.sp, color: AppTheme.primaryOrange),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${allRegisteredIds.length}',
                                      style: TextStyle(
                                        fontSize: 16.sp,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryOrange,
                                      ),
                                    ),
                                    Text(
                                      ' / ${_tournament.maxTeams} Teams',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w700,
                                        color: th.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 2.h),
                                Text(
                                  _tournament.slotsAvailable > 0
                                      ? '${_tournament.slotsAvailable} spots remaining for registration'
                                      : 'Tournament capacity full',
                                  style: TextStyle(
                                    fontSize: 11.sp,
                                    color: th.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                            decoration: BoxDecoration(
                              color: _tournament.slotsAvailable > 0
                                  ? const Color(0xFF2E7D32).withOpacity(0.12)
                                  : Colors.orange.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(100.r),
                            ),
                            child: Text(
                              _tournament.slotsAvailable > 0 ? 'OPEN' : 'FULL',
                              style: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w800,
                                color: _tournament.slotsAvailable > 0
                                    ? const Color(0xFF2E7D32)
                                    : Colors.orange[800],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 10.h),

                    // Match Flowchart CTA once at least 2 teams are added
                    if (allRegisteredIds.length >= 2)
                      Consumer<AuthProvider>(
                        builder: (context, auth, _) {
                          final uid = auth.user?.uid;
                          final canManageTeams = uid == _tournament.organizerId ||
                              _tournament.adminIds.contains(uid);
                          final hasFixtures = _tournament.fixtures.isNotEmpty;
                          if (!canManageTeams && !hasFixtures) {
                            return const SizedBox.shrink();
                          }

                          return Padding(
                            padding: EdgeInsets.only(bottom: 10.h),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12.w,
                                vertical: 10.h,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    AppTheme.primaryOrange.withValues(alpha: 0.14),
                                    AppTheme.primaryOrange.withValues(alpha: 0.05),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: AppTheme.primaryOrange.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.account_tree_rounded,
                                    color: AppTheme.primaryOrange,
                                    size: 20,
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          hasFixtures
                                              ? 'Team Match Flowchart Ready'
                                              : 'All teams ready for matches?',
                                          style: TextStyle(
                                            fontSize: 12.5.sp,
                                            fontWeight: FontWeight.w800,
                                            color: th.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          '${allRegisteredIds.length} teams • ${_tournament.format.toUpperCase()} schedule tree',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            color: th.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (hasFixtures) ...[
                                    TextButton(
                                      onPressed: () {
                                        setState(() => _showFixturesFlowchart = true);
                                        _tabController.animateTo(1);
                                      },
                                      style: TextButton.styleFrom(
                                        foregroundColor: AppTheme.primaryOrange,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      child: const Text('View'),
                                    ),
                                    if (canManageTeams)
                                      ElevatedButton(
                                        onPressed: _showGenerateFlowchartSheet,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.primaryOrange,
                                          foregroundColor: Colors.white,
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 10.w,
                                            vertical: 6.h,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10.r),
                                          ),
                                        ),
                                        child: const Text('Redraw'),
                                      ),
                                  ] else
                                    ElevatedButton.icon(
                                      onPressed: _showGenerateFlowchartSheet,
                                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                                      label: const Text('Generate'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.primaryOrange,
                                        foregroundColor: Colors.white,
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 12.w,
                                          vertical: 8.h,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10.r),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                    // Pool / Group Manager for Group-Stage Tournaments
                    if (_tournament.format.toLowerCase() == 'group')
                      Consumer<AuthProvider>(
                        builder: (context, auth, _) {
                          final uid = auth.user?.uid;
                          final canManagePools = uid == _tournament.organizerId ||
                              _tournament.adminIds.contains(uid);
                          if (!canManagePools) return const SizedBox.shrink();
                          return _buildTeamsTabPoolControls(th, allRegisteredIds);
                        },
                      ),

                    // Search input
                    Container(
                      height: 42.h,
                      decoration: BoxDecoration(
                        color: th.cardBg,
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: th.isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08),
                        ),
                      ),
                      child: TextField(
                        onChanged: (val) {
                          setState(() {
                            _teamsSearchQuery = val;
                          });
                        },
                        style: TextStyle(fontSize: 13.sp, color: th.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search teams or captains...',
                          hintStyle: TextStyle(fontSize: 12.5.sp, color: th.textSecondary),
                          prefixIcon: Icon(Icons.search, size: 18.sp, color: th.textSecondary),
                          suffixIcon: _teamsSearchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear, size: 16.sp, color: th.textSecondary),
                                  onPressed: () {
                                    setState(() {
                                      _teamsSearchQuery = '';
                                    });
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 10.h),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (filteredTeamIds.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40.w),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.search_off_rounded, size: 48.sp, color: th.textSecondary),
                        SizedBox(height: 10.h),
                        Text(
                          'No teams match "$_teamsSearchQuery"',
                          style: TextStyle(fontSize: 14.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final teamId = filteredTeamIds[index];
                      final team = _teamsMap[teamId];
                      final points = pointsMap[teamId];
                      return _buildTeamCard(teamId, team, points, th);
                    },
                    childCount: filteredTeamIds.length,
                  ),
                ),
              ),

            SliverToBoxAdapter(
              child: SizedBox(height: 80.h), // Spacer for FAB
            ),
          ],
        ),
        _buildAddTeamFAB(),
      ],
    );
  }

  Widget _buildTeamCard(
    String teamId,
    TeamModel? team,
    TeamPoints? points,
    ThemeHelper th,
  ) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = authProvider.user?.uid;
    final isOrganizer = userId == _tournament.organizerId;
    final isAdmin = _tournament.adminIds.contains(userId);
    final canManage = isOrganizer || isAdmin;

    final teamName = team?.name ?? 'Unknown Team';
    final captainName = team?.captainName ?? 'Not Assigned';
    final playerCount = team?.players.length ?? 0;

    void openTeamProfile() {
      if (team != null) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TeamDetailsScreen(team: team)),
        );
      }
    }

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: th.isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: th.isDark ? Colors.black.withOpacity(0.25) : Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: openTeamProfile,
          borderRadius: BorderRadius.circular(16.r),
          child: Padding(
            padding: EdgeInsets.all(12.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Logo, Team Name, Captain, More Options
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Team Logo
                    GestureDetector(
                      onTap: openTeamProfile,
                      child: TeamLogoWidget(
                        teamName: teamName,
                        logoUrl: team?.logoUrl,
                        size: 46.sp,
                      ),
                    ),
                    SizedBox(width: 12.w),

                    // Team Name & Captain
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              teamName,
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w800,
                                color: th.textPrimary,
                              ),
                              maxLines: 1,
                            ),
                          ),
                          SizedBox(height: 3.h),
                          Row(
                            children: [
                              Icon(Icons.workspace_premium_rounded, size: 13.sp, color: Colors.amber[700]),
                              SizedBox(width: 4.w),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Captain: $captainName',
                                    style: TextStyle(
                                      fontSize: 11.5.sp,
                                      color: th.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (team != null && team.viceCaptainName.trim().isNotEmpty) ...[
                            SizedBox(height: 1.h),
                            Text(
                              'VC: ${team.viceCaptainName}',
                              style: TextStyle(
                                fontSize: 10.5.sp,
                                color: th.textSecondary.withOpacity(0.85),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Actions Menu (for organizer) or Chevron
                    if (canManage)
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, size: 18.sp, color: th.textSecondary),
                        padding: EdgeInsets.zero,
                        onSelected: (value) {
                          if (value == 'profile') {
                            openTeamProfile();
                          } else if (value == 'squad') {
                            if (team != null) _showTeamSquad(team);
                          } else if (value == 'remove') {
                            _confirmRemoveTeam(teamId, teamName);
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'profile',
                            child: Row(
                              children: [
                                Icon(Icons.person_outline, size: 18.sp, color: AppTheme.primaryOrange),
                                SizedBox(width: 8.w),
                                const Text('View Profile'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'squad',
                            child: Row(
                              children: [
                                Icon(Icons.groups_outlined, size: 18.sp, color: Colors.blue),
                                SizedBox(width: 8.w),
                                const Text('View Squad'),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'remove',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline, size: 18.sp, color: Colors.red),
                                SizedBox(width: 8.w),
                                const Text('Remove Team', style: TextStyle(color: Colors.red)),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Icon(Icons.chevron_right_rounded, size: 20.sp, color: th.textSecondary.withOpacity(0.7)),
                  ],
                ),

                SizedBox(height: 10.h),
                Divider(height: 1, thickness: 0.7, color: th.dividerColor.withOpacity(0.5)),
                SizedBox(height: 8.h),

                // Bottom Row: Stats Pills & Quick Buttons
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6.w,
                        runSpacing: 6.h,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Squad Count Chip
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                            decoration: BoxDecoration(
                              color: th.dividerColor.withOpacity(0.35),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.group_outlined, size: 12.sp, color: th.textSecondary),
                                SizedBox(width: 4.w),
                                Text(
                                  '$playerCount Players',
                                  style: TextStyle(
                                    fontSize: 10.5.sp,
                                    fontWeight: FontWeight.w600,
                                    color: th.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          if (points != null && points.played > 0)
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFF2E7D32).withOpacity(0.08),
                                borderRadius: BorderRadius.circular(6.r),
                                border: Border.all(color: const Color(0xFF2E7D32).withOpacity(0.2), width: 0.8),
                              ),
                              child: Text(
                                '${points.won}W • ${points.lost}L • ${points.points} Pts',
                                style: TextStyle(
                                  fontSize: 10.5.sp,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF2E7D32),
                                ),
                              ),
                            ),

                          if (_tournament.format.toLowerCase() == 'group')
                            _buildTeamPoolBadgeOrDropdown(
                              th: th,
                              teamId: teamId,
                              canManage: canManage,
                            ),
                        ],
                      ),
                    ),

                    SizedBox(width: 6.w),

                    // Quick Squad Button
                    if (team != null)
                      InkWell(
                        onTap: () => _showTeamSquad(team),
                        borderRadius: BorderRadius.circular(6.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.5.h),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6.r),
                            border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.3), width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.format_list_bulleted_rounded, size: 12.sp, color: AppTheme.primaryOrange),
                              SizedBox(width: 4.w),
                              Text(
                                'Squad',
                                style: TextStyle(
                                  fontSize: 10.5.sp,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    SizedBox(width: 6.w),

                    // Quick Profile Button
                    InkWell(
                      onTap: openTeamProfile,
                      borderRadius: BorderRadius.circular(6.r),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.5.h),
                        decoration: BoxDecoration(
                          color: th.dividerColor.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Profile',
                              style: TextStyle(
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w600,
                                color: th.textPrimary,
                              ),
                            ),
                            SizedBox(width: 2.w),
                            Icon(Icons.arrow_forward_rounded, size: 11.sp, color: th.textSecondary),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmRemoveTeam(String teamId, String teamName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Team'),
        content: Text('Are you sure you want to remove "$teamName" from ${_tournament.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final success = await FirebaseDataService.instance.removeTeamFromTournament(
                _tournament.id,
                teamId,
              );
              if (mounted) {
                if (success) {
                  if (_tournament.groups != null) {
                    final cleanedGroups = <String, List<String>>{};
                    _tournament.groups!.forEach((pool, ids) {
                      final kept = ids.where((id) => id != teamId).toList();
                      if (kept.isNotEmpty) cleanedGroups[pool] = kept;
                    });
                    await _saveTournamentGroups(
                      cleanedGroups,
                      resetPoolCount: true,
                    );
                  }
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('✅ $teamName removed from tournament'),
                      backgroundColor: Colors.green,
                    ),
                  );
                  _runMigrationAndReload();
                  _loadTeams();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('❌ Failed to remove team'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamsTabPoolControls(
    ThemeHelper th,
    List<String> allRegisteredIds,
  ) {
    final poolCount = _activeTeamsPoolCount;
    final poolNames = TournamentFixtureEngine.poolNames(poolCount);
    final groups = _tournament.groups ?? const <String, List<String>>{};
    final counts = <String, int>{
      for (final p in poolNames)
        p: (groups[p] ?? const <String>[])
            .where((id) => allRegisteredIds.contains(id))
            .length,
    };

    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: th.cardBg,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: th.isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.workspaces_outline, size: 16.sp, color: AppTheme.primaryOrange),
              SizedBox(width: 6.w),
              Text(
                'Pools:',
                style: TextStyle(
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w700,
                  color: th.textPrimary,
                ),
              ),
              SizedBox(width: 8.w),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: poolCount,
                  isDense: true,
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w700,
                    color: th.textPrimary,
                  ),
                  items: List.generate(8, (i) {
                    final n = i + 1;
                    return DropdownMenuItem(
                      value: n,
                      child: Text(n == 1 ? '1 Group' : '$n Groups'),
                    );
                  }),
                  onChanged: (val) {
                    if (val == null) return;
                    final maxPools =
                        (allRegisteredIds.length ~/ 2).clamp(1, 8);
                    if (val > maxPools) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Need at least ${val * 2} teams for $val pools (currently ${allRegisteredIds.length} teams).',
                          ),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    }
                    final rebalanced = TournamentFixtureEngine.rebalanceGroups(
                      allRegisteredIds,
                      val,
                    );
                    _saveTournamentGroups(rebalanced, resetPoolCount: true);
                  },
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  final rebalanced = TournamentFixtureEngine.rebalanceGroups(
                    allRegisteredIds,
                    poolCount,
                    shuffle: true,
                  );
                  _saveTournamentGroups(rebalanced, resetPoolCount: true);
                },
                icon: Icon(Icons.shuffle_rounded, size: 14.sp),
                label: const Text('Auto Split'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primaryOrange,
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          Wrap(
            spacing: 6.w,
            runSpacing: 6.h,
            children: poolNames.map((pool) {
              final count = counts[pool] ?? 0;
              final needsMore =
                  allRegisteredIds.length >= 4 && poolCount > 1 && count > 0 && count < 2;
              return Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: needsMore
                      ? Colors.amber.withValues(alpha: 0.14)
                      : th.dividerColor.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(100.r),
                  border: Border.all(
                    color: needsMore ? Colors.amber : th.dividerColor,
                  ),
                ),
                child: Text(
                  '$pool: $count',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w600,
                    color: needsMore ? Colors.amber[800] : th.textSecondary,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamPoolBadgeOrDropdown({
    required ThemeHelper th,
    required String teamId,
    required bool canManage,
  }) {
    final assigned =
        TournamentFixtureEngine.groupOfTeam(_tournament.groups, teamId);
    final pools = TournamentFixtureEngine.poolNames(_activeTeamsPoolCount);
    final options = <String>{...pools, if (assigned != null) assigned}.toList();

    if (!canManage) {
      if (assigned == null) return const SizedBox.shrink();
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
        decoration: BoxDecoration(
          color: AppTheme.primaryOrange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6.r),
          border: Border.all(
            color: AppTheme.primaryOrange.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
        child: Text(
          assigned,
          style: TextStyle(
            fontSize: 10.sp,
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryOrange,
          ),
        ),
      );
    }

    final currentValue =
        (assigned != null && options.contains(assigned)) ? assigned : null;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6.r),
        border: Border.all(
          color: AppTheme.primaryOrange.withValues(alpha: 0.3),
          width: 0.8,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: currentValue,
          hint: Text(
            'Set Pool',
            style: TextStyle(
              fontSize: 10.sp,
              fontWeight: FontWeight.w700,
              color: AppTheme.primaryOrange,
            ),
          ),
          isDense: true,
          iconSize: 14.sp,
          style: TextStyle(
            fontSize: 10.5.sp,
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryOrange,
          ),
          items: options
              .map((p) => DropdownMenuItem(value: p, child: Text(p)))
              .toList(),
          onChanged: (targetPool) {
            if (targetPool == null) return;
            final updatedGroups = TournamentFixtureEngine.moveTeamToPool(
              currentGroups: _tournament.groups,
              teamId: teamId,
              targetPool: targetPool,
              allTeamIds: _tournament.registeredTeamIds,
              poolCount: _activeTeamsPoolCount,
            );
            _saveTournamentGroups(updatedGroups);
          },
        ),
      ),
    );
  }

  Widget _buildAddTeamFAB() {
    return Positioned(
      bottom: 16.h,
      right: 16.w,
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final userId = auth.user?.uid;
          final isOrganizer = userId == _tournament.organizerId;
          final isAdmin = _tournament.adminIds.contains(userId);
          final canManage = isOrganizer || isAdmin;

          if (!canManage) return const SizedBox.shrink();

          return FloatingActionButton.extended(
            onPressed: _showAddTeamDialog,
            icon: Icon(Icons.add, color: ThemeHelper.of(context).cardBg),
            label: Text('Add Team', style: TextStyle(color: ThemeHelper.of(context).cardBg)),
            backgroundColor: AppTheme.primaryOrange,
          );
        },
      ),
    );
  }

  // ==================== POINTS TABLE TAB ====================
  Widget _buildPointsTable() {
    // Merge points table with all registered teams
    final Map<String, TeamPoints> pointsMap = {
      for (var p in _tournament.pointsTable) p.teamId: p
    };

    List<TeamPoints> pointsData = _tournament.registeredTeamIds.map((teamId) {
      if (pointsMap.containsKey(teamId)) {
        return pointsMap[teamId]!;
      } else {
        final team = _teamsMap[teamId];
        return TeamPoints(
          teamId: teamId,
          teamName: team?.name ?? 'Unknown Team',
        );
      }
    }).toList();

    // Check for Groups if defined in tournament
    final Map<String, List<String>>? groups = _tournament.groups;
    final List<String> availableGroups = ['All'];
    if (groups != null && groups.isNotEmpty) {
      availableGroups.addAll(
        groups.entries.where((e) => e.value.isNotEmpty).map((e) => e.key),
      );
    }
    final activeGroupFilter = availableGroups.contains(_selectedGroupFilter)
        ? _selectedGroupFilter
        : 'All';

    // Filter by selected group
    if (activeGroupFilter != 'All' && groups != null && groups.containsKey(activeGroupFilter)) {
      final groupTeamIds = groups[activeGroupFilter]!.toSet();
      pointsData = pointsData.where((p) => groupTeamIds.contains(p.teamId)).toList();
    }

    // Sort by Points (Desc), then NRR (Desc), then Won (Desc)
    pointsData.sort((a, b) {
      int result = b.points.compareTo(a.points);
      if (result == 0) {
        result = b.nrr.compareTo(a.nrr);
      }
      if (result == 0) {
        result = b.won.compareTo(a.won);
      }
      return result;
    });

    final isGroupView = _tournament.format.toLowerCase() == 'group' &&
        groups != null &&
        groups.isNotEmpty;
    final qualificationCutoff = isGroupView
        ? (groups.length == 1
            ? 2
            : (activeGroupFilter != 'All'
                ? (groups.length >= 3 ? 1 : 2)
                : (groups.length >= 3 ? groups.length : 4)))
        : (_tournament.registeredTeamIds.length >= 8 ? 4 : 2);

    return TournamentPointsTable(
      pointsData: pointsData,
      teamsMap: _teamsMap,
      availableGroups: availableGroups,
      selectedGroupFilter: activeGroupFilter,
      qualificationCutoff: qualificationCutoff,
      expandedTeamId: _expandedTeamPointsId,
      fixtures: _tournament.fixtures,
      oversPerMatch: _tournament.overs > 0 ? _tournament.overs : 20,
      tournamentName: _tournament.name,
      tournamentLocation: _tournament.location,
      tournamentId: _tournament.id,
      onGroupSelected: (group) {
        setState(() {
          _selectedGroupFilter = group;
        });
      },
      onToggleTeamExpand: (teamId) {
        setState(() {
          _expandedTeamPointsId = _expandedTeamPointsId == teamId ? null : teamId;
        });
      },
      onOpenTeamProfile: (team) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TeamDetailsScreen(team: team)),
        );
      },
      recentFormForTeam: _getTeamRecentForm,
    );
  }

  List<String> _getTeamRecentForm(String teamId) {
    final completed = _tournament.fixtures
        .where((f) =>
            f.status.toLowerCase() == 'completed' &&
            (f.team1Id == teamId || f.team2Id == teamId))
        .toList();

    final form = <String>[];
    for (final f in completed) {
      if (f.winnerId == null || f.winnerId!.isEmpty) {
        form.add('T');
      } else if (f.winnerId == teamId) {
        form.add('W');
      } else {
        form.add('L');
      }
    }
    if (form.length > 5) {
      return form.sublist(form.length - 5);
    }
    return form;
  }


  void _showAddTeamDialog() {
    final TextEditingController teamIdController = TextEditingController();
    bool isSearching = false;
    String? errorMessage;
    TeamModel? foundTeam;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (stfContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                top: 24.h,
                left: 20.w,
                right: 20.w,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Team to Tournament',
                    style: TextStyle(fontSize: 20.sp, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 16.h),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: teamIdController,
                          decoration: InputDecoration(
                            labelText: 'Team SPT ID',
                            hintText: 'Enter specific Team ID',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
                            prefixIcon: Icon(Icons.search),
                            errorText: errorMessage,
                          ),
                          onSubmitted: (_) async {
                            final sptId = teamIdController.text.trim();
                            if (sptId.isEmpty) return;

                            setModalState(() {
                              isSearching = true;
                              errorMessage = null;
                              foundTeam = null;
                            });

                            final team = await FirebaseDataService.instance.getTeamBySptId(sptId);

                            setModalState(() {
                              isSearching = false;
                              if (team == null) {
                                errorMessage = 'Team not found. Please check the ID.';
                              } else if (_tournament.registeredTeamIds.contains(team.id)) {
                                errorMessage = 'Team is already in this tournament.';
                              } else if (_tournament.registeredTeamIds.length >= _tournament.maxTeams) {
                                errorMessage = 'Tournament has reached maximum capacity (${_tournament.maxTeams} teams).';
                              } else {
                                foundTeam = team;
                              }
                            });
                          },
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Container(
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: IconButton(
                          icon: Icon(Icons.qr_code_scanner, color: AppTheme.primaryOrange),
                          onPressed: () async {
                            final String? barcode = await Navigator.push<String>(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const QRScannerScreen(),
                              ),
                            );

                            if (barcode != null && barcode.isNotEmpty) {
                              final normalizedCode = extractTeamSptId(barcode);
                              teamIdController.text = normalizedCode;
                              // Auto-trigger search
                              setModalState(() {
                                isSearching = true;
                                errorMessage = null;
                                foundTeam = null;
                              });

                              final team = await FirebaseDataService.instance.getTeamBySptId(normalizedCode);

                              setModalState(() {
                                isSearching = false;
                                if (team == null) {
                                  errorMessage = 'Team not found. Please check the ID.';
                                } else if (_tournament.registeredTeamIds.contains(team.id)) {
                                  errorMessage = 'Team is already in this tournament.';
                                } else if (_tournament.registeredTeamIds.length >= _tournament.maxTeams) {
                                  errorMessage = 'Tournament has reached maximum capacity (${_tournament.maxTeams} teams).';
                                } else {
                                  foundTeam = team;
                                }
                              });
                            }
                          },
                          tooltip: 'Scan QR Code',
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16.h),
                  if (isSearching)
                    const Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange)),
                  if (foundTeam != null) ...[
                    Card(
                      elevation: 0,
                      color: Colors.green.withOpacity(0.1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                        side: BorderSide(color: Colors.green.withOpacity(0.5)),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.green.withOpacity(0.2),
                          child: Text(
                            foundTeam!.name.isNotEmpty ? foundTeam!.name[0].toUpperCase() : '?',
                            style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(foundTeam!.name, style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('Captain: ${foundTeam!.captainName}\nPlayers: ${foundTeam!.players.length}'),
                        isThreeLine: true,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final teamId = foundTeam!.id;
                        Navigator.pop(modalContext); // Close modal
                        
                        // Show loading dialog using screen context
                        if (!mounted) return;
                        showDialog(
                          context: context, 
                          barrierDismissible: false,
                          builder: (loadingContext) => const Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange)),
                        );

                        final success = await FirebaseDataService.instance.addTeamToTournament(_tournament.id, teamId);
                        
                        if (mounted) {
                          Navigator.of(context).pop(); // Close loading dialog
                          
                          if (success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Team ${foundTeam!.name} added to tournament!')),
                            );
                            await _runMigrationAndReload();
                            await _loadTeams(); // Reload all registered teams including newly added
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Failed to add team'), backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                      icon: Icon(Icons.add),
                      label: const Text('Add Team'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 16.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                      ),
                    ),
                  ] else ...[
                    ElevatedButton(
                      onPressed: () {
                         // Search logic here
                         final sptId = teamIdController.text.trim();
                          if (sptId.isEmpty) return;

                          setModalState(() {
                            isSearching = true;
                            errorMessage = null;
                            foundTeam = null;
                          });

                          FirebaseDataService.instance.getTeamBySptId(sptId).then((team) {
                            setModalState(() {
                              isSearching = false;
                              if (team == null) {
                                errorMessage = 'Team not found. Please check the ID.';
                              } else if (_tournament.registeredTeamIds.contains(team.id)) {
                                errorMessage = 'Team is already in this tournament.';
                              } else if (_tournament.registeredTeamIds.length >= _tournament.maxTeams) {
                                errorMessage = 'Tournament has reached maximum capacity (${_tournament.maxTeams} teams).';
                              } else {
                                foundTeam = team;
                              }
                            });
                          });
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 16.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                      ),
                      child: const Text('Search'),
                    ),
                  ],
                  SizedBox(height: 24.h),
                  const Divider(),
                  SizedBox(height: 16.h),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(modalContext);
                      
                      // Show loading dialog
                      if (!mounted) return;
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (loadingContext) => const Center(child: CircularProgressIndicator(color: AppTheme.primaryOrange)),
                      );

                      final link = await FirebaseDataService.instance.generateTournamentInviteLink(_tournament.id);
                      
                      if (mounted) {
                        Navigator.of(context).pop(); // close loading
                        if (link != null) {
                          await Clipboard.setData(ClipboardData(text: link));
                          if (!mounted) return;
                          showDialog(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              title: const Text('Tournament Invite Link'),
                              content: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Link copied! Share it with team captains to register:'),
                                    SizedBox(height: 10.h),
                                    SelectableText(
                                      link,
                                      style: TextStyle(
                                        fontSize: 12.sp,
                                        color: AppTheme.primaryOrange,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(text: link));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Invite link copied!')),
                                    );
                                  },
                                  child: const Text('Copy'),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(dialogCtx);
                                    Share.share(
                                      'Register your team for our tournament "${_tournament.name}" on ScorePartner!\n\nClick the link below:\n$link',
                                      subject: 'Register for ${_tournament.name}',
                                    );
                                  },
                                  icon: const Icon(Icons.share, size: 16),
                                  label: const Text('Share'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.primaryOrange,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to generate invite link', style: TextStyle(color: ThemeHelper.of(context).cardBg,)), backgroundColor: Colors.red),
                          );
                        }
                      }
                    },
                    icon: Icon(Icons.link, color: AppTheme.primaryOrange),
                    label: const Text('Generate Invite Link', style: TextStyle(color: AppTheme.primaryOrange)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppTheme.primaryOrange),
                      padding: EdgeInsets.symmetric(vertical: 16.h),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                    ),
                  ),
                  SizedBox(height: 24.h),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ==================== STATS TAB ====================
  Widget _buildStatsTab() {
    final bool hasAnyData = (_tournament.topRunScorers.isNotEmpty ||
        _tournament.topWicketTakers.isNotEmpty ||
        _tournament.topSixHitters.isNotEmpty ||
        _tournament.topFourHitters.isNotEmpty ||
        _tournament.bestEconomy.isNotEmpty ||
        _tournament.bestBowlingFigures.isNotEmpty);

    if (!hasAnyData) {
      return _buildEmptyState(
        icon: Icons.bar_chart_rounded,
        title: 'No Stats Yet',
        subtitle: 'Player statistics will appear once matches are completed',
      );
    }

    return Column(
      children: [
        // Category Tabs
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: ThemeHelper.of(context).cardBg,
            border: Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor!)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildStatCategoryTab('BATTING', 0),
              ),
              Expanded(
                child: _buildStatCategoryTab('BOWLING', 1),
              ),
            ],
          ),
        ),
        // Content
        Expanded(
          child: _selectedStatCategory == 0 ? _buildBattingStats() : _buildBowlingStats(),
        ),
      ],
    );
  }

  int _selectedStatCategory = 0;

  Widget _buildStatCategoryTab(String label, int index) {
    final isSelected = _selectedStatCategory == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedStatCategory = index;
        });
      },
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 12.h),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? AppTheme.primaryOrange : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14.sp,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? AppTheme.primaryOrange : ThemeHelper.of(context).textSecondary,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _buildBattingStats() {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 100.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildClassicStatsTable(
            'Top Run Scorers',
            Icons.sports_cricket,
            _tournament.topRunScorers ?? [],
            (e) => '${e.value} runs',
          ),
          SizedBox(height: 12.h),
          _buildClassicStatsTable(
            'Most Sixes',
            Icons.rocket_launch,
            _tournament.topSixHitters ?? [],
            (e) => '${e.value} sixes',
          ),
          SizedBox(height: 12.h),
          _buildClassicStatsTable(
            'Most Fours',
            Icons.bolt,
            _tournament.topFourHitters ?? [],
            (e) => '${e.value} fours',
          ),
        ],
      ),
    );
  }

  Widget _buildBowlingStats() {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 100.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildClassicStatsTable(
            'Top Wicket Takers',
            Icons.sports_baseball,
            _tournament.topWicketTakers ?? [],
            (e) => '${e.value} wickets',
          ),
          SizedBox(height: 12.h),
          _buildClassicStatsTable(
            'Best Economy',
            Icons.trending_down,
            _tournament.bestEconomy ?? [],
            (e) => e.average > 0 ? e.average.toStringAsFixed(2) : '-',
          ),
          SizedBox(height: 12.h),
          _buildClassicStatsTable(
            'Best Bowling Figures',
            Icons.military_tech,
            _tournament.bestBowlingFigures ?? [],
            (e) => e.description ?? '${e.value} wkts',
          ),
        ],
      ),
    );
  }

  Widget _buildClassicStatsTable(
    String title,
    IconData icon,
    List<TournamentLeaderboardEntry> data,
    String Function(TournamentLeaderboardEntry) valueFormatter,
  ) {
    if (data.isEmpty) {
      final th = ThemeHelper.of(context);
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: th.containerColor,
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(color: th.borderColor),
        ),
        child: Row(
          children: [
            Icon(icon, color: ThemeHelper.of(context).textSecondary, size: 20.sp),
            SizedBox(width: 12.w),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontWeight: FontWeight.w500, fontSize: 13.sp),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: 8.w),
            Text('No data', style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 12.sp)),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: ThemeHelper.of(context).cardBg,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: ThemeHelper.of(context).dividerColor!),
      ),
      child: Column(
        children: [
          // Header row
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).containerColor,
              borderRadius: BorderRadius.vertical(top: Radius.circular(8.r)),
              border: Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor)),
            ),
            child: Row(
              children: [
                Icon(icon, color: ThemeHelper.of(context).textSecondary, size: 18.sp),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: ThemeHelper.of(context).textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.sp,
                    ),
                  ),
                ),
                Text(
                  '${data.length} players',
                  style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 11.sp, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          // Top performer highlight (first row)
          if (data.isNotEmpty)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: ThemeHelper.of(context).isDark
                    ? Colors.amber.withValues(alpha: 0.14)
                    : Colors.amber[50],
                border: Border(bottom: BorderSide(color: ThemeHelper.of(context).dividerColor)),
              ),
              child: Row(
                children: [
                  // Rank
                  Container(
                    width: 28.w,
                    height: 28.h,
                    decoration: BoxDecoration(
                      color: Colors.amber,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '1',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                          color: ThemeHelper.of(context).cardBg,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  // Player info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.first.playerName,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.sp,
                            color: ThemeHelper.of(context).textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          data.first.teamName,
                          style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 11.sp),
                        ),
                      ],
                    ),
                  ),
                  // Value
                  Text(
                    valueFormatter(data.first),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.sp,
                      color: ThemeHelper.of(context).textPrimary,
                    ),
                  ),
                ],
              ),
            ),

          // Remaining players
          ...data.skip(1).toList().asMap().entries.map((entry) {
            final index = entry.key;
            final player = entry.value;
            final rank = index + 2;

            final isLast = index == data.length - 2;

            return Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: index.isEven
                    ? ThemeHelper.of(context).containerColor
                    : ThemeHelper.of(context).cardBg,
                border: Border(
                  bottom: isLast
                      ? BorderSide.none
                      : BorderSide(color: ThemeHelper.of(context).dividerColor, width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  // Rank
                  Container(
                    width: 28.w,
                    height: 28.h,
                    decoration: BoxDecoration(
                      color: rank == 2
                          ? ThemeHelper.of(context).textSecondary
                          : rank == 3
                              ? (ThemeHelper.of(context).isDark
                                  ? Colors.amber.withValues(alpha: 0.25)
                                  : Colors.amber[200])
                              : Colors.transparent,
                      shape: rank <= 3 ? BoxShape.circle : BoxShape.rectangle,
                      border: rank > 3 ? Border.all(color: ThemeHelper.of(context).dividerColor) : null,
                      borderRadius: rank > 3 ? BorderRadius.circular(14.r) : null,
                    ),
                    child: Center(
                      child: Text(
                        '$rank',
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.bold,
                          color: rank == 2
                              ? Colors.white
                              : rank == 3
                                  ? ThemeHelper.of(context).textPrimary
                                  : ThemeHelper.of(context).textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  // Player info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.playerName,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 12.sp,
                            color: ThemeHelper.of(context).textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          player.teamName,
                          style: TextStyle(color: ThemeHelper.of(context).textSecondary, fontSize: 10.sp),
                        ),
                      ],
                    ),
                  ),
                  // Value
                  Text(
                    valueFormatter(player),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.sp,
                      color: ThemeHelper.of(context).textPrimary,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCategoryHeader(String emoji, String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4.w,
          height: 24.h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2.r),
          ),
        ),
        SizedBox(width: 10.w),
        Text(
          emoji,
          style: TextStyle(fontSize: 18.sp),
        ),
        SizedBox(width: 6.w),
        Text(
          title,
          style: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

// ==================== MVP TAB ====================
  Widget _buildMVPTab() {
    // Calculate MVP using weighted formula: runs + (wickets × 25) + (sixes × 6) + (fours × 4)
    final Map<String, _MvpCandidate> mvpScores = {};
    
    // Add runs
    for (var entry in _tournament.topRunScorers) {
      mvpScores.putIfAbsent(entry.playerId, () => _MvpCandidate(entry.playerId, entry.playerName, entry.teamName));
      mvpScores[entry.playerId]!.runs = entry.value;
      mvpScores[entry.playerId]!.matches = entry.matches;
    }
    // Add wickets
    for (var entry in _tournament.topWicketTakers) {
      mvpScores.putIfAbsent(entry.playerId, () => _MvpCandidate(entry.playerId, entry.playerName, entry.teamName));
      mvpScores[entry.playerId]!.wickets = entry.value;
    }
    // Add sixes
    for (var entry in _tournament.topSixHitters) {
      mvpScores.putIfAbsent(entry.playerId, () => _MvpCandidate(entry.playerId, entry.playerName, entry.teamName));
      mvpScores[entry.playerId]!.sixes = entry.value;
    }
    // Add fours
    for (var entry in _tournament.topFourHitters) {
      mvpScores.putIfAbsent(entry.playerId, () => _MvpCandidate(entry.playerId, entry.playerName, entry.teamName));
      mvpScores[entry.playerId]!.fours = entry.value;
    }
    
    // Sort by MVP score
    final sortedMvp = mvpScores.entries.toList()
      ..sort((a, b) => b.value.mvpScore.compareTo(a.value.mvpScore));
    
    final hasData = sortedMvp.isNotEmpty;
    final mvp = hasData ? sortedMvp.first.value : null;
    
    // Best Batsman = top run scorer
    final bestBatsman = _tournament.topRunScorers.isNotEmpty ? _tournament.topRunScorers.first : null;
    // Best Bowler = top wicket taker
    final bestBowler = _tournament.topWicketTakers.isNotEmpty ? _tournament.topWicketTakers.first : null;
    // Most Sixes
    final mostSixes = _tournament.topSixHitters.isNotEmpty ? _tournament.topSixHitters.first : null;
    // Most Fours
    final mostFours = _tournament.topFourHitters.isNotEmpty ? _tournament.topFourHitters.first : null;
    
    final isDark = ThemeHelper.of(context).isDark;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 100.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Owner/Admin Tournament Summary Sheet button (only after Final completes)
          Consumer<AuthProvider>(
            builder: (context, auth, _) {
              final uid = auth.user?.uid;
              final canManage = uid != null &&
                  (uid == _tournament.organizerId ||
                      _tournament.adminIds.contains(uid));
              if (!canManage) return const SizedBox.shrink();
              return StreamBuilder<List<MatchModel>>(
                stream: FirebaseDataService.instance
                    .streamTournamentMatches(_tournament.id),
                builder: (context, matchSnap) {
                  final matches = matchSnap.data ?? const <MatchModel>[];
                  if (!TournamentSummaryEngine.isFinalMatchCompleted(
                    _tournament,
                    matches,
                  )) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: EdgeInsets.only(bottom: 14.h),
                    child: ElevatedButton.icon(
                      onPressed: () => showTournamentSummarySheet(
                        context,
                        tournament: _tournament,
                        teamsMap: _teamsMap,
                        initialMatches: matches,
                      ),
                      icon: const Icon(Icons.summarize_rounded, size: 18),
                      label: const Text('Generate Summary Sheet (PNG / PDF)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
          // ── HERO MVP PODIUM CARD ──
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(20.w),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0F172A),
                  Color(0xFF1E293B),
                  Color(0xFF0A0F1D),
                ],
              ),
              borderRadius: BorderRadius.circular(24.r),
              border: Border.all(
                color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.12),
                  blurRadius: 28,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // Crown Badge + Matches Count
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFD700), Color(0xFFFFA000)],
                            ),
                            borderRadius: BorderRadius.circular(20.r),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD700).withValues(alpha: 0.3),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.emoji_events_rounded, size: 14.sp, color: const Color(0xFF451A03)),
                              SizedBox(width: 5.w),
                              Text(
                                'TOURNAMENT MVP 👑',
                                style: TextStyle(
                                  color: const Color(0xFF451A03),
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (hasData && mvp != null && mvp.matches > 0) ...[
                      SizedBox(width: 8.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12.r),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                        ),
                        child: Text(
                          '${mvp.matches} Matches',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: 18.h),

                // Player Avatar
                if (hasData && mvp != null)
                  PlayerAvatarWidget(
                    playerId: mvp.playerId,
                    playerName: mvp.name,
                    size: 84.sp,
                    border: Border.all(color: const Color(0xFFFFD700), width: 3.5),
                    enableProfileView: true,
                    badge: Container(
                      padding: EdgeInsets.all(4.w),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFD700),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Colors.black26, blurRadius: 4),
                        ],
                      ),
                      child: Icon(Icons.star_rounded, size: 16.sp, color: const Color(0xFF451A03)),
                    ),
                  )
                else
                  Container(
                    width: 80.w,
                    height: 80.w,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFD700), Color(0xFFFFA000)],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.4),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Icon(Icons.emoji_events_rounded, size: 44.sp, color: const Color(0xFF451A03)),
                  ),
                SizedBox(height: 14.h),

                // Player Name
                Text(
                  hasData ? mvp!.name : 'Race for MVP',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22.sp,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                if (hasData) ...[
                  SizedBox(height: 6.h),
                  if (mvp!.teamName.isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      child: Text(
                        mvp.teamName,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  SizedBox(height: 16.h),

                  // MVP Points Showcase Banner
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 8.h),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                      ),
                      borderRadius: BorderRadius.circular(30.r),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.stars_rounded, color: Colors.white, size: 18.sp),
                        SizedBox(width: 6.w),
                        Text(
                          '${mvp.mvpScore}',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17.sp,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(width: 5.w),
                        Text(
                          'MVP POINTS',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 18.h),

                  // 4-Column Stat Matrix
                  Row(
                    children: [
                      Expanded(
                        child: _buildMvpGlassStat('Runs', '${mvp.runs}', const Color(0xFF38BDF8), Icons.sports_cricket_rounded),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: _buildMvpGlassStat('Wkts', '${mvp.wickets}', const Color(0xFF34D399), Icons.sports_baseball_rounded),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: _buildMvpGlassStat('6s', '${mvp.sixes}', const Color(0xFFC084FC), Icons.rocket_launch_rounded),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: _buildMvpGlassStat('4s', '${mvp.fours}', const Color(0xFFFB923C), Icons.flash_on_rounded),
                      ),
                    ],
                  ),
                ] else ...[
                  SizedBox(height: 10.h),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20.w),
                    child: Text(
                      'Matches are underway! The player with the highest all-round impact will be crowned tournament MVP.',
                      style: TextStyle(color: Colors.white70, fontSize: 12.sp, height: 1.4),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ],
            ),
          ),

          SizedBox(height: 24.h),

          // ── TOURNAMENT HONORS / AWARDS ──
          _buildCategoryHeader('🏆', 'TOURNAMENT AWARDS', AppTheme.primaryOrange),
          SizedBox(height: 14.h),

          // Awards 2x2 Grid
          Row(
            children: [
              Expanded(
                child: _buildAwardCard(
                  Icons.sports_cricket_rounded,
                  'Best Batsman',
                  bestBatsman?.playerName ?? 'TBA',
                  bestBatsman != null ? '${bestBatsman.value} runs' : 'No stats yet',
                  bestBatsman?.teamName ?? '',
                  const Color(0xFFFF5722),
                  playerId: bestBatsman?.playerId,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: _buildAwardCard(
                  Icons.sports_baseball_rounded,
                  'Best Bowler',
                  bestBowler?.playerName ?? 'TBA',
                  bestBowler != null ? '${bestBowler.value} wkts' : 'No stats yet',
                  bestBowler?.teamName ?? '',
                  const Color(0xFF10B981),
                  playerId: bestBowler?.playerId,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Row(
            children: [
              Expanded(
                child: _buildAwardCard(
                  Icons.rocket_launch_rounded,
                  'Maximum Sixes',
                  mostSixes?.playerName ?? 'TBA',
                  mostSixes != null ? '${mostSixes.value} sixes' : 'No stats yet',
                  mostSixes?.teamName ?? '',
                  const Color(0xFFA855F7),
                  playerId: mostSixes?.playerId,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: _buildAwardCard(
                  Icons.flash_on_rounded,
                  'Most Fours',
                  mostFours?.playerName ?? 'TBA',
                  mostFours != null ? '${mostFours.value} fours' : 'No stats yet',
                  mostFours?.teamName ?? '',
                  const Color(0xFFF59E0B),
                  playerId: mostFours?.playerId,
                ),
              ),
            ],
          ),

          // ── MVP LEADERBOARD ──
          if (sortedMvp.length > 1) ...[
            SizedBox(height: 26.h),
            _buildCategoryHeader('📊', 'MVP LEADERBOARD', const Color(0xFF0284C7)),
            SizedBox(height: 14.h),
            Container(
              decoration: BoxDecoration(
                color: ThemeHelper.of(context).cardBg,
                borderRadius: BorderRadius.circular(20.r),
                border: Border.all(color: ThemeHelper.of(context).dividerColor),
                boxShadow: [
                  BoxShadow(
                    color: isDark ? Colors.transparent : Colors.black.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Table Header
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 30.w,
                          child: Text(
                            '#',
                            style: TextStyle(
                              color: ThemeHelper.of(context).textSecondary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'PLAYER',
                            style: TextStyle(
                              color: ThemeHelper.of(context).textSecondary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 44.w,
                          child: Text(
                            'R',
                            style: TextStyle(
                              color: ThemeHelper.of(context).textSecondary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w800,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        SizedBox(
                          width: 36.w,
                          child: Text(
                            'W',
                            style: TextStyle(
                              color: ThemeHelper.of(context).textSecondary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w800,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        SizedBox(
                          width: 60.w,
                          child: Text(
                            'POINTS',
                            style: TextStyle(
                              color: ThemeHelper.of(context).textSecondary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Rows
                  ...sortedMvp.take(10).toList().asMap().entries.map((entry) {
                    final idx = entry.key;
                    final candidate = entry.value.value;
                    final rank = idx + 1;
                    final isLast = idx == (sortedMvp.take(10).length - 1);

                    Color rowBg;
                    Widget rankWidget;

                    if (rank == 1) {
                      rowBg = isDark ? const Color(0xFF2A2210) : const Color(0xFFFFFBEB);
                      rankWidget = Container(
                        width: 24.w,
                        height: 24.w,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFF59E0B)]),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '1',
                            style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: const Color(0xFF451A03)),
                          ),
                        ),
                      );
                    } else if (rank == 2) {
                      rowBg = isDark ? const Color(0xFF1E2430) : const Color(0xFFF8FAFC);
                      rankWidget = Container(
                        width: 24.w,
                        height: 24.w,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8)]),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '2',
                            style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: const Color(0xFF0F172A)),
                          ),
                        ),
                      );
                    } else if (rank == 3) {
                      rowBg = isDark ? const Color(0xFF2A1C14) : const Color(0xFFFFF7ED);
                      rankWidget = Container(
                        width: 24.w,
                        height: 24.w,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFFDBA74), Color(0xFFD97706)]),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '3',
                            style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w900, color: const Color(0xFF431407)),
                          ),
                        ),
                      );
                    } else {
                      rowBg = ThemeHelper.of(context).cardBg;
                      rankWidget = Container(
                        width: 24.w,
                        height: 24.w,
                        decoration: BoxDecoration(
                          color: ThemeHelper.of(context).dividerColor.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '$rank',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w700,
                              color: ThemeHelper.of(context).textSecondary,
                            ),
                          ),
                        ),
                      );
                    }

                    return InkWell(
                      onTap: () {
                        final effectiveId = candidate.playerId.isNotEmpty ? candidate.playerId : candidate.name;
                        if (effectiveId.isNotEmpty) {
                          _navigateToOrganizerProfile(effectiveId);
                        }
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                        decoration: BoxDecoration(
                          color: rowBg,
                          border: isLast
                              ? null
                              : Border(
                                  bottom: BorderSide(
                                    color: ThemeHelper.of(context).dividerColor.withValues(alpha: 0.6),
                                    width: 0.5,
                                  ),
                                ),
                          borderRadius: isLast
                              ? BorderRadius.vertical(bottom: Radius.circular(20.r))
                              : null,
                        ),
                        child: Row(
                          children: [
                            SizedBox(width: 30.w, child: rankWidget),
                            SizedBox(width: 6.w),
                            PlayerAvatarWidget(
                              playerId: candidate.playerId,
                              playerName: candidate.name,
                              size: 34.sp,
                              enableProfileView: true,
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    candidate.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5.sp,
                                      color: ThemeHelper.of(context).textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    candidate.teamName,
                                    style: TextStyle(
                                      color: ThemeHelper.of(context).textSecondary,
                                      fontSize: 10.5.sp,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 44.w,
                              child: Text(
                                '${candidate.runs}',
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w700,
                                  color: ThemeHelper.of(context).textPrimary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            SizedBox(
                              width: 36.w,
                              child: Text(
                                '${candidate.wickets}',
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w700,
                                  color: ThemeHelper.of(context).textPrimary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            SizedBox(
                              width: 60.w,
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                                decoration: BoxDecoration(
                                  color: rank == 1
                                      ? const Color(0xFFF59E0B).withValues(alpha: 0.15)
                                      : rank <= 3
                                          ? AppTheme.primaryOrange.withValues(alpha: 0.12)
                                          : ThemeHelper.of(context).dividerColor.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Text(
                                  '${candidate.mvpScore}',
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    fontWeight: FontWeight.w900,
                                    color: rank == 1
                                        ? const Color(0xFFD97706)
                                        : rank <= 3
                                            ? AppTheme.primaryOrange
                                            : ThemeHelper.of(context).textPrimary,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],

          SizedBox(height: 24.h),

          // ── MVP FORMULA EXPLAINER ──
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: ThemeHelper.of(context).cardBg,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: ThemeHelper.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.calculate_rounded, size: 18.sp, color: AppTheme.primaryOrange),
                    SizedBox(width: 8.w),
                    Text(
                      'MVP Calculation Formula',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w800,
                        color: ThemeHelper.of(context).textPrimary,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: [
                    _buildFormulaChip('1 Run = 1 Pt', const Color(0xFF38BDF8)),
                    _buildFormulaChip('1 Wkt = 25 Pts', const Color(0xFF34D399)),
                    _buildFormulaChip('1 Six = 6 Pts', const Color(0xFFC084FC)),
                    _buildFormulaChip('1 Four = 4 Pts', const Color(0xFFFB923C)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMvpGlassStat(String label, String value, Color accentColor, IconData icon) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 4.w),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 14.sp, color: accentColor),
          SizedBox(height: 4.h),
          Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: 17.sp,
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(height: 2.h),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: accentColor,
              fontSize: 9.5.sp,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAwardCard(
    IconData icon,
    String award,
    String playerName,
    String stat,
    String teamName,
    Color accentColor, {
    String? playerId,
  }) {
    final effectiveId = playerId?.isNotEmpty == true ? playerId! : playerName;
    final isTba = playerName == 'TBA' || playerName.isEmpty;

    return InkWell(
      onTap: isTba
          ? null
          : () {
              if (effectiveId.isNotEmpty) {
                _navigateToOrganizerProfile(effectiveId);
              }
            },
      borderRadius: BorderRadius.circular(18.r),
      child: Container(
        padding: EdgeInsets.all(14.w),
        decoration: BoxDecoration(
          color: ThemeHelper.of(context).cardBg,
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: accentColor.withValues(alpha: 0.3), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Icon Badge & Award Title
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(6.w),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 14.sp, color: accentColor),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    award.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                      letterSpacing: 0.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // Player Avatar & Name
            Row(
              children: [
                PlayerAvatarWidget(
                  playerId: playerId,
                  playerName: playerName,
                  size: 34.sp,
                  enableProfileView: !isTba,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        playerName,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w800,
                          color: ThemeHelper.of(context).textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (teamName.isNotEmpty) ...[
                        SizedBox(height: 1.h),
                        Text(
                          teamName,
                          style: TextStyle(
                            color: ThemeHelper.of(context).textSecondary,
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 10.h),

            // Stat Pill
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Text(
                stat,
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 11.5.sp,
                  letterSpacing: 0.3,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormulaChip(String text, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }


    // ==================== HELPER WIDGETS ====================
  Widget _buildEmptyState({required IconData icon, required String title, required String subtitle}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64.sp, color: ThemeHelper.of(context).textSecondary),
          SizedBox(height: 16.h),
          Text(title, style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w600, color: ThemeHelper.of(context).textSecondary)),
          SizedBox(height: 8.h),
          Text(subtitle, style: TextStyle(color: ThemeHelper.of(context).textSecondary), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildOrganizerRow(String organizerId, String organizerName) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        children: [
          Icon(Icons.admin_panel_settings, size: 18.sp, color: AppTheme.primaryOrange),
          SizedBox(width: 12.w),
          Expanded(child: Text('Organizer', style: TextStyle(color: ThemeHelper.of(context).textSecondary))),
          GestureDetector(
            onTap: () => _navigateToOrganizerProfile(organizerId),
            child: Text(
              organizerName.isNotEmpty ? organizerName : 'Unknown',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryOrange,
              ),
            ),
          ),
        ],
      ),
    );
  }

void _navigateToOrganizerProfile(String organizerId) async {
    try {
      final user = await FirebaseDataService.instance.getUserById(organizerId);
      if (user != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlayerProfileScreen(player: user),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load organizer profile')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        children: [
          Icon(icon, size: 18.sp, color: AppTheme.primaryOrange),
          SizedBox(width: 12.w),
          Expanded(child: Text(label, style: TextStyle(color: ThemeHelper.of(context).textSecondary))),
          Text(value, style: TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'live':
      case 'ongoing':
        return const Color(0xFF00C853);
      case 'upcoming':
        return const Color(0xFF2979FF);
      case 'completed':
        return const Color(0xFF607D8B);
      default:
        return AppTheme.primaryOrange;
    }
  }

  Color _getFixtureStatusColor(String status) {
    switch (status) {
      case 'completed':
        return Colors.green;
      case 'live':
        return Colors.red;
      case 'scheduled':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }



  void _showTeamSquad(TeamModel team) {
    final th = ThemeHelper.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) => Container(
        height: MediaQuery.of(modalContext).size.height * 0.78,
        decoration: BoxDecoration(
          color: th.cardBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          children: [
            // Drag handle
            Container(
              margin: EdgeInsets.only(top: 10.h, bottom: 6.h),
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: th.dividerColor?.withOpacity(0.6) ?? Colors.grey.withOpacity(0.4),
                borderRadius: BorderRadius.circular(2.r),
              ),
            ),

            // Header with TeamLogoWidget
            Container(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 14.h),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: th.dividerColor?.withOpacity(0.4) ?? Colors.grey.withOpacity(0.2),
                    width: 0.8,
                  ),
                ),
              ),
              child: Row(
                children: [
                  TeamLogoWidget(
                    teamName: team.name,
                    logoUrl: team.logoUrl,
                    size: 46.sp,
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          team.name,
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w800,
                            color: th.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 3.h),
                        Row(
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryOrange.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(6.r),
                              ),
                              child: Text(
                                ' Players',
                                style: TextStyle(
                                  color: AppTheme.primaryOrange,
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(width: 8.w),
                            InkWell(
                              onTap: () {
                                Navigator.pop(modalContext);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => TeamDetailsScreen(team: team)),
                                );
                              },
                              child: Row(
                                children: [
                                  Text(
                                    'Full Profile',
                                    style: TextStyle(
                                      color: th.textSecondary,
                                      fontSize: 11.sp,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Icon(Icons.chevron_right_rounded, size: 14.sp, color: th.textSecondary),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 20.sp, color: th.textSecondary),
                    onPressed: () => Navigator.pop(modalContext),
                  ),
                ],
              ),
            ),
            
            // Player List
            Expanded(
              child: team.players.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.groups_outlined, size: 42.sp, color: th.textSecondary),
                          SizedBox(height: 8.h),
                          Text(
                            'No players in squad yet',
                            style: TextStyle(fontSize: 13.sp, color: th.textSecondary, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                      itemCount: team.players.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        thickness: 0.6,
                        color: th.dividerColor?.withOpacity(0.35) ?? Colors.grey.withOpacity(0.2),
                      ),
                      itemBuilder: (context, index) {
                        final player = team.players[index];
                        final isWicketKeeper = player.role.toLowerCase().contains('wicket keeper') || player.role.toLowerCase().contains('wk');
                        final roleName = player.role.isNotEmpty ? player.role : 'Player';
                        
                        return Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.h),
                          child: Row(
                            children: [
                              // Avatar
                              PlayerAvatarWidget(
                                profileImageUrl: player.profileImageUrl,
                                playerId: player.userId,
                                playerName: player.name,
                                size: 36.sp,
                                enableProfileView: true,
                              ),
                              SizedBox(width: 10.w),

                              // Name + badges
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            player.name,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.sp,
                                              color: th.textPrimary,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (player.isCaptain) ...[
                                          SizedBox(width: 6.w),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                                            decoration: BoxDecoration(
                                              color: Colors.amber[800],
                                              borderRadius: BorderRadius.circular(4.r),
                                            ),
                                            child: Text('C', style: TextStyle(color: Colors.white, fontSize: 9.sp, fontWeight: FontWeight.w900)),
                                          ),
                                        ],
                                        if (player.isViceCaptain) ...[
                                          SizedBox(width: 5.w),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                                            decoration: BoxDecoration(
                                              color: Colors.blue[700],
                                              borderRadius: BorderRadius.circular(4.r),
                                            ),
                                            child: Text('VC', style: TextStyle(color: Colors.white, fontSize: 9.sp, fontWeight: FontWeight.w900)),
                                          ),
                                        ],
                                        if (isWicketKeeper) ...[
                                          SizedBox(width: 5.w),
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF2E7D32),
                                              borderRadius: BorderRadius.circular(4.r),
                                            ),
                                            child: Text('WK', style: TextStyle(color: Colors.white, fontSize: 9.sp, fontWeight: FontWeight.w900)),
                                          ),
                                        ],
                                      ],
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      roleName,
                                      style: TextStyle(
                                        color: th.textSecondary,
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),

            // Add Player to Squad button (for organizers)
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 16.h),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    _showAddPlayerToTournamentTeamDialog(context, team);
                  },
                  icon: Icon(Icons.person_add_rounded, size: 18.sp),
                  label: Text('Add Player to Squad', style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryOrange,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: 12.h),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddPlayerToTournamentTeamDialog(BuildContext parentContext, TeamModel team) {
    final searchController = TextEditingController();
    final nameController = TextEditingController();
    final mobileController = TextEditingController();
    String selectedRole = 'Batsman';
    String? lookedUpUserId;
    bool isLookingUp = false;

    showDialog(
      context: parentContext,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> lookupPlayer() async {
            final query = searchController.text.trim();
            if (query.isEmpty) return;

            setDialogState(() => isLookingUp = true);
            lookedUpUserId = null;

            try {
              final result = await PlayerSearchService.instance.searchPlayer(query);
              if (!ctx.mounted) return;
              if (result.isSuccess && result.player != null) {
                final user = result.player!;
                nameController.text = user.name;
                lookedUpUserId = user.uid;
                searchController.text = user.spPId;
                if (['Batsman', 'Bowler', 'All-rounder', 'Wicket Keeper'].contains(user.role)) {
                  selectedRole = user.role;
                }
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(content: Text('✅ Found: ${user.name} (${user.spPId})'), backgroundColor: Colors.green),
                  );
                }
              } else {
                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(content: Text('❌ ${result.errorMessage ?? "No registered player found"}'), backgroundColor: Colors.orange),
                  );
                }
              }
            } catch (e) {
              if (parentContext.mounted) {
                ScaffoldMessenger.of(parentContext).showSnackBar(
                  SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                );
              }
            } finally {
              if (ctx.mounted) {
                setDialogState(() => isLookingUp = false);
              }
            }
          }

          return AlertDialog(
            title: Text('Add Player to ${team.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchController,
                          decoration: const InputDecoration(
                            labelText: 'SPP ID or Mobile Number',
                            hintText: 'Enter SPP ID or mobile number',
                          ),
                          onSubmitted: (_) => lookupPlayer(),
                        ),
                      ),
                      IconButton(
                        icon: isLookingUp
                            ? SizedBox(width: 16.w, height: 16.h, child: const CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.search, color: Colors.orange),
                        onPressed: isLookingUp ? null : lookupPlayer,
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'Player Name', hintText: 'Enter player name'),
                  ),
                  SizedBox(height: 12.h),
                  TextField(
                    controller: mobileController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile Number (Optional)', hintText: 'Enter mobile number'),
                  ),
                  SizedBox(height: 12.h),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: ['Batsman', 'Bowler', 'All-rounder', 'Wicket Keeper']
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (val) => setDialogState(() => selectedRole = val ?? 'Batsman'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final name = nameController.text.trim();
                  if (name.isEmpty) {
                    ScaffoldMessenger.of(parentContext).showSnackBar(
                      const SnackBar(content: Text('Please enter player name')),
                    );
                    return;
                  }

                  final spPId = searchController.text.trim().toUpperCase();
                  final mobile = mobileController.text.trim();

                  // Duplicate check
                  final isDuplicate = team.players.any((p) {
                    if (lookedUpUserId != null && p.userId == lookedUpUserId) return true;
                    if (spPId.isNotEmpty && p.spPId.isNotEmpty && p.spPId.toUpperCase() == spPId) return true;
                    if (mobile.isNotEmpty && p.mobileNumber.isNotEmpty && p.mobileNumber == mobile) return true;
                    return false;
                  });

                  if (isDuplicate) {
                    ScaffoldMessenger.of(parentContext).showSnackBar(
                      const SnackBar(content: Text('Player is already in this team'), backgroundColor: Colors.orange),
                    );
                    return;
                  }

                  final newPlayer = TeamPlayer(
                    userId: lookedUpUserId ?? 'manual_${DateTime.now().millisecondsSinceEpoch}',
                    spPId: spPId,
                    name: name,
                    mobileNumber: mobile,
                    role: selectedRole,
                    isRegistered: lookedUpUserId != null,
                  );

                  final success = await FirebaseDataService.instance.addPlayerToTeam(team.id, newPlayer);
                  if (success) {
                    team.players.add(newPlayer);
                    if (parentContext.mounted) {
                      Navigator.pop(dialogCtx);
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        SnackBar(content: Text('✅ Added ${newPlayer.name} to ${team.name}'), backgroundColor: Colors.green),
                      );
                    }
                  } else {
                    if (parentContext.mounted) {
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        const SnackBar(content: Text('Failed to add player')),
                      );
                    }
                  }
                },
                child: const Text('Add Player'),
              ),
            ],
          );
        },
      ),
    );
  }

  String _formatDate(DateTime date) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  /// Get display name for tournament category
  String _getCategoryDisplayName(String category) {
    switch (category) {
      case 'open':
        return 'Open Tournament';
      case 'corporate':
        return 'Corporate League';
      case 'box_cricket':
        return 'Box Cricket';
      case 'series':
        return 'Series';
      case 'community':
        return 'Community Tournament';
      default:
        return category.toUpperCase();
    }
  }
}

// ==================== ANIMATED TOURNAMENT HEADER ====================
class _AnimatedTournamentHeader extends StatefulWidget {
  final String tournamentName;
  final String location;
  final String status;
  final int teamsCount;
  final int maxTeams;
  final int views;
  final String? bannerUrl;

  const _AnimatedTournamentHeader({
    required this.tournamentName,
    required this.location,
    required this.status,
    required this.teamsCount,
    required this.maxTeams,
    required this.views,
    this.bannerUrl,
  });

  @override
  State<_AnimatedTournamentHeader> createState() => _AnimatedTournamentHeaderState();
}

class _AnimatedTournamentHeaderState extends State<_AnimatedTournamentHeader>
    with TickerProviderStateMixin {
  late AnimationController _floatController;
  late AnimationController _shimmerController;
  late AnimationController _pulseController;
  late Animation<double> _floatAnimation;
  late Animation<double> _shimmerAnimation;
  late Animation<double> _pulseAnimation;

  ImageProvider? _bannerImageProvider;

  @override
  void initState() {
    super.initState();
    _initImageProvider();
    
    // Floating animation for cricket balls
    _floatController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat(reverse: true);
    _floatAnimation = Tween<double>(begin: -8, end: 8).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );

    // Shimmer animation for gradient effect
    _shimmerController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
    _shimmerAnimation = Tween<double>(begin: -1.0, end: 2.0).animate(
      CurvedAnimation(parent: _shimmerController, curve: Curves.easeInOut),
    );

    // Pulse animation for status badge
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _initImageProvider() {
    if (widget.bannerUrl != null && widget.bannerUrl!.isNotEmpty) {
      if (widget.bannerUrl!.startsWith('data:image')) {
        try {
          final base64String = widget.bannerUrl!.split(',').last;
          _bannerImageProvider = MemoryImage(base64Decode(base64String));
        } catch (e) {
          _bannerImageProvider = const AssetImage('assets/images/placeholder.png');
        }
      } else {
        _bannerImageProvider = NetworkImage(widget.bannerUrl!);
      }
    } else {
      _bannerImageProvider = null;
    }
  }

  @override
  void didUpdateWidget(_AnimatedTournamentHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bannerUrl != widget.bannerUrl) {
      _initImageProvider();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    _shimmerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gradientColors = isDark
        ? const [
            Color(0xFFD9531E),
            Color(0xFFA8330A),
            Color(0xFF6D1D04),
          ]
        : const [
            Color(0xFFFF823A),
            Color(0xFFF25218),
            Color(0xFFC43106),
          ];

    return Stack(
      fit: StackFit.expand,
      children: [
        // Background: Custom image OR animated gradient
        if (_bannerImageProvider != null) ...[
          // Custom banner image background
          Container(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: _bannerImageProvider!,
                fit: BoxFit.cover,
              ),
            ),
          ),
          // Contrast scrim favoring the left/bottom overlay text while keeping right-side artwork vivid
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.48),
                  Colors.black.withValues(alpha: 0.25),
                  Colors.black.withValues(alpha: 0.68),
                ],
              ),
            ),
          ),
        ] else ...[
          // Stadium-orange animated gradient background
          AnimatedBuilder(
            animation: _shimmerController,
            builder: (context, child) {
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradientColors,
                    stops: [
                      0.0,
                      0.52 + (_shimmerAnimation.value * 0.08).clamp(-0.15, 0.15),
                      1.0,
                    ],
                  ),
                ),
              );
            },
          ),
          // Warm stadium spotlight & concentric boundary rings (only without banner)
          Positioned.fill(
            child: CustomPaint(
              painter: _CirclePatternPainter(),
            ),
          ),
        ],

        // Floating Cricket Icons
        AnimatedBuilder(
          animation: _floatAnimation,
          builder: (context, child) {
            return Stack(
              children: [
                Positioned(
                  top: 30.h + _floatAnimation.value,
                  right: 20.w,
                  child: _buildFloatingIcon(Icons.sports_cricket, 40, 0.14),
                ),
                Positioned(
                  top: 82.h + (_floatAnimation.value * -0.7),
                  right: 80.w,
                  child: _buildFloatingIcon(Icons.sports_cricket, 24, 0.10),
                ),
                Positioned(
                  top: 56.h + (_floatAnimation.value * 0.5),
                  left: 30.w,
                  child: _buildFloatingIcon(Icons.emoji_events, 28, 0.11),
                ),
                Positioned(
                  bottom: 100.h + (_floatAnimation.value * -0.8),
                  left: 60.w,
                  child: _buildFloatingIcon(Icons.sports_cricket, 20, 0.08),
                ),
              ],
            );
          },
        ),

        // Content
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16.w, 56.h, 16.w, 72),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Status, Teams & Views Row
                Wrap(
                  spacing: 8.w,
                  runSpacing: 6.h,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Status Badge with Pulse Animation
                    ScaleTransition(
                      scale: widget.status == 'live'
                          ? _pulseAnimation
                          : const AlwaysStoppedAnimation(1.0),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 11.w,
                          vertical: 5.h,
                        ),
                        decoration: BoxDecoration(
                          color: _getStatusColor(widget.status),
                          borderRadius: BorderRadius.circular(100.r),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _getStatusColor(widget.status)
                                  .withValues(alpha: 0.45),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.status == 'live')
                              Container(
                                width: 7.w,
                                height: 7.w,
                                margin: EdgeInsets.only(right: 6.w),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Text(
                              widget.status.toUpperCase(),
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5.sp,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Teams Chip
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 5.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(100.r),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            color: Colors.white,
                            size: 13.5.sp,
                          ),
                          SizedBox(width: 5.w),
                          Text(
                            widget.maxTeams > 0
                                ? '${widget.teamsCount}/${widget.maxTeams} Teams'
                                : '${widget.teamsCount} Teams',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Views Pill
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 5.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(100.r),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_rounded,
                            color: Colors.white,
                            size: 13.5.sp,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            '${widget.views}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10.h),

                // Tournament Name
                Text(
                  widget.tournamentName,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22.sp,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                    shadows: const [
                      Shadow(
                        color: Colors.black45,
                        offset: Offset(0, 2),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 10.h),

                // Location Row (Tappable glass chip)
                InkWell(
                  onTap: () {
                    if (widget.location.isNotEmpty) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GroundProfileScreen(
                            groundName: widget.location,
                            location: widget.location,
                          ),
                        ),
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(100.r),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      vertical: 6.h,
                      horizontal: 10.w,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(100.r),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          color: Colors.white,
                          size: 14.sp,
                        ),
                        SizedBox(width: 6.w),
                        Flexible(
                          child: Text(
                            widget.location.isNotEmpty
                                ? widget.location
                                : 'Location TBA',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5.sp,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 4.w),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white70,
                          size: 16.sp,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingIcon(IconData icon, double size, double opacity) {
    return Icon(
      icon,
      size: size,
      color: Colors.white.withValues(alpha: opacity),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'live':
        return Colors.green;
      case 'upcoming':
        return Colors.blue;
      case 'completed':
        return Colors.grey;
      case 'registration':
        return Colors.purple;
      default:
        return Colors.orange;
    }
  }
}

// Custom Painter for stadium floodlight & decorative boundary ring pattern
class _CirclePatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final spotlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.8, -0.75),
        radius: 0.9,
        colors: [
          const Color(0xFFFFC178).withValues(alpha: 0.24),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, spotlightPaint);

    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.2),
      60,
      paint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.2),
      98,
      paint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.2),
      138,
      paint..color = Colors.white.withValues(alpha: 0.05),
    );
    canvas.drawCircle(
      Offset(size.width * 0.1, size.height * 0.72),
      42,
      paint..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.drawCircle(
      Offset(size.width * 0.1, size.height * 0.72),
      68,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Helper class to calculate MVP scores
class _MvpCandidate {
  final String playerId;
  final String name;
  final String teamName;
  int runs = 0;
  int wickets = 0;
  int sixes = 0;
  int fours = 0;
  int matches = 0;

  _MvpCandidate(this.playerId, this.name, this.teamName);

  /// MVP Score: runs + (wickets × 25) + (sixes × 6) + (fours × 4)
  int get mvpScore => runs + (wickets * 25) + (sixes * 6) + (fours * 4);
}
