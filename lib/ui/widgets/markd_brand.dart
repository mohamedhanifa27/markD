import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/services/intro_audio_service.dart';
import '../../core/theme/app_theme.dart';
import 'markd_particle_dots.dart';

/// Monochrome `markD` emblem drawn directly from `Designs/mark_vector.svg`.
class MarkDVectorMark extends StatelessWidget {
  const MarkDVectorMark({
    super.key,
    this.size = 24,
    this.lightColor = AppTheme.inkWhite,
    this.mutedColor = const Color(0xFF858585),
    this.showBacking = false,
  });

  final double size;
  final Color lightColor;
  final Color mutedColor;
  final bool showBacking;

  @override
  Widget build(BuildContext context) {
    final mark = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MarkDVectorPainter(
          lightColor: lightColor,
          mutedColor: mutedColor,
        ),
      ),
    );
    if (!showBacking) return mark;
    return Container(
      width: size + 10,
      height: size + 10,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.inkBlack,
        borderRadius: BorderRadius.circular((size + 10) * 0.28),
        border: Border.all(color: AppTheme.surfaceBorder, width: 0.8),
      ),
      child: mark,
    );
  }
}

class _MarkDVectorPainter extends CustomPainter {
  const _MarkDVectorPainter({
    required this.lightColor,
    required this.mutedColor,
  });

  final Color lightColor;
  final Color mutedColor;

  static final Path _primaryPath = _buildPrimaryPath();
  static final Path _secondaryPath = _buildSecondaryPath();

  static Path _buildPathFromSubpaths(List<List<double>> subpaths) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final pts in subpaths) {
      if (pts.length < 4) continue;
      path.moveTo(pts[0], pts[1]);
      for (var i = 2; i + 1 < pts.length; i += 2) {
        path.lineTo(pts[i], pts[i + 1]);
      }
      path.close();
    }
    return path;
  }

  // Exact polygon coordinates from Designs/mark_vector.svg (1254x1254 space).
  static Path _buildPrimaryPath() => _buildPathFromSubpaths(const [
        [
          945, 603, 882, 603, 881, 604, 874, 604, 846, 611, 822, 622, 808, 631,
          792, 644, 663, 770, 643, 791, 817, 791, 818, 790, 830, 790, 831, 789,
          842, 788, 862, 782, 888, 769, 906, 755, 919, 741, 930, 725, 938, 708,
          942, 695, 944, 685, 944, 677, 945, 676,
        ],
        [
          945, 478, 940, 477, 933, 477, 932, 478, 911, 478, 910, 477, 901, 477,
          900, 478, 892, 478, 891, 477, 883, 477, 882, 478, 847, 478, 846, 477,
          842, 478, 827, 478, 826, 477, 792, 478, 791, 477, 786, 477, 785, 478,
          784, 477, 783, 478, 763, 479, 743, 484, 717, 496, 697, 510, 641, 562,
          591, 606, 602, 600, 616, 595, 637, 591, 942, 591, 943, 590, 944, 591,
          945, 590,
        ],
        [
          534, 462, 514, 452, 494, 446, 481, 445, 480, 444, 456, 444, 455, 445,
          447, 445, 429, 449, 413, 455, 387, 470, 376, 479, 361, 494, 346, 515,
          339, 529, 334, 543, 329, 569, 329, 791, 355, 788, 369, 784, 385, 777,
          408, 762, 436, 734, 450, 713, 457, 699, 464, 679, 468, 658, 469, 628,
          475, 604, 486, 584, 504, 565, 519, 555, 533, 549, 557, 544, 587, 545,
          588, 546, 605, 548, 627, 554, 582, 505, 552, 475,
        ],
      ]);

  static Path _buildSecondaryPath() => _buildPathFromSubpaths(const [
        [
          813, 592, 637, 592, 616, 596, 592, 606, 591, 605, 593, 603, 540, 648,
          518, 671, 498, 698, 487, 718, 477, 743, 471, 768, 470, 791, 534, 791,
          535, 790, 543, 790, 569, 784, 584, 778, 597, 771, 619, 755, 746, 631,
          763, 616, 775, 607, 796, 596, 809, 592,
        ],
      ]);

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    if (dim <= 0) return;

    // Normalize bounding box (x: 329..945 -> width 616, center 637,617.5) cleanly
    // into 84% of widget width so it sits with crisp Apple optical margin.
    final scale = (dim * 0.86) / 616.0;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale, scale);
    canvas.translate(-637.0, -617.5);

    canvas.drawPath(
      _primaryPath,
      Paint()
        ..color = lightColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.drawPath(
      _secondaryPath,
      Paint()
        ..color = mutedColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkDVectorPainter oldDelegate) =>
      oldDelegate.lightColor != lightColor ||
      oldDelegate.mutedColor != mutedColor;
}

/// Editorial PixelCode wordmark matching `markD Intro.html` (`mark` regular + bold `#8C8C8C` `D`).
class MarkDWordmark extends StatelessWidget {
  const MarkDWordmark({
    super.key,
    this.fontSize = 20,
    this.letterSpacing = 0.0,
    this.markColor = AppTheme.textPrimary,
    this.dColor = const Color(0xFF8C8C8C),
    this.shadows,
  });

  final double fontSize;
  final double letterSpacing;
  final Color markColor;
  final Color dColor;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: 'mark',
        style: AppTheme.pixel(
          fontSize: fontSize,
          fontWeight: FontWeight.w400,
          color: markColor,
          letterSpacing: letterSpacing,
        ).copyWith(shadows: shadows),
        children: [
          TextSpan(
            text: 'D',
            style: AppTheme.pixel(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: dColor,
              letterSpacing: letterSpacing,
            ).copyWith(shadows: shadows),
          ),
        ],
      ),
      semanticsLabel: 'markD',
    );
  }
}

class _ParticleSpec {
  _ParticleSpec({
    required this.x,
    required this.y,
    required this.r,
    required this.group,
    required this.t,
    required this.u,
    required this.t2,
    required this.u2,
    required this.vx,
    required this.vy,
    required this.w,
  });

  final double x;
  final double y;
  final double r;
  final int group;
  final double t;
  final double u;
  final double t2;
  final double u2;
  final double vx;
  final double vy;
  final double w;
}

List<_ParticleSpec> _buildParticleSpecs() {
  final rng = math.Random(20261127);
  final specs = <_ParticleSpec>[];
  for (var i = 0; i + 3 < markDParticleDots.length; i += 4) {
    final dx = markDParticleDots[i];
    final dy = markDParticleDots[i + 1];
    final dr = markDParticleDots[i + 2];
    final dg = markDParticleDots[i + 3].round();
    final offX = dx - 338.0;
    final offY = dy - 206.0;
    final dist = math.sqrt(offX * offX + offY * offY);
    final a = rng.nextDouble() * math.pi * 2;
    final speed = 350.0 + rng.nextDouble() * 500.0;
    specs.add(
      _ParticleSpec(
        x: dx,
        y: dy,
        r: dr,
        group: dg,
        t: 0.1 + (dist / 420.0) * 0.5 + rng.nextDouble() * 0.2,
        u: 1.0 + rng.nextDouble() * 0.35,
        t2: (1.0 - dist / 420.0) * 0.2 + rng.nextDouble() * 0.15,
        u2: 0.8 + rng.nextDouble() * 0.3,
        vx: math.cos(a) * speed,
        vy: math.sin(a) * speed,
        w: (rng.nextDouble() < 0.5 ? -1.0 : 1.0) * (1.0 + rng.nextDouble() * 0.8),
      ),
    );
  }
  return specs;
}

final List<_ParticleSpec> _sharedParticleSpecs = _buildParticleSpecs();

enum ParticleMode { intro, loading }

/// High-FPS quantized GPU particle canvas faithfully matching `markD Intro.html`
/// and `markD Loadingv1.html` (`676x412` optical matrix).
class _MarkDParticlePainter extends CustomPainter {
  _MarkDParticlePainter({
    required this.elapsedSeconds,
    required this.mode,
    required this.radiusScale,
  });

  final double elapsedSeconds;
  final ParticleMode mode;
  final double radiusScale;

  static const int _buckets = 4;

  // Pre-allocated bucket coordinate stores reused across paints to avoid GC churn.
  static final List<Float32List> _leftCoords =
      List.generate(_buckets, (_) => Float32List(markDParticleCount * 2));
  static final List<Float32List> _rightCoords =
      List.generate(_buckets, (_) => Float32List(markDParticleCount * 2));
  static final List<Float32List> _brightCoords =
      List.generate(_buckets, (_) => Float32List(markDParticleCount * 2));
  static final List<Float32List> _mutedCoords =
      List.generate(_buckets, (_) => Float32List(markDParticleCount * 2));
  static final List<int> _leftCounts = List.filled(_buckets, 0);
  static final List<int> _rightCounts = List.filled(_buckets, 0);
  static final List<int> _brightCounts = List.filled(_buckets, 0);
  static final List<int> _mutedCounts = List.filled(_buckets, 0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final boxW = mode == ParticleMode.intro
        ? math.min(size.width * 0.66, 300.0)
        : size.width;
    final boxH = boxW * (412.0 / 676.0);
    final ox = (size.width - boxW) * 0.5;
    final oy = mode == ParticleMode.intro
        ? math.max(0.0, (size.height - boxH) * 0.5 - 48.0)
        : (size.height - boxH) * 0.5;
    final s = boxW / 676.0;

    for (var b = 0; b < _buckets; b++) {
      _leftCounts[b] = 0;
      _rightCounts[b] = 0;
      _brightCounts[b] = 0;
      _mutedCounts[b] = 0;
    }

    const hold = 2.4;
    final specs = _sharedParticleSpecs;
    for (var i = 0; i < specs.length; i++) {
      final d = specs[i];
      double p;
      double e;
      if (mode == ParticleMode.intro || elapsedSeconds < hold) {
        p = ((elapsedSeconds - d.t) / d.u).clamp(0.0, 1.0);
        final inv = 1.0 - p;
        e = 1.0 - inv * inv * inv * inv;
      } else {
        p = ((elapsedSeconds - hold - d.t2) / d.u2).clamp(0.0, 1.0);
        final eased = p < 0.5
            ? 4.0 * p * p * p
            : 1.0 - math.pow(-2.0 * p + 2.0, 3) / 2.0;
        e = 1.0 - eased;
      }

      final rRaw = mode == ParticleMode.intro
          ? (p <= 0 ? 0.0 : d.r * s * (0.25 + 0.75 * math.min(1.0, p * 2.5)))
          : (e <= 0 ? 0.0 : d.r * s * radiusScale * (0.25 + 0.75 * math.min(1.0, e * 2.5)));
      if (rRaw <= 0.15) continue;

      final q = (1.0 - e) * d.w;
      final c = math.cos(q);
      final sn = math.sin(q);
      final x = ox + (d.x + (d.vx * c - d.vy * sn) * (1.0 - e)) * s;
      final y = oy + (d.y + (d.vx * sn + d.vy * c) * (1.0 - e)) * s;
      final abOffset = (1.0 - e) * 30.0 + 1.4;

      final normR = ((rRaw / (4.4 * s)).clamp(0.0, 0.999) * _buckets).floor();

      final li = _leftCounts[normR];
      _leftCoords[normR][li] = x - abOffset;
      _leftCoords[normR][li + 1] = y;
      _leftCounts[normR] = li + 2;

      final ri = _rightCounts[normR];
      _rightCoords[normR][ri] = x + abOffset;
      _rightCoords[normR][ri + 1] = y;
      _rightCounts[normR] = ri + 2;

      if (d.group == 0) {
        final bi = _brightCounts[normR];
        _brightCoords[normR][bi] = x;
        _brightCoords[normR][bi + 1] = y;
        _brightCounts[normR] = bi + 2;
      } else {
        final mi = _mutedCounts[normR];
        _mutedCoords[normR][mi] = x;
        _mutedCoords[normR][mi + 1] = y;
        _mutedCounts[normR] = mi + 2;
      }
    }

    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    // Pass 1: Soft outer additive bloom
    for (var b = 0; b < _buckets; b++) {
      final count = _brightCounts[b];
      if (count == 0) continue;
      final diameter = ((b + 1) / _buckets) * (4.4 * s) * 3.8;
      paint
        ..color = Colors.white.withValues(alpha: 0.12)
        ..strokeWidth = diameter;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(_brightCoords[b], 0, count),
        paint,
      );
    }

    // Pass 2: Left/right monochrome chromatic separation + core particles
    for (var b = 0; b < _buckets; b++) {
      final stroke = math.max(1.2, ((b + 1) / _buckets) * (4.3 * s) * 1.65);

      if (_leftCounts[b] > 0) {
        paint
          ..color = const Color(0x70FFFFFF)
          ..strokeWidth = stroke;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.sublistView(_leftCoords[b], 0, _leftCounts[b]),
          paint,
        );
      }
      if (_rightCounts[b] > 0) {
        paint
          ..color = const Color(0xB8646464)
          ..strokeWidth = stroke;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.sublistView(_rightCoords[b], 0, _rightCounts[b]),
          paint,
        );
      }
      if (_mutedCounts[b] > 0) {
        paint
          ..color = const Color(0xFF8A8A8A)
          ..strokeWidth = stroke;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.sublistView(_mutedCoords[b], 0, _mutedCounts[b]),
          paint,
        );
      }
      if (_brightCounts[b] > 0) {
        paint
          ..color = AppTheme.inkWhite
          ..strokeWidth = stroke;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.sublistView(_brightCoords[b], 0, _brightCounts[b]),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MarkDParticlePainter oldDelegate) =>
      oldDelegate.elapsedSeconds != elapsedSeconds ||
      oldDelegate.mode != mode ||
      oldDelegate.radiusScale != radiusScale;
}

/// 3.0s non-blocking launch intro faithfully reproducing `Designs/markD Intro.html`
/// (without any Replay button, tap-anywhere-to-skip, synced with 3s `sched3` chime).
class MarkDIntroOverlay extends StatefulWidget {
  const MarkDIntroOverlay({
    super.key,
    required this.onCompleted,
    this.playAudio = true,
  });

  final VoidCallback onCompleted;
  final bool playAudio;

  @override
  State<MarkDIntroOverlay> createState() => _MarkDIntroOverlayState();
}

class _MarkDIntroOverlayState extends State<MarkDIntroOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _reduceMotionTimer;
  bool _completed = false;
  bool _startedAudio = false;
  bool _reduceMotionApplied = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _finish();
        }
      });

    if (widget.playAudio) {
      _startedAudio = true;
      IntroAudioService.playIntroChime();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotionApplied) return;
    _reduceMotionApplied = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.value = 0.78;
      _reduceMotionTimer = Timer(const Duration(milliseconds: 900), _finish);
    } else {
      _controller.forward();
    }
  }

  void _finish() {
    if (_completed) return;
    _completed = true;
    _reduceMotionTimer?.cancel();
    if (_startedAudio) {
      IntroAudioService.stopIntroChime();
    }
    widget.onCompleted();
  }

  @override
  void dispose() {
    _reduceMotionTimer?.cancel();
    if (_startedAudio && !_completed) {
      IntroAudioService.stopIntroChime();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: Material(
        color: AppTheme.inkBlack,
        type: MaterialType.canvas,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = reduceMotion ? 2.2 : _controller.value * 3.0;
            final overlayOpacity = reduceMotion
                ? 1.0
                : (t > 2.7 ? (1.0 - (t - 2.7) / 0.3).clamp(0.0, 1.0) : 1.0);

            // Wordmark animation: t in 1.45..2.55
            final wordT = ((t - 1.45) / 1.1).clamp(0.0, 1.0);
            final wordEase = Curves.easeOutExpo.transform(wordT);
            final wordTracking = 22.0 - 20.0 * wordEase;
            final wordOffsetY = 8.0 * (1.0 - wordEase);

            // Accent underline: t in 1.80..2.70
            final lineT = ((t - 1.80) / 0.9).clamp(0.0, 1.0);
            final lineEase = Curves.easeOutExpo.transform(lineT);

            return Opacity(
              opacity: overlayOpacity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _MarkDParticlePainter(
                      elapsedSeconds: t,
                      mode: ParticleMode.intro,
                      radiusScale: 1.0,
                    ),
                  ),
                  // Subtle vignette matching `#root::after`
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          radius: 0.95,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                          ],
                          stops: const [0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: math.max(
                          84.0,
                          math.min(155.0, MediaQuery.sizeOf(context).height * 0.19),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: wordEase,
                            child: Transform.translate(
                              offset: Offset(0, wordOffsetY),
                              child: MarkDWordmark(
                                fontSize: 38,
                                letterSpacing: wordTracking,
                                markColor: const Color(0xFFF4F4F2),
                                shadows: const [
                                  Shadow(
                                    offset: Offset(-1.5, 0),
                                    color: Color(0x8CFFFFFF),
                                  ),
                                  Shadow(
                                    offset: Offset(1.5, 0),
                                    color: Color(0xE66E6E6E),
                                  ),
                                  Shadow(
                                    blurRadius: 16,
                                    color: Color(0x33FFFFFF),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Opacity(
                            opacity: lineEase,
                            child: Transform.scale(
                              scaleX: lineEase,
                              child: Container(
                                width: 170,
                                height: 2,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFFD8D8D8),
                                      Color(0xFF6A6A6A),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x88D8D8D8),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            'TAP TO ENTER',
                            style: AppTheme.pixel(
                              fontSize: 10.5,
                              letterSpacing: 1.8,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Looping monochrome particle loader faithful to `Designs/markD Loadingv1.html`
/// (`T = 3.9s`, `HOLD = 2.4s`, `0.76x` dot radius scale).
class MarkDLoadingIndicator extends StatefulWidget {
  const MarkDLoadingIndicator({
    super.key,
    this.width = 210,
    this.label,
  });

  final double width;
  final String? label;

  @override
  State<MarkDLoadingIndicator> createState() => _MarkDLoadingIndicatorState();
}

class _MarkDLoadingIndicatorState extends State<MarkDLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0.46;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final height = widget.width * (412.0 / 676.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: widget.width,
          height: height,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = reduceMotion ? 1.8 : _controller.value * 3.9;
              return CustomPaint(
                painter: _MarkDParticlePainter(
                  elapsedSeconds: t,
                  mode: ParticleMode.loading,
                  radiusScale: 0.76,
                ),
              );
            },
          ),
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 14),
          Text(
            widget.label!,
            style: AppTheme.pixel(
              fontSize: 11.5,
              letterSpacing: 1.0,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
