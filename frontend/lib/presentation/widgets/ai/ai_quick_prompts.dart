import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';

/// Next-gen Bento starter screen for ScorePartner AI chat.
class AIQuickPrompts extends StatelessWidget {
  final void Function(String prompt) onPromptTap;

  const AIQuickPrompts({super.key, required this.onPromptTap});

  static const List<_QuickPrompt> _prompts = [
    _QuickPrompt(
      tag: 'LIVE DATA',
      icon: Icons.sports_cricket_rounded,
      text: "Show today's matches",
      accent: Color(0xFFFF6B00),
    ),
    _QuickPrompt(
      tag: 'TOURNAMENTS',
      icon: Icons.emoji_events_rounded,
      text: 'Show my tournaments',
      accent: Color(0xFFF59E0B),
    ),
    _QuickPrompt(
      tag: 'CRICKET NEWS',
      icon: Icons.bolt_rounded,
      text: 'Latest cricket news',
      accent: Color(0xFFEC4899),
    ),
    _QuickPrompt(
      tag: 'CODE LAB',
      icon: Icons.code_rounded,
      text: 'Explain binary search in Python',
      accent: Color(0xFF6366F1),
    ),
    _QuickPrompt(
      tag: 'ASK ANYTHING',
      icon: Icons.psychology_alt_rounded,
      text: 'Tips to boost daily focus',
      accent: Color(0xFF06B6D4),
    ),
    _QuickPrompt(
      tag: 'RULES & LOGIC',
      icon: Icons.menu_book_rounded,
      text: 'Explain DLS rule',
      accent: Color(0xFF10B981),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 18.h),
      child: Column(
        children: [
          SizedBox(height: 10.h),

          // Glowing Neural AI Core Orb
          Container(
            width: 78.w,
            height: 78.w,
            padding: EdgeInsets.all(4.w),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  const Color(0xFFFF6B00).withValues(alpha: 0.35),
                  const Color(0xFF7C3AED).withValues(alpha: 0.35),
                  const Color(0xFF06B6D4).withValues(alpha: 0.30),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                  blurRadius: 26,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: AppTheme.primaryOrange.withValues(alpha: 0.22),
                  blurRadius: 22,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    Color(0xFFFF6B00),
                    Color(0xFFE11D48),
                    Color(0xFF7C3AED),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 34.sp,
              ),
            ),
          ),

          SizedBox(height: 16.h),

          // Gen-Z Gradient Mode Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : const Color(0xFF7C3AED).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(100.r),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : const Color(0xFF7C3AED).withValues(alpha: 0.22),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7.w,
                  height: 7.w,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF10B981),
                  ),
                ),
                SizedBox(width: 6.w),
                Flexible(
                  child: Text(
                    'NEXT-GEN AI • CHAT • CODE • CRICKET',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5.sp,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: isDark
                          ? const Color(0xFFC4B5FD)
                          : const Color(0xFF5B21B6),
                    ),
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 12.h),

          Text(
            'Ask ScorePartner AI',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 23.sp,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: isDark ? Colors.white : const Color(0xFF111827),
            ),
          ),

          SizedBox(height: 6.h),

          Text(
            'Your all-in-one AI & cricket assistant — ask anything from coding & general Q&A to live ScorePartner stats.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5.sp,
              height: 1.45,
              color: isDark ? Colors.white60 : const Color(0xFF6B7280),
            ),
          ),

          SizedBox(height: 22.h),

          // Responsive Bento Starter Cards
          LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final twoCols = maxW >= 340;
              final cardWidth = twoCols ? (maxW - 10.w) / 2 : maxW;

              return Wrap(
                spacing: 10.w,
                runSpacing: 10.h,
                children: _prompts.map((prompt) {
                  return SizedBox(
                    width: cardWidth,
                    child: _buildBentoPromptCard(context, prompt, isDark),
                  );
                }).toList(),
              );
            },
          ),

          SizedBox(height: 18.h),
        ],
      ),
    );
  }

  Widget _buildBentoPromptCard(
    BuildContext context,
    _QuickPrompt prompt,
    bool isDark,
  ) {
    final cardBg = isDark ? const Color(0xFF15192B) : Colors.white;
    final borderColor = isDark
        ? prompt.accent.withValues(alpha: 0.25)
        : const Color(0xFFE5E7EB);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onPromptTap(prompt.text),
        borderRadius: BorderRadius.circular(16.r),
        child: Container(
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.22)
                    : prompt.accent.withValues(alpha: 0.06),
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
                  Container(
                    padding: EdgeInsets.all(6.w),
                    decoration: BoxDecoration(
                      color: prompt.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9.r),
                    ),
                    child: Icon(
                      prompt.icon,
                      size: 15.sp,
                      color: prompt.accent,
                    ),
                  ),
                  SizedBox(width: 7.w),
                  Expanded(
                    child: Text(
                      prompt.tag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: prompt.accent,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.north_east_rounded,
                    size: 13.sp,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ],
              ),
              SizedBox(height: 8.h),
              Text(
                prompt.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: isDark ? Colors.white : const Color(0xFF1F2937),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPrompt {
  final String tag;
  final IconData icon;
  final String text;
  final Color accent;

  const _QuickPrompt({
    required this.tag,
    required this.icon,
    required this.text,
    required this.accent,
  });
}
