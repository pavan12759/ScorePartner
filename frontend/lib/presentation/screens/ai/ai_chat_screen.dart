import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/ai_action_handler.dart';
import '../../../data/models/ai_models.dart';
import '../../providers/ai_provider.dart';
import '../../widgets/ai/ai_message_bubble.dart';
import '../../widgets/ai/ai_quick_prompts.dart';
import '../../widgets/ai/ai_match_card.dart';
import '../../widgets/ai/ai_player_card.dart';
import '../../widgets/ai/ai_team_card.dart';
import '../../widgets/ai/ai_tournament_card.dart';
import '../../widgets/ai/ai_news_card.dart';

/// ScorePartner AI Chat Screen — Modern tech workspace UI.
class AIChatScreen extends StatefulWidget {
  const AIChatScreen({super.key});

  @override
  State<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends State<AIChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  bool _isInputFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) {
        setState(() => _isInputFocused = _focusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendMessage(AIProvider provider) {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    _textController.clear();
    provider.sendMessage(text);

    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 200,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onQuickPrompt(AIProvider provider, String prompt) {
    _textController.text = prompt;
    _sendMessage(provider);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg =
        isDark ? const Color(0xFF0A0D18) : const Color(0xFFF6F7FB);

    return ChangeNotifierProvider(
      create: (_) => AIProvider(),
      child: Consumer<AIProvider>(
        builder: (context, aiProvider, _) {
          return Scaffold(
            backgroundColor: scaffoldBg,
            appBar: _buildAppBar(context, aiProvider, isDark),
            body: Stack(
              children: [
                _buildAmbientMesh(isDark),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        Expanded(
                          child: aiProvider.hasMessages
                              ? _buildMessageList(aiProvider, isDark)
                              : SingleChildScrollView(
                                  child: AIQuickPrompts(
                                    onPromptTap: (prompt) =>
                                        _onQuickPrompt(aiProvider, prompt),
                                  ),
                                ),
                        ),
                        _buildInputArea(context, aiProvider, isDark),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAmbientMesh(bool isDark) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: -80.h,
            right: -60.w,
            child: Container(
              width: 240.w,
              height: 240.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF7C3AED)
                        .withValues(alpha: isDark ? 0.16 : 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 40.h,
            left: -70.w,
            child: Container(
              width: 220.w,
              height: 220.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.primaryOrange
                        .withValues(alpha: isDark ? 0.14 : 0.07),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
      BuildContext context, AIProvider aiProvider, bool isDark) {
    final surface = isDark ? const Color(0xFF0F1324) : Colors.white;
    return AppBar(
      backgroundColor: surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      leading: IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new_rounded,
          color: isDark ? Colors.white : const Color(0xFF111827),
          size: 19.sp,
        ),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34.w,
            height: 34.w,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF6B00), Color(0xFF7C3AED)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(11.r),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 18.sp,
            ),
          ),
          SizedBox(width: 10.w),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'ScorePartner AI',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color:
                              isDark ? Colors.white : const Color(0xFF111827),
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.5.h),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFF6B00), Color(0xFF7C3AED)],
                        ),
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Text(
                        'PRO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8.5.sp,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.w,
                      height: 6.w,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    SizedBox(width: 5.w),
                    Flexible(
                      child: Text(
                        'Ask anything • AI Assistant',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white54 : Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (aiProvider.hasMessages)
          Padding(
            padding: EdgeInsets.only(right: 8.w),
            child: IconButton(
              icon: Container(
                padding: EdgeInsets.all(6.w),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  Icons.restart_alt_rounded,
                  color: isDark ? Colors.white70 : Colors.black87,
                  size: 19.sp,
                ),
              ),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('New Conversation'),
                    content: const Text(
                        'Start a fresh conversation? Current chat will be cleared.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          aiProvider.clearConversation();
                          Navigator.pop(ctx);
                        },
                        child: Text(
                          'Clear',
                          style: TextStyle(color: AppTheme.primaryOrange),
                        ),
                      ),
                    ],
                  ),
                );
              },
              tooltip: 'New conversation',
            ),
          ),
      ],
    );
  }

  Widget _buildMessageList(AIProvider aiProvider, bool isDark) {
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 16.h),
      itemCount: aiProvider.messages.length,
      itemBuilder: (context, index) {
        final message = aiProvider.messages[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AIMessageBubble(message: message),
            if (message.isAssistant && message.hasEntities)
              Padding(
                padding: EdgeInsets.only(left: 39.w),
                child: Column(
                  children: (message.entities ?? []).map((entity) {
                    return _buildEntityCard(context, entity);
                  }).toList(),
                ),
              ),
            if (message.error != null)
              Padding(
                padding: EdgeInsets.only(left: 39.w, bottom: 10.h),
                child: TextButton.icon(
                  onPressed: () => aiProvider.retryLast(),
                  icon: Icon(Icons.refresh_rounded, size: 15.sp),
                  label: Text(
                    'Retry',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primaryOrange,
                    backgroundColor:
                        AppTheme.primaryOrange.withValues(alpha: 0.10),
                    padding:
                        EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildEntityCard(BuildContext context, AIEntity entity) {
    final action = AIAction(
      type: 'open_${entity.type}',
      entityId: entity.id,
      label: '',
    );

    switch (entity.type) {
      case 'match':
        return AIMatchCard(
          entity: entity,
          onTap: () => AIActionHandler.handleAction(context, action),
        );
      case 'player':
        return AIPlayerCard(
          entity: entity,
          onTap: () => AIActionHandler.handleAction(context, action),
        );
      case 'team':
        return AITeamCard(
          entity: entity,
          onTap: () => AIActionHandler.handleAction(context, action),
        );
      case 'tournament':
        return AITournamentCard(
          entity: entity,
          onTap: () => AIActionHandler.handleAction(context, action),
        );
      case 'news':
        return AINewsCard(
          entity: entity,
          onTap: () => AIActionHandler.handleAction(context, action),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildInputArea(
      BuildContext context, AIProvider aiProvider, bool isDark) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final capsuleBg = isDark ? const Color(0xFF15192B) : Colors.white;
    final borderColor = _isInputFocused
        ? AppTheme.primaryOrange.withValues(alpha: 0.75)
        : (isDark
            ? const Color(0xFF2B3252)
            : const Color(0xFFE2E6F0));

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, bottomPad > 0 ? 6.h : 12.h),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.fromLTRB(14.w, 5.h, 6.w, 5.h),
          decoration: BoxDecoration(
            color: capsuleBg,
            borderRadius: BorderRadius.circular(28.r),
            border: Border.all(
              color: borderColor,
              width: _isInputFocused ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: _isInputFocused
                    ? AppTheme.primaryOrange.withValues(alpha: 0.16)
                    : (isDark
                        ? Colors.black.withValues(alpha: 0.35)
                        : const Color(0xFF1C2541).withValues(alpha: 0.08)),
                blurRadius: _isInputFocused ? 20 : 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: 10.h, right: 8.w),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 18.sp,
                  color: _isInputFocused
                      ? AppTheme.primaryOrange
                      : (isDark ? Colors.white38 : Colors.grey.shade400),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  maxLines: 4,
                  minLines: 1,
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: isDark ? Colors.white : const Color(0xFF111827),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Ask anything — coding, GK, cricket...',
                    hintStyle: TextStyle(
                      fontSize: 13.sp,
                      color: isDark ? Colors.white38 : Colors.grey.shade400,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 10.h),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _sendMessage(aiProvider),
                ),
              ),
              SizedBox(width: 6.w),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap:
                      aiProvider.isLoading ? null : () => _sendMessage(aiProvider),
                  borderRadius: BorderRadius.circular(24.r),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 40.w,
                    height: 40.w,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: aiProvider.isLoading
                          ? null
                          : const LinearGradient(
                              colors: [Color(0xFFFF6B00), Color(0xFF7C3AED)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                      color: aiProvider.isLoading
                          ? (isDark ? Colors.white12 : Colors.grey.shade300)
                          : null,
                      boxShadow: aiProvider.isLoading
                          ? null
                          : [
                              BoxShadow(
                                color: AppTheme.primaryOrange
                                    .withValues(alpha: 0.30),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                    ),
                    alignment: Alignment.center,
                    child: aiProvider.isLoading
                        ? SizedBox(
                            width: 18.w,
                            height: 18.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            Icons.arrow_upward_rounded,
                            color: Colors.white,
                            size: 20.sp,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
