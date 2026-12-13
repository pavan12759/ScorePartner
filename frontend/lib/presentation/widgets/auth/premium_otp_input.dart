import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../core/theme/app_theme.dart';
import 'animated_otp_digit.dart';
import 'otp_cricket_icons.dart';

class PremiumOtpInput extends StatefulWidget {
  final ValueChanged<String> onCompleted;
  final VoidCallback? onEdited;
  final bool hasError;
  final bool isSuccess;
  final bool isVerifying;
  final String? errorMessage;

  const PremiumOtpInput({
    super.key,
    required this.onCompleted,
    this.onEdited,
    this.hasError = false,
    this.isSuccess = false,
    this.isVerifying = false,
    this.errorMessage,
  });

  @override
  State<PremiumOtpInput> createState() => _PremiumOtpInputState();
}

class _PremiumOtpInputState extends State<PremiumOtpInput>
    with TickerProviderStateMixin {
  static const Color _errorColor = Color(0xFFFF3B5C);
  static const Color _successColor = Color(0xFF00D67D);

  late final List<FocusNode> _focusNodes;
  late final List<TextEditingController> _controllers;
  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;
  late final AnimationController _morphController;
  late final Animation<double> _morphAnimation;

  int _focusedIndex = 0;

  @override
  void initState() {
    super.initState();
    _focusNodes = List.generate(6, (_) => FocusNode());
    _controllers = List.generate(6, (_) => TextEditingController());

    for (int i = 0; i < 6; i++) {
      _focusNodes[i].addListener(() {
        if (_focusNodes[i].hasFocus && mounted) {
          setState(() {
            _focusedIndex = i;
          });
        }
      });
    }

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: 11), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 11, end: -11), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -11, end: 9), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 9, end: -9), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -9, end: 4), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 4, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeController, curve: Curves.easeOut));

    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _morphAnimation = CurvedAnimation(
      parent: _morphController,
      curve: Curves.easeInOutCubic,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(PremiumOtpInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasError && !oldWidget.hasError) {
      HapticFeedback.heavyImpact();
      _shakeController.forward(from: 0.0);
    }

    if (widget.isSuccess && !oldWidget.isSuccess) {
      HapticFeedback.mediumImpact();
      _morphController.forward(from: 0.0);
    } else if (!widget.isSuccess && oldWidget.isSuccess) {
      _morphController.reset();
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    for (final controller in _controllers) {
      controller.dispose();
    }
    _shakeController.dispose();
    _morphController.dispose();
    super.dispose();
  }

  void _clearAllDigits() {
    for (final controller in _controllers) {
      controller.clear();
    }
    widget.onEdited?.call();
    _focusNodes[0].requestFocus();
    setState(() {
      _focusedIndex = 0;
    });
  }

  void _onDigitChanged(int index, String value) {
    widget.onEdited?.call();
    if (value.isNotEmpty) {
      if (value.length > 1) {
        _handlePaste(value);
        return;
      }

      _controllers[index].text = value;
      if (index < 5) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
        _checkCompletion();
      }
    } else {
      setState(() {});
    }
  }

  void _handleBackspace(int index) {
    widget.onEdited?.call();
    if (index > 0) {
      _controllers[index - 1].text = '';
      _focusNodes[index - 1].requestFocus();
      setState(() {});
    }
  }

  void _handlePaste(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '').split('');
    int i = 0;
    while (i < digits.length && i < 6) {
      _controllers[i].text = digits[i];
      i++;
    }

    if (i > 0) {
      if (i < 6) {
        _focusNodes[i].requestFocus();
      } else {
        _focusNodes[5].unfocus();
        _checkCompletion();
      }
    }
    setState(() {});
  }

  void _checkCompletion() {
    final otp = _controllers.map((c) => c.text).join();
    if (otp.length == 6) {
      widget.onCompleted(otp);
    }
  }

  String _cleanErrorText(String raw) {
    return raw
        .replaceFirst('Exception: ', '')
        .replaceFirst('ApiException: ', '')
        .trim();
  }

  Widget _buildDigitTile(int index) {
    return Expanded(
      child: AnimatedOtpDigit(
        focusNode: _focusNodes[index],
        controller: _controllers[index],
        hasError: widget.hasError,
        isSuccess: widget.isSuccess,
        isVerifying: widget.isVerifying,
        isFocused: !widget.isSuccess && _focusedIndex == index,
        onChanged: (value) => _onDigitChanged(index, value),
        onBackspace: () => _handleBackspace(index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = ThemeHelper.of(context);
    final rawError = widget.errorMessage;
    final displayError = rawError != null && rawError.trim().isNotEmpty
        ? _cleanErrorText(rawError)
        : 'Wrong OTP. Double-check the 6 digits.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shakeAnimation,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(_shakeAnimation.value, 0),
              child: child,
            );
          },
          child: AnimatedBuilder(
            animation: _morphAnimation,
            builder: (context, child) {
              // Keep all 6 digits glowing emerald for the first half of the animation,
              // then morph into the verified Gen-Z Emerald emblem.
              final progress = _morphAnimation.value;
              final fadeOutProgress = ((progress - 0.45) / 0.35).clamp(0.0, 1.0);

              if (widget.isSuccess && progress >= 0.80) {
                return _buildSuccessState(th);
              }

              return Opacity(
                opacity: 1.0 - fadeOutProgress,
                child: Transform.scale(
                  scale: 1.0 - (0.08 * fadeOutProgress),
                  child: AutofillGroup(
                    child: Row(
                      children: [
                        _buildDigitTile(0),
                        SizedBox(width: 6.w),
                        _buildDigitTile(1),
                        SizedBox(width: 6.w),
                        _buildDigitTile(2),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6.w),
                          child: Container(
                            width: 7.w,
                            height: 3.h,
                            decoration: BoxDecoration(
                              color: widget.isSuccess
                                  ? _successColor
                                  : (widget.hasError
                                      ? _errorColor
                                      : th.textSecondary.withValues(alpha: 0.4)),
                              borderRadius: BorderRadius.circular(100.r),
                            ),
                          ),
                        ),
                        _buildDigitTile(3),
                        SizedBox(width: 6.w),
                        _buildDigitTile(4),
                        SizedBox(width: 6.w),
                        _buildDigitTile(5),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // ── Distinct Wrong-OTP State Banner + Quick Clear ──
        if (widget.hasError && !widget.isVerifying && !widget.isSuccess) ...[
          SizedBox(height: 16.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: _errorColor.withValues(alpha: th.isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: _errorColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40.w,
                  height: 40.w,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: _errorColor,
                    shape: BoxShape.circle,
                  ),
                  child: CricketWicketsDownIcon(size: 28.w),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Text(
                    displayError,
                    style: TextStyle(
                      color: th.isDark ? const Color(0xFFFF8A9D) : const Color(0xFFC81E3D),
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                GestureDetector(
                  onTap: _clearAllDigits,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: _errorColor,
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                    child: Text(
                      'Clear',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // ── Distinct Verifying Pill ──
        if (widget.isVerifying) ...[
          SizedBox(height: 18.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: AppTheme.primaryOrange.withValues(alpha: th.isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(100.r),
              border: Border.all(
                color: AppTheme.primaryOrange.withValues(alpha: 0.30),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 14.w,
                  width: 14.w,
                  child: const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primaryOrange,
                  ),
                ),
                SizedBox(width: 8.w),
                Text(
                  'Checking code...',
                  style: TextStyle(
                    color: th.textPrimary,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSuccessState(ThemeHelper th) {
    final popScale = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.75, 1.0, curve: Curves.easeOutBack),
    );
    return ScaleTransition(
      scale: popScale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72.w,
            height: 72.w,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_successColor, Color(0xFF00B86B)],
              ),
              boxShadow: [
                BoxShadow(
                  color: _successColor.withValues(alpha: 0.42),
                  blurRadius: 22,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: CricketBatBallIcon(size: 48.w),
          ),
          SizedBox(height: 12.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
            decoration: BoxDecoration(
              color: _successColor.withValues(alpha: th.isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(100.r),
              border: Border.all(color: _successColor.withValues(alpha: 0.45)),
            ),
            child: Text(
              'OTP VERIFIED ✓',
              style: TextStyle(
                color: th.isDark ? const Color(0xFF6EFFB8) : const Color(0xFF008F52),
                fontSize: 12.sp,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
