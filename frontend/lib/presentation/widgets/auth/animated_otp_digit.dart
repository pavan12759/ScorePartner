import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';

class AnimatedOtpDigit extends StatefulWidget {
  final FocusNode focusNode;
  final TextEditingController controller;
  final bool hasError;
  final bool isSuccess;
  final bool isVerifying;
  final ValueChanged<String> onChanged;
  final VoidCallback onBackspace;
  final bool isFocused;

  const AnimatedOtpDigit({
    super.key,
    required this.focusNode,
    required this.controller,
    required this.hasError,
    this.isSuccess = false,
    this.isVerifying = false,
    required this.onChanged,
    required this.onBackspace,
    this.isFocused = false,
  });

  @override
  State<AnimatedOtpDigit> createState() => _AnimatedOtpDigitState();
}

class _AnimatedOtpDigitState extends State<AnimatedOtpDigit> {
  static const Color _errorColor = Color(0xFFFF3B5C);
  static const Color _successColor = Color(0xFF00D67D);

  late final FocusNode _keyListenerFocusNode;

  @override
  void initState() {
    super.initState();
    _keyListenerFocusNode = FocusNode(skipTraversal: true);
  }

  @override
  void dispose() {
    _keyListenerFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final text = widget.controller.text;
        final hasText = text.isNotEmpty;

        final Color borderColor;
        final Color fillColor;
        final Color textColor;
        final Color barColor;
        final List<BoxShadow>? shadows;

        if (widget.isSuccess) {
          borderColor = _successColor;
          fillColor = _successColor.withValues(alpha: th.isDark ? 0.18 : 0.12);
          textColor = th.isDark ? const Color(0xFF6EFFB8) : const Color(0xFF008F52);
          barColor = _successColor;
          shadows = [
            BoxShadow(
              color: _successColor.withValues(alpha: 0.30),
              blurRadius: 14,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
          ];
        } else if (widget.hasError) {
          borderColor = _errorColor;
          fillColor = _errorColor.withValues(alpha: th.isDark ? 0.18 : 0.10);
          textColor = th.isDark ? const Color(0xFFFF7A90) : const Color(0xFFD91E43);
          barColor = _errorColor;
          shadows = [
            BoxShadow(
              color: _errorColor.withValues(alpha: 0.28),
              blurRadius: 12,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
          ];
        } else if (widget.isFocused) {
          borderColor = AppTheme.primaryOrange;
          fillColor = th.isDark
              ? AppTheme.primaryOrange.withValues(alpha: 0.14)
              : const Color(0xFFFFF4EC);
          textColor = th.textPrimary;
          barColor = AppTheme.primaryOrange;
          shadows = [
            BoxShadow(
              color: AppTheme.primaryOrange.withValues(alpha: 0.25),
              blurRadius: 14,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
          ];
        } else if (hasText) {
          borderColor = AppTheme.primaryOrange.withValues(alpha: 0.55);
          fillColor = th.isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.white;
          textColor = th.textPrimary;
          barColor = AppTheme.primaryOrange.withValues(alpha: 0.65);
          shadows = [
            BoxShadow(
              color: Colors.black.withValues(alpha: th.isDark ? 0.20 : 0.05),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ];
        } else {
          borderColor = th.isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.10);
          fillColor = th.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.white.withValues(alpha: 0.85);
          textColor = th.textPrimary;
          barColor = Colors.transparent;
          shadows = null;
        }

        final scale = widget.isSuccess
            ? 1.05
            : (widget.isFocused ? 1.04 : 1.0);

        return AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 60.h,
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: borderColor,
                width: (widget.isFocused || widget.hasError || widget.isSuccess) ? 2.0 : 1.2,
              ),
              boxShadow: shadows,
            ),
            child: KeyboardListener(
              focusNode: _keyListenerFocusNode,
              onKeyEvent: (event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.backspace &&
                    widget.controller.text.isEmpty) {
                  widget.onBackspace();
                }
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  TextField(
                    focusNode: widget.focusNode,
                    controller: widget.controller,
                    enabled: !widget.isSuccess && !widget.isVerifying,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(1),
                    ],
                    style: const TextStyle(color: Colors.transparent),
                    cursorColor: Colors.transparent,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                      fillColor: Colors.transparent,
                    ),
                    onChanged: widget.onChanged,
                    enableInteractiveSelection: false,
                  ),

                  IgnorePointer(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      transitionBuilder: (child, animation) {
                        final curve = CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        );
                        return ScaleTransition(
                          scale: Tween<double>(begin: 0.65, end: 1.0).animate(curve),
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        );
                      },
                      child: hasText
                          ? Text(
                              text,
                              key: ValueKey<String>('digit_$text'),
                              style: TextStyle(
                                fontSize: 24.sp,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            )
                          : Container(
                              key: const ValueKey<String>('empty_dot'),
                              width: 7.w,
                              height: 7.w,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: widget.hasError
                                    ? _errorColor.withValues(alpha: 0.45)
                                    : (widget.isFocused
                                        ? AppTheme.primaryOrange.withValues(alpha: 0.65)
                                        : th.textSecondary.withValues(alpha: 0.3)),
                              ),
                            ),
                    ),
                  ),

                  // Bottom Gen-Z status indicator bar inside each tile
                  Positioned(
                    bottom: 6.h,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: (widget.isFocused || widget.hasError || widget.isSuccess || hasText)
                          ? 18.w
                          : 0,
                      height: 3.h,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
