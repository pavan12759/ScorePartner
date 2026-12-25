
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../data/models/match_model.dart';
import '../../../data/services/firebase_data_service.dart';
import '../../providers/scoring_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/dialogs/manage_access_dialog.dart';
import 'tabs/match_scoring_tab.dart';
import 'tabs/scoring_theme.dart';
import '../../widgets/state/scorepartner_skeleton.dart';
import '../../widgets/state/scorepartner_empty_state.dart';
import '../../widgets/state/scorepartner_error_state.dart';
import 'package:scorepatner/core/constants/app_constants.dart';
import 'package:scorepatner/core/theme/app_theme.dart';

class LiveScoringScreen extends StatelessWidget {
  final String matchId;

  const LiveScoringScreen({super.key, required this.matchId});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ScoringProvider()
        ..initializeSocket()
        ..joinMatch(matchId),
      child: ListenableBuilder(
        listenable: ScoringThemeController.instance,
        builder: (context, _) {
          final scoringTheme = ScoringThemeController.instance.current;
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: scoringTheme.backgroundGradient,
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              image: scoringTheme.useStadiumBackdrop
                  ? DecorationImage(
                      image: const NetworkImage(
                        'https://images.unsplash.com/photo-1540747913346-19e32dc3e97e?q=80&w=2000&auto=format&fit=crop',
                      ),
                      fit: BoxFit.cover,
                      onError: (_, _) {},
                      colorFilter: ColorFilter.mode(
                        scoringTheme.backdropOverlayColor,
                        BlendMode.srcOver,
                      ),
                    )
                  : null,
            ),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                foregroundColor: scoringTheme.appBarIconColor,
                iconTheme: IconThemeData(color: scoringTheme.appBarIconColor),
                elevation: 0,
                leading: IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios,
                    size: 20.sp,
                    color: scoringTheme.appBarIconColor,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'LIVE SCORING',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: scoringTheme.appBarTitleColor,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Container(
                      width: 8.w,
                      height: 8.h,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFFF3B30),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF3B30).withOpacity(0.6),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                centerTitle: true,
                actions: [
                  IconButton(
                    icon: Icon(
                      Icons.palette_outlined,
                      color: scoringTheme.appBarIconColor,
                    ),
                    tooltip: 'Scoring Theme',
                    onPressed: () => showScoringThemePickerSheet(context),
                  ),
                  StreamBuilder<MatchModel?>(
                    stream: FirebaseDataService.instance.streamMatch(matchId),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const SizedBox.shrink();
                      final match = snapshot.data!;
                      final currentUser = FirebaseAuth.instance.currentUser;
                      final shareText =
                          'Check out this live match on ScorePartner: ${match.team1Name} vs ${match.team2Name}!\n\nLive Score: ${AppConstants.matchUrl(match.id)}';

                      if (currentUser != null &&
                          (match.createdBy == currentUser.uid ||
                              match.adminIds.contains(currentUser.uid))) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.person_add_alt_1,
                                color: scoringTheme.appBarIconColor,
                              ),
                              tooltip: 'Manage Access',
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (context) =>
                                      ManageAccessDialog(match: match),
                                );
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.share,
                                color: scoringTheme.appBarIconColor,
                              ),
                              tooltip: 'Share Match',
                              onPressed: () => Share.share(shareText),
                            ),
                          ],
                        );
                      }

                      return IconButton(
                        icon: Icon(
                          Icons.share,
                          color: scoringTheme.appBarIconColor,
                        ),
                        tooltip: 'Share Match',
                        onPressed: () => Share.share(shareText),
                      );
                    },
                  ),
                ],
              ),
              body: StreamBuilder<MatchModel?>(
                stream: FirebaseDataService.instance.streamMatch(matchId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.all(24.w),
                        child: ScorePartnerSkeleton(
                          width: double.infinity,
                          height: 300.h,
                          borderRadius: 16.r,
                        ),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Card(
                        margin: EdgeInsets.all(24.w),
                        color: ThemeHelper.of(context).cardBg,
                        child: ScorePartnerErrorState(
                          message: snapshot.error.toString(),
                        ),
                      ),
                    );
                  }

                  if (!snapshot.hasData || snapshot.data == null) {
                    return Center(
                      child: Card(
                        margin: EdgeInsets.all(24.w),
                        color: ThemeHelper.of(context).cardBg,
                        child: ScorePartnerEmptyState(
                          title: 'Match not found',
                          description:
                              'This match may have been deleted or is unavailable.',
                          icon: Icons.sports_cricket,
                        ),
                      ),
                    );
                  }

                  final match = snapshot.data!;

                  return MatchScoringTab(match: match);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
