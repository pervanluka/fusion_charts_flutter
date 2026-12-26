import 'package:flutter/material.dart';
import '../charts/base/fusion_series_data.dart';
import '../data/fusion_data_point.dart';
import '../series/fusion_stacked_bar_series.dart';
import 'fusion_coordinate_system.dart';

/// Hit test result for a single segment in a stacked bar.
class StackedSegmentInfo {
  const StackedSegmentInfo({
    required this.seriesName,
    required this.seriesColor,
    required this.value,
    required this.percentage,
  });

  final String seriesName;
  final Color seriesColor;
  final double value;
  final double percentage;
}

/// Hit test result for stacked bar charts.
///
/// Contains information about ALL segments in the stack at a given position,
/// allowing for multi-line tooltips.
class StackedBarHitTestResult {
  const StackedBarHitTestResult({
    required this.categoryIndex,
    required this.categoryLabel,
    required this.segments,
    required this.totalValue,
    required this.stackRect,
    required this.hitSegmentIndex,
    this.hitPoint,
  });

  /// The category index (X position)
  final int categoryIndex;

  /// The label for this category (e.g., "Q1", "Jan")
  final String? categoryLabel;

  /// All segments in this stack, in series order
  final List<StackedSegmentInfo> segments;

  /// Total value of the entire stack
  final double totalValue;

  /// The bounding rect of the entire stack
  final Rect stackRect;

  /// Which segment was directly hit (-1 if hit the stack but not a specific segment)
  final int hitSegmentIndex;

  /// The data point of the segment that was directly hit, if any
  final FusionDataPoint? hitPoint;
}

/// Specialized hit tester for stacked bar charts.
///
/// Unlike regular bar charts, stacked bars need to:
/// 1. Return ALL segments in a stack, not just one
/// 2. Calculate percentages for each segment
/// 3. Position tooltip at the top of the entire stack
class FusionStackedBarHitTester {
  const FusionStackedBarHitTester();

  /// Tests if a screen position hits any stacked bar.
  StackedBarHitTestResult? hitTest({
    required Offset screenPosition,
    required List<FusionStackedBarSeries> allSeries,
    required FusionCoordinateSystem coordSystem,
    required bool isStacked100,
  }) {
    final visibleSeries = allSeries.where((s) => s.visible).toList();
    if (visibleSeries.isEmpty) return null;

    final chartArea = coordSystem.chartArea;

    // Check if position is within chart area
    if (!chartArea.contains(screenPosition)) return null;

    final points = categoryPoints(visibleSeries);
    if (points.isEmpty) return null;

    // Series with the same group name share a stack, stacks of different
    // groups sit side by side (same layout as the renderer)
    final groups = <String, List<FusionStackedBarSeries>>{};
    for (final series in visibleSeries) {
      groups.putIfAbsent(series.groupName, () => []).add(series);
    }

    // Calculate category width
    final categoryWidth = chartArea.width / points.length;
    final categorySpacing = categoryWidth * 0.1;
    final groupWidth = categoryWidth - categorySpacing * 2;
    final groupSpacing = groups.length > 1 ? groupWidth * 0.1 : 0.0;
    final barWidth =
        (groupWidth - groupSpacing * (groups.length - 1)) /
        groups.length *
        visibleSeries.first.barWidth;

    // Find the closest stack under the pointer (with small tolerance)
    int? categoryIndex;
    double? barCenterX;
    var stack = const <FusionStackedBarSeries>[];
    var closestDistance = barWidth / 2 + 4;

    for (int i = 0; i < points.length; i++) {
      // CRITICAL FIX: Use coordinate system for positioning
      // This ensures hit testing aligns perfectly with rendered bars
      final categoryX = coordSystem.dataXToScreenX(i.toDouble());

      var groupIndex = 0;
      for (final group in groups.values) {
        final centerX =
            categoryX +
            (groupIndex - (groups.length - 1) / 2) * (barWidth + groupSpacing);
        final distance = (screenPosition.dx - centerX).abs();
        if (distance <= closestDistance) {
          closestDistance = distance;
          categoryIndex = i;
          barCenterX = centerX;
          stack = group;
        }
        groupIndex++;
      }
    }

    if (categoryIndex == null || barCenterX == null) return null;

    final barLeft = barCenterX - barWidth / 2;
    final barRight = barCenterX + barWidth / 2;

    // Calculate stacked data for this category
    final stackPoints = [
      for (final series in stack)
        if (categoryIndex < series.dataPoints.length &&
            series.dataPoints[categoryIndex].y.isFinite)
          (series: series, point: series.dataPoints[categoryIndex]),
    ];
    if (stackPoints.isEmpty) return null;

    double totalValue = 0;
    double absoluteTotal = 0;
    for (final (series: _, :point) in stackPoints) {
      totalValue += point.y;
      absoluteTotal += point.y.abs();
    }

    // Build segment info. Positive values stack up from zero and negative
    // values down from zero, exactly as they are drawn.
    final segments = <StackedSegmentInfo>[];
    double positiveTop = 0;
    double negativeTop = 0;
    int hitSegmentIndex = -1;

    for (final (:series, :point) in stackPoints) {
      final value = point.y;
      final percentage = absoluteTotal > 0
          ? (value / absoluteTotal) * 100
          : 0.0;

      segments.add(
        StackedSegmentInfo(
          seriesName: series.name,
          seriesColor: series.color,
          value: value,
          percentage: percentage,
        ),
      );

      // Check if this segment was hit (for highlighting purposes)
      final segmentBase = value < 0 ? negativeTop : positiveTop;
      final segmentTop = segmentBase + (isStacked100 ? percentage : value);

      final segmentRect = Rect.fromPoints(
        Offset(barLeft, coordSystem.dataYToScreenY(segmentBase)),
        Offset(barRight, coordSystem.dataYToScreenY(segmentTop)),
      );

      if (screenPosition.dy <= segmentRect.bottom &&
          screenPosition.dy >= segmentRect.top) {
        hitSegmentIndex = segments.length - 1;
      }

      if (value < 0) {
        negativeTop = segmentTop;
      } else {
        positiveTop = segmentTop;
      }
    }

    // Calculate stack rect (entire stack bounds)
    final stackRect = Rect.fromLTRB(
      barLeft,
      coordSystem.dataYToScreenY(positiveTop),
      barRight,
      coordSystem.dataYToScreenY(negativeTop),
    );

    // Get category label
    final firstPoints = visibleSeries.first.dataPoints;
    final categoryLabel =
        (categoryIndex < firstPoints.length
            ? firstPoints[categoryIndex].label
            : null) ??
        points[categoryIndex].label;

    return StackedBarHitTestResult(
      categoryIndex: categoryIndex,
      categoryLabel: categoryLabel,
      segments: segments,
      totalValue: totalValue,
      stackRect: stackRect,
      hitSegmentIndex: hitSegmentIndex,
      hitPoint: hitSegmentIndex >= 0
          ? stackPoints[hitSegmentIndex].point
          : null,
    );
  }
}
