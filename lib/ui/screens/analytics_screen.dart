import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/attendance_stats.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/apple_components.dart';
import '../widgets/cyber_badge.dart';
import '../widgets/cyber_card.dart';

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(appStateProvider);
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 92;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: const FrostedGlassChrome(borderBottom: true),
        title: const Text('Analytics & Telemetry'),
      ),
      body: asyncState.when(
        loading: () => const Center(child: CupertinoActivityIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (dash) {
          final stats = dash.stats;
          if (stats == null) {
            return const Center(child: Text('No semester configured.'));
          }

          return ListView(
            padding: EdgeInsets.fromLTRB(16, topInset, 16, bottomInset),
            children: [
              AppleStaggeredItem(
                index: 0,
                child: Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        label: 'CONDUCTED',
                        value: '${stats.conductedWeight}',
                        color: AppTheme.safeGreen,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _KpiTile(
                        label: 'BUNKED',
                        value: '${stats.bunkedWeight}',
                        color: stats.bunkedWeight > 0
                            ? AppTheme.dangerRed
                            : AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _KpiTile(
                        label: 'HOLIDAYS',
                        value: '${dash.holidays.length}',
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppleStaggeredItem(
                index: 1,
                child: _SubjectComparisonChartCard(stats: stats),
              ),
              const SizedBox(height: 16),
              AppleStaggeredItem(
                index: 2,
                child: _WeeklyTrendChartCard(stats: stats),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.pixel(fontSize: 10, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppTheme.pixel(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubjectComparisonChartCard extends StatelessWidget {
  const _SubjectComparisonChartCard({required this.stats});

  final OverallAttendanceStats stats;

  @override
  Widget build(BuildContext context) {
    final target = stats.config.targetPercentage;
    final subjects = stats.subjects;

    return CyberCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Subject % vs Threshold',
                  style: AppTheme.poppins(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CyberBadge(
                label: 'MIN ${target.toStringAsFixed(0)}%',
                color: AppTheme.warnOrange,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (subjects.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Add subjects to render comparison chart.',
                  style: AppTheme.poppins(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 228,
              child: BarChart(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 450),
                curve: Curves.easeOutCubic,
                BarChartData(
                  minY: 0,
                  maxY: 100,
                  alignment: BarChartAlignment.spaceAround,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppTheme.surfaceBorder,
                      strokeWidth: 0.75,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      HorizontalLine(
                        y: target,
                        color: AppTheme.inkWhite,
                        strokeWidth: 1.5,
                        dashArray: [5, 4],
                        label: HorizontalLineLabel(
                          show: true,
                          alignment: Alignment.topLeft,
                          padding: const EdgeInsets.only(left: 4, bottom: 2),
                          style: AppTheme.pixel(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkWhite,
                          ),
                          labelResolver: (_) => '${target.toStringAsFixed(0)}%',
                        ),
                      ),
                    ],
                  ),
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => AppTheme.surfaceElevated,
                      getTooltipItem: (group, _, rod, _) {
                        final sub = subjects[group.x.toInt()];
                        return BarTooltipItem(
                          '${sub.subject.shortCode}\n${sub.currentPercentage.toStringAsFixed(1)}%',
                          AppTheme.pixel(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkWhite,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 12,
                        getTitlesWidget: (_, _) => const SizedBox.shrink(),
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        interval: 25,
                        getTitlesWidget: (val, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(
                            '${val.toInt()}',
                            style: AppTheme.pixel(
                              fontSize: 10,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= subjects.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              subjects[idx].subject.shortCode,
                              style: AppTheme.pixel(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(subjects.length, (i) {
                    final s = subjects[i];
                    final color = AppTheme.statusColorForPercentage(
                      s.currentPercentage,
                      target,
                    );
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: s.currentPercentage.clamp(0, 100),
                          width: 22,
                          color: color,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: true,
                            toY: 100,
                            color: AppTheme.surfaceElevated,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WeeklyTrendChartCard extends StatelessWidget {
  const _WeeklyTrendChartCard({required this.stats});

  final OverallAttendanceStats stats;

  @override
  Widget build(BuildContext context) {
    final trends = stats.weeklyTrends;
    final maxBunk = trends.fold<int>(
      0,
      (prev, p) => p.bunkedWeight > prev ? p.bunkedWeight : prev,
    );
    final chartMaxY = (maxBunk < 4 ? 4 : maxBunk + 1).toDouble();

    return CyberCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Weekly Bunk Trend',
                  style: AppTheme.poppins(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const CyberBadge(
                label: 'BUNKS / WK',
                color: AppTheme.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (trends.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Weekly trend populates once classes begin.',
                  style: AppTheme.poppins(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 200,
              child: LineChart(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 450),
                curve: Curves.easeOutCubic,
                LineChartData(
                  minY: 0,
                  maxY: chartMaxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppTheme.surfaceBorder,
                      strokeWidth: 0.75,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 12,
                        getTitlesWidget: (_, _) => const SizedBox.shrink(),
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: 1,
                        getTitlesWidget: (val, meta) {
                          if (val % 1 != 0) return const SizedBox.shrink();
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              '${val.toInt()}',
                              style: AppTheme.pixel(
                                fontSize: 10,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        reservedSize: 26,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= trends.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              trends[idx].label,
                              style: AppTheme.pixel(
                                fontSize: 10,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: AppTheme.inkWhite,
                      barWidth: 2.5,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                          radius: 3.5,
                          color: spot.y > 0
                              ? AppTheme.dangerRed
                              : AppTheme.safeGreen,
                          strokeWidth: 1.5,
                          strokeColor: AppTheme.scaffoldBg,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppTheme.inkWhite.withValues(alpha: 0.08),
                      ),
                      spots: List.generate(
                        trends.length,
                        (i) => FlSpot(
                          i.toDouble(),
                          trends[i].bunkedWeight.toDouble(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
