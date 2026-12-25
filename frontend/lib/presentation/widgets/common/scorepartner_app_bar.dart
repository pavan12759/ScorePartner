import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scorepatner/core/theme/app_theme.dart';

/// Shared palette and styling tokens for ScorePartner orange stadium headers.
class ScorePartnerHeaderPalette {
  ScorePartnerHeaderPalette._();

  static const LinearGradient _lightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFF823A),
      Color(0xFFF25218),
      Color(0xFFC93408),
    ],
    stops: [0.0, 0.56, 1.0],
  );

  static const LinearGradient _darkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFD9531E),
      Color(0xFFB3380C),
      Color(0xFF7A2105),
    ],
    stops: [0.0, 0.56, 1.0],
  );

  static const IconThemeData whiteIconTheme = IconThemeData(
    color: Colors.white,
    size: 22,
  );

  static const SystemUiOverlayStyle lightSystemOverlayStyle =
      SystemUiOverlayStyle.light;

  static LinearGradient headerGradient({bool isDark = false}) =>
      isDark ? _darkGradient : _lightGradient;

  static Color solidFallback({bool isDark = false}) =>
      isDark ? const Color(0xFFB3380C) : const Color(0xFFF2521B);
}

/// Decorative stadium-orange gradient backdrop with floodlight glow and subtle seam arcs.
class ScorePartnerHeaderBackdrop extends StatelessWidget {
  final bool isDark;
  final bool showBorderHairline;

  const ScorePartnerHeaderBackdrop({
    super.key,
    this.isDark = false,
    this.showBorderHairline = true,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: ScorePartnerHeaderPalette.headerGradient(
                  isDark: isDark,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _StadiumArcPainter(isDark: isDark),
              ),
            ),
            if (showBorderHairline)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.22),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StadiumArcPainter extends CustomPainter {
  final bool isDark;

  const _StadiumArcPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.78, -0.8),
        radius: 0.95,
        colors: [
          const Color(0xFFFFC178).withValues(alpha: isDark ? 0.16 : 0.28),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.06 : 0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final center = Offset(size.width * 0.92, size.height * 0.12);
    canvas.drawCircle(center, size.height * 0.85, arcPaint);
    canvas.drawCircle(center, size.height * 1.35, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _StadiumArcPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Non-interactive frosted glass icon shell for custom triggers like PopupMenuButton.
class ScorePartnerGlassIconBox extends StatelessWidget {
  final IconData icon;
  final bool useDarkScrim;
  final double size;
  final double iconSize;

  const ScorePartnerGlassIconBox({
    super.key,
    required this.icon,
    this.useDarkScrim = false,
    this.size = 36,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    final fillColor = useDarkScrim
        ? Colors.black.withValues(alpha: 0.34)
        : Colors.black.withValues(alpha: 0.18);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: Colors.white,
        size: iconSize,
      ),
    );
  }
}

/// High-contrast frosted glass icon button for orange gradients and photo banners.
class ScorePartnerGlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool useDarkScrim;
  final double size;
  final double iconSize;

  const ScorePartnerGlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.useDarkScrim = false,
    this.size = 36,
    this.iconSize = 18,
  });

  /// Creates the standard white glass back button for pushed screens.
  factory ScorePartnerGlassIconButton.back(
    BuildContext context, {
    Key? key,
    bool useDarkScrim = false,
    VoidCallback? onPressed,
  }) {
    return ScorePartnerGlassIconButton(
      key: key,
      icon: Icons.arrow_back_ios_new_rounded,
      tooltip: 'Back',
      useDarkScrim: useDarkScrim,
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: ScorePartnerGlassIconBox(
                icon: icon,
                useDarkScrim: useDarkScrim,
                size: size,
                iconSize: iconSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable stadium-orange AppBar with crisp white icons and optional dark mode bar fallback.
class ScorePartnerAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String? titleText;
  final Widget? title;
  final String? subtitle;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final bool centerTitle;
  final bool useDarkModeBar;
  final double? toolbarHeight;

  const ScorePartnerAppBar({
    super.key,
    this.titleText,
    this.title,
    this.subtitle,
    this.actions,
    this.bottom,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.centerTitle = false,
    this.useDarkModeBar = false,
    this.toolbarHeight,
  }) : assert(
          title != null || titleText != null,
          'Either title or titleText must be provided',
        );

  @override
  Size get preferredSize => Size.fromHeight(
        (toolbarHeight ?? kToolbarHeight) +
            (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showDarkSurface = useDarkModeBar && isDark;
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;

    final Widget? resolvedLeading = leading ??
        ((automaticallyImplyLeading && canPop)
            ? Center(
                child: ScorePartnerGlassIconButton.back(
                  context,
                  useDarkScrim: showDarkSurface,
                ),
              )
            : null);

    final appFont = Theme.of(context).appBarTheme.titleTextStyle?.fontFamily ??
        Theme.of(context).textTheme.titleLarge?.fontFamily;

    return AppBar(
      title: title ?? _buildDefaultTitle(appFont),
      centerTitle: centerTitle,
      toolbarHeight: toolbarHeight,
      leadingWidth: resolvedLeading != null ? 54 : null,
      leading: resolvedLeading,
      automaticallyImplyLeading: leading == null && automaticallyImplyLeading,
      actions: actions,
      bottom: bottom,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: showDarkSurface
          ? AppTheme.darkAppBar
          : ScorePartnerHeaderPalette.solidFallback(isDark: isDark),
      foregroundColor: Colors.white,
      iconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
      actionsIconTheme: ScorePartnerHeaderPalette.whiteIconTheme,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(
        fontFamily: appFont,
        color: Colors.white,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
      flexibleSpace: showDarkSurface
          ? null
          : ScorePartnerHeaderBackdrop(
              isDark: isDark,
              showBorderHairline: bottom == null,
            ),
    );
  }

  Widget _buildDefaultTitle(String? appFont) {
    if (subtitle == null || subtitle!.isEmpty) {
      return Text(
        titleText!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: appFont,
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centerTitle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          titleText!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: appFont,
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        Text(
          subtitle!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: appFont,
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
