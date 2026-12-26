import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../configuration/fusion_chart_configuration.dart';
import '../../data/fusion_data_point.dart';
import '../../series/fusion_stacked_bar_series.dart';
import '../../series/series_with_data_points.dart';

/// Whether a point has a position. NaN and infinite values are not drawn and
/// must not influence the axis range.
bool isFinitePoint(FusionDataPoint point) =>
    point.x.isFinite && point.y.isFinite;

/// Whether both lists show the same data, ignoring styling.
///
/// Parents that build `series` inline pass a new but equal list on every
/// rebuild, which must not disturb a running animation or interaction.
bool hasSameSeriesData(
  List<SeriesWithDataPoints> a,
  List<SeriesWithDataPoints> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name ||
        a[i].visible != b[i].visible ||
        !listEquals(a[i].dataPoints, b[i].dataPoints)) {
      return false;
    }
  }
  return true;
}

/// Returns true when the animation-relevant fields of the config changed.
/// Without this gate, wrappers that rebuild a fresh [FusionChartConfiguration]
/// every frame would re-init the animation controller on every parent
/// rebuild, restarting the entry animation each time.
bool isAnimationConfigChange(
  FusionChartConfiguration? next,
  FusionChartConfiguration? prev,
) {
  final n = next ?? const FusionChartConfiguration();
  final p = prev ?? const FusionChartConfiguration();
  return n.enableAnimation != p.enableAnimation ||
      n.effectiveAnimationDuration != p.effectiveAnimationDuration ||
      n.effectiveAnimationCurve != p.effectiveAnimationCurve;
}

/// Points of the longest visible series. They define the categories of a bar
/// chart, because bars are positioned by index.
List<FusionDataPoint> categoryPoints(List<SeriesWithDataPoints> series) {
  final visible = series.where((s) => s.visible);
  var longest = const <FusionDataPoint>[];
  for (final s in visible.isEmpty ? series : visible) {
    if (s.dataPoints.length > longest.length) longest = s.dataPoints;
  }
  return longest;
}

/// Category labels of a bar chart: the point label, or else its x value.
List<String> categoryLabels(List<SeriesWithDataPoints> series) {
  final points = categoryPoints(series);
  if (points.isEmpty) return const [];

  final firstPoints = series.first.dataPoints;
  return [
    for (var i = 0; i < points.length; i++)
      _labelOf(points[i]) ??
          (i < firstPoints.length ? _labelOf(firstPoints[i]) : null) ??
          _formatX(points[i].x),
  ];
}

String? _labelOf(FusionDataPoint point) =>
    point.label?.isNotEmpty ?? false ? point.label : null;

String _formatX(double x) =>
    x.isFinite && x == x.roundToDouble() ? x.round().toString() : x.toString();

/// Value range of grouped bars, always including the zero baseline.
({double min, double max}) barValueRange(List<SeriesWithDataPoints> series) {
  var min = 0.0;
  var max = 0.0;
  for (final point
      in series.where((s) => s.visible).expand((s) => s.dataPoints)) {
    if (!point.y.isFinite) continue;
    min = math.min(min, point.y);
    max = math.max(max, point.y);
  }
  return (min: min, max: max);
}

/// Value range of stacked bars, always including the zero baseline.
///
/// Positive values stack up from zero and negative values down from zero.
({double min, double max}) stackedValueRange(
  List<FusionStackedBarSeries> series,
) {
  final visible = series.where((s) => s.visible).toList();
  var min = 0.0;
  var max = 0.0;
  for (var i = 0; i < categoryPoints(visible).length; i++) {
    var negative = 0.0;
    var positive = 0.0;
    for (final s in visible) {
      if (i >= s.dataPoints.length) continue;
      final y = s.dataPoints[i].y;
      if (!y.isFinite) continue;
      if (y < 0) {
        negative += y;
      } else {
        positive += y;
      }
    }
    min = math.min(min, negative);
    max = math.max(max, positive);
  }
  return (min: min, max: max);
}
