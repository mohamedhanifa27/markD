import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'apple_components.dart';

class CyberCard extends StatelessWidget {
  const CyberCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderColor,
    this.backgroundColor,
    this.radius = 20,
    this.glow = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final Color? backgroundColor;
  final double radius;
  final bool glow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveBorder = borderColor ?? AppTheme.surfaceBorder;
    final effectiveBg = backgroundColor ?? AppTheme.surfaceBg;

    final inner = padding != null ? Padding(padding: padding!, child: child) : child;

    final card = Material(
      color: effectiveBg,
      shape: ContinuousRectangleBorder(
        borderRadius: BorderRadius.circular(radius * 1.4),
        side: BorderSide(color: effectiveBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );

    final wrapped = onTap != null
        ? ApplePressable(onTap: onTap, child: card)
        : card;

    if (margin == null) return wrapped;
    return Container(margin: margin, child: wrapped);
  }
}
