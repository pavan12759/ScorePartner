import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/ai_models.dart';

/// Next-gen AI chat message bubble supporting Markdown formatting, code blocks,
/// and one-tap copy.
class AIMessageBubble extends StatelessWidget {
  final AIMessage message;

  const AIMessageBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    if (message.isLoading) {
      return _buildLoadingBubble(context);
    }
    if (message.error != null) {
      return _buildErrorBubble(context);
    }
    return message.isUser
        ? _buildUserBubble(context)
        : _buildAssistantBubble(context);
  }

  Widget _buildUserBubble(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 285.w),
        child: Container(
          margin: EdgeInsets.only(bottom: 14.h, left: 44.w),
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF7A1A), Color(0xFFFF4D00)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20.r),
              topRight: Radius.circular(20.r),
              bottomLeft: Radius.circular(20.r),
              bottomRight: Radius.circular(6.r),
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            message.content,
            style: TextStyle(
              color: Colors.white,
              fontSize: 14.sp,
              fontWeight: FontWeight.w500,
              height: 1.42,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantBubble(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor =
        isDark ? const Color(0xFF15192B) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF2B3252)
        : const Color(0xFFE6E9F2);
    final baseStyle = TextStyle(
      color: isDark ? const Color(0xFFF3F5FC) : const Color(0xFF171A26),
      fontSize: 14.sp,
      height: 1.52,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: 520.w),
        margin: EdgeInsets.only(bottom: 14.h, right: 20.w),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildCoreAvatar(),
            SizedBox(width: 9.w),
            Flexible(
              child: Container(
                padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 9.h),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(6.r),
                    topRight: Radius.circular(20.r),
                    bottomLeft: Radius.circular(20.r),
                    bottomRight: Radius.circular(20.r),
                  ),
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.25)
                          : const Color(0xFF1C2541).withValues(alpha: 0.06),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildRichBody(message.content, baseStyle, isDark),
                    if (message.content.trim().isNotEmpty) ...[
                      SizedBox(height: 8.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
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
                              Text(
                                'SP AI',
                                style: TextStyle(
                                  fontSize: 9.5.sp,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.black38,
                                ),
                              ),
                            ],
                          ),
                          _CopyAnswerButton(
                            textToCopy: message.content,
                            isDark: isDark,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoreAvatar() {
    return Container(
      width: 30.w,
      height: 30.w,
      margin: EdgeInsets.only(top: 2.h),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF6B00), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10.r),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        color: Colors.white,
        size: 16.sp,
      ),
    );
  }

  Widget _buildLoadingBubble(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: 14.h, right: 32.w),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildCoreAvatar(),
            SizedBox(width: 9.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 15.w, vertical: 12.h),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF15192B) : Colors.white,
                borderRadius: BorderRadius.circular(18.r),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF2B3252)
                      : const Color(0xFFE6E9F2),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const _ThinkingPulseRow(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBubble(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: 310.w),
        margin: EdgeInsets.only(bottom: 12.h, right: 32.w),
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF2A1419)
              : Colors.red.shade50,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isDark
                ? Colors.redAccent.withValues(alpha: 0.4)
                : Colors.red.shade200,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.bolt_rounded, color: Colors.redAccent, size: 18.sp),
            SizedBox(width: 8.w),
            Expanded(
              child: Text(
                message.error ?? 'Something went wrong',
                style: TextStyle(
                  color: isDark ? Colors.red.shade200 : Colors.red.shade700,
                  fontSize: 13.sp,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Splits optional fenced ```code``` blocks from normal prose and formats each.
  Widget _buildRichBody(String rawText, TextStyle baseStyle, bool isDark) {
    final codeBlockRegex = RegExp(r'```(?:[a-zA-Z0-9_+-]*)\n?([\s\S]*?)```');
    final matches = codeBlockRegex.allMatches(rawText).toList();
    if (matches.isEmpty) {
      return _buildFormattedText(rawText, baseStyle, isDark);
    }

    final children = <Widget>[];
    int cursor = 0;
    for (final m in matches) {
      final before = rawText.substring(cursor, m.start).trim();
      if (before.isNotEmpty) {
        children.add(_buildFormattedText(before, baseStyle, isDark));
        children.add(SizedBox(height: 8.h));
      }
      final codeText = (m.group(1) ?? '').trimRight();
      children.add(
        Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: 8.h),
          padding: EdgeInsets.all(11.w),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0A0D18) : const Color(0xFF111827),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              codeText,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.sp,
                height: 1.45,
                color: const Color(0xFFE2E8F0),
              ),
            ),
          ),
        ),
      );
      cursor = m.end;
    }

    final tail = rawText.substring(cursor).trim();
    if (tail.isNotEmpty) {
      children.add(_buildFormattedText(tail, baseStyle, isDark));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  /// Renders Markdown (**bold**, headings, bullets, `inline code`) cleanly.
  Widget _buildFormattedText(
    String rawText,
    TextStyle baseStyle,
    bool isDark,
  ) {
    final normalizedLines = rawText.split('\n').map((line) {
      final headingMatch = RegExp(r'^\s{0,3}#{1,4}\s+(.+)$').firstMatch(line);
      if (headingMatch != null) {
        return '**${headingMatch.group(1)!.trim()}**';
      }
      final bulletMatch = RegExp(r'^\s*[-*]\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        return '• ${bulletMatch.group(1)!}';
      }
      return line;
    }).join('\n');

    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`)');
    int index = 0;

    for (final match in tokenRegex.allMatches(normalizedLines)) {
      if (match.start > index) {
        spans.add(TextSpan(text: normalizedLines.substring(index, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**') && token.length > 4) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (token.startsWith('`') && token.endsWith('`') && token.length > 2) {
        spans.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF4F46E5),
          ),
        ));
      } else {
        spans.add(TextSpan(text: token));
      }
      index = match.end;
    }
    if (index < normalizedLines.length) {
      spans.add(TextSpan(text: normalizedLines.substring(index)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}

class _CopyAnswerButton extends StatefulWidget {
  final String textToCopy;
  final bool isDark;

  const _CopyAnswerButton({required this.textToCopy, required this.isDark});

  @override
  State<_CopyAnswerButton> createState() => _CopyAnswerButtonState();
}

class _CopyAnswerButtonState extends State<_CopyAnswerButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.textToCopy));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = _copied
        ? const Color(0xFF10B981)
        : (widget.isDark ? Colors.white54 : Colors.black45);
    return InkWell(
      onTap: _copy,
      borderRadius: BorderRadius.circular(8.r),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _copied ? Icons.check_rounded : Icons.copy_rounded,
              size: 12.sp,
              color: color,
            ),
            SizedBox(width: 4.w),
            Text(
              _copied ? 'Copied' : 'Copy',
              style: TextStyle(
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThinkingPulseRow extends StatefulWidget {
  const _ThinkingPulseRow();

  @override
  State<_ThinkingPulseRow> createState() => _ThinkingPulseRowState();
}

class _ThinkingPulseRowState extends State<_ThinkingPulseRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < 3; i++) ...[
              Builder(
                builder: (_) {
                  final phase = ((_controller.value * 3 - i) % 3 + 3) % 3;
                  final active = phase < 1.2;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: active ? 7.w : 5.w,
                    height: active ? 14.h : 7.h,
                    margin: EdgeInsets.only(right: 3.5.w),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10.r),
                      gradient: LinearGradient(
                        colors: active
                            ? const [Color(0xFFFF6B00), Color(0xFF7C3AED)]
                            : [
                                (isDark ? Colors.white24 : Colors.black26),
                                (isDark ? Colors.white24 : Colors.black26),
                              ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  );
                },
              ),
            ],
            SizedBox(width: 6.w),
            Text(
              'Thinking...',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        );
      },
    );
  }
}
