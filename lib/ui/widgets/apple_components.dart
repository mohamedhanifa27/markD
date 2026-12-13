import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/dynamic_island_provider.dart';
import '../../core/theme/app_theme.dart';

/// Instant pointer-down scale feedback matching Apple's fluid interface feel
/// (responds on touch-down in 70ms rather than waiting for release).
class ApplePressable extends StatefulWidget {
  const ApplePressable({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.97,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool haptic;

  @override
  State<ApplePressable> createState() => _ApplePressableState();
}

class _ApplePressableState extends State<ApplePressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onTap != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled
          ? (_) {
              _setPressed(false);
              if (widget.haptic) {
                HapticFeedback.selectionClick();
              }
              widget.onTap?.call();
            }
          : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      child: AnimatedScale(
        scale: (!reduceMotion && _pressed) ? widget.pressedScale : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.86 : 1.0,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 90),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Animated numeric counter with smooth interpolation and tabular PixelCode layout.
class AnimatedNumeral extends StatelessWidget {
  const AnimatedNumeral({
    super.key,
    required this.value,
    required this.formatter,
    required this.style,
    this.duration = const Duration(milliseconds: 360),
  });

  final double value;
  final String Function(double) formatter;
  final TextStyle style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return Text(formatter(value), style: style);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, current, _) => Text(
        formatter(current),
        style: style,
      ),
    );
  }
}

/// Translucent blurred Apple-style surface chrome for top/bottom navigation.
class FrostedGlassChrome extends StatelessWidget {
  const FrostedGlassChrome({
    super.key,
    this.child,
    this.borderTop = false,
    this.borderBottom = false,
  });

  final Widget? child;
  final bool borderTop;
  final bool borderBottom;

  @override
  Widget build(BuildContext context) {
    final reduceTransparency = MediaQuery.highContrastOf(context);
    final effectiveChild = child ?? const SizedBox.expand();
    final decoration = BoxDecoration(
      color: reduceTransparency ? AppTheme.surfaceBg : AppTheme.chromeGlass,
      border: Border(
        top: borderTop
            ? const BorderSide(color: AppTheme.hairlineLight, width: 0.75)
            : BorderSide.none,
        bottom: borderBottom
            ? const BorderSide(color: AppTheme.hairlineLight, width: 0.75)
            : BorderSide.none,
      ),
    );

    if (reduceTransparency) {
      return DecoratedBox(decoration: decoration, child: effectiveChild);
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(decoration: decoration, child: effectiveChild),
      ),
    );
  }
}

/// Staggered Apple-style card/item entrance animation (`320ms` fade + 12px slide).
class AppleStaggeredItem extends StatefulWidget {
  const AppleStaggeredItem({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<AppleStaggeredItem> createState() => _AppleStaggeredItemState();
}

class _AppleStaggeredItemState extends State<AppleStaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    final delayMs = (widget.index * 35).clamp(0, 210);
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + delayMs),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    final delayFraction = ((widget.index * 35).clamp(0, 210)) /
        (300 + (widget.index * 35).clamp(0, 210));
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(delayFraction, 1.0, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: curved,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: curved.value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - curved.value)),
          child: child,
        ),
      ),
    );
  }
}

/// Presents a dialog with smooth Apple spring-scale + fade backdrop motion.
Future<T?> showAppleDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, _) => builder(ctx),
    transitionBuilder: (ctx, anim, _, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Shows feedback through the top Dynamic Island when mounted, falling back
/// cleanly to a translucent Apple pill SnackBar on standalone screens (e.g. Onboarding).
void showAppleToast(
  BuildContext context,
  String message, {
  Color dotColor = AppTheme.safeGreen,
}) {
  if (!context.mounted) return;

  if (DynamicIslandRegistry.isMounted) {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      container.read(dynamicIslandProvider.notifier).showTransient(
            title: message,
            subtitle: message,
            compactLabel: dotColor == AppTheme.dangerRed ? 'ALERT' : 'markD',
            compactTrailing: 'OK',
            badgeColor: dotColor,
          );
      return;
    } catch (_) {
      // Fall back to floating SnackBar if ProviderScope isn't above context.
    }
  }

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        content: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: AppTheme.pixel(
                  fontSize: 12.5,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
