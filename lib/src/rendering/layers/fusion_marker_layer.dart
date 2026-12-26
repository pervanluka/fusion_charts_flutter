import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/enums/marker_shape.dart';
import '../../series/fusion_series.dart';
import '../../series/series_with_data_points.dart';
import '../engine/fusion_render_context.dart';
import 'fusion_render_layer.dart';

/// Renders data point markers on charts.
///
/// Markers are visual indicators that highlight individual data points.
/// This layer supports multiple marker shapes and customization options.
///
/// ## Supported Marker Shapes
///
/// - **Circle** - Classic round markers
/// - **Square** - Box markers
/// - **Triangle** - Triangular markers
/// - **Diamond** - Diamond-shaped markers
/// - **Cross** - Plus/cross markers
/// - **X** - Diagonal cross markers
///
/// ## Features
///
/// - Multiple shapes
/// - Custom colors per series
/// - Size control
/// - Border/stroke support
/// - Shadow effects
/// - Animation support
///
/// ## Performance
///
/// - Efficient batch rendering
/// - Paint pooling
/// - Culling for off-screen markers
/// - Optimized for 1000+ markers
///
/// ## Example
///
/// ```dart
/// final markerLayer = FusionMarkerLayer(
///   series: [
///     FusionLineSeries(
///       dataPoints: data,
///       showMarkers: true,
///       markerSize: 8.0,
///       markerShape: MarkerShape.circle,
///       markerColor: Colors.blue,
///     ),
///   ],
/// );
/// ```
class FusionMarkerLayer extends FusionRenderLayer {
  /// Creates a marker rendering layer.
  FusionMarkerLayer({
    required this.series,
    this.enableBorders = true,
    this.enableShadows = false,
  }) : super(
         name: 'markers',
         zIndex: 60, // After series, before data labels
         cacheable: false, // Markers change with animation
       );

  /// All series to render markers for.
  final List<SeriesWithDataPoints> series;

  /// Whether to render marker borders.
  final bool enableBorders;

  /// Whether to render marker shadows.
  final bool enableShadows;

  // ==========================================================================
  // MAIN PAINT METHOD
  // ==========================================================================

  @override
  void paint(Canvas canvas, Size size, FusionRenderContext context) {
    for (final seriesData in series) {
      if (!seriesData.visible || seriesData.dataPoints.isEmpty) continue;

      // Only render markers for series that support them
      if (seriesData is FusionMarkerSupport) {
        final markerSeries = seriesData as FusionMarkerSupport;
        if (markerSeries.showMarkers) {
          _renderMarkersForSeries(canvas, context, seriesData, markerSeries);
        }
      }
    }
  }

  /// Renders markers for a single series.
  void _renderMarkersForSeries(
    Canvas canvas,
    FusionRenderContext context,
    SeriesWithDataPoints series,
    FusionMarkerSupport markerSeries,
  ) {
    final markerColor = markerSeries.markerColor ?? series.color;
    final markerSize = markerSeries.markerSize;
    final markerShape = markerSeries.markerShape;

    // Apply animation scaling
    final animatedSize = markerSize * context.animationProgress;

    // Cross and X are open strokes: a border would paint over them.
    final hasBorder =
        enableBorders &&
        markerShape != MarkerShape.cross &&
        markerShape != MarkerShape.x;

    // Rect.contains excludes the right and bottom edges, where the last point
    // and points on the axis minimum sit (up to pixel snapping).
    final visibleArea = context.chartArea.inflate(1);

    for (final point in series.dataPoints) {
      final screenPos = context.coordSystem.dataToScreen(point);

      // Cull off-screen markers for performance
      if (!visibleArea.contains(screenPos)) continue;

      // Render shadow if enabled
      if (enableShadows) {
        _renderMarkerShadow(canvas, context, screenPos, animatedSize);
      }

      // Render marker fill
      _renderMarker(
        canvas,
        context,
        screenPos,
        animatedSize,
        markerColor,
        markerShape,
      );

      // Render marker border if enabled
      if (hasBorder) {
        _renderMarkerBorder(
          canvas,
          context,
          screenPos,
          animatedSize,
          markerColor,
          markerShape,
        );
      }
    }
  }

  // ==========================================================================
  // MARKER RENDERING
  // ==========================================================================

  /// Renders a single marker.
  void _renderMarker(
    Canvas canvas,
    FusionRenderContext context,
    Offset position,
    double size,
    Color color,
    MarkerShape shape,
  ) {
    final paint = context.getPaint(color: color, style: PaintingStyle.fill);

    _drawMarkerShape(canvas, position, size, shape, paint);

    context.returnPaint(paint);
  }

  /// Renders marker border.
  void _renderMarkerBorder(
    Canvas canvas,
    FusionRenderContext context,
    Offset position,
    double size,
    Color color,
    MarkerShape shape,
  ) {
    final borderPaint = context.getPaint(
      color: context.theme.backgroundColor, // Contrast with background
      strokeWidth: 1.5,
      style: PaintingStyle.stroke,
    );

    _drawMarkerShape(canvas, position, size, shape, borderPaint);

    context.returnPaint(borderPaint);
  }

  /// Renders marker shadow.
  void _renderMarkerShadow(
    Canvas canvas,
    FusionRenderContext context,
    Offset position,
    double size,
  ) {
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);

    canvas.drawCircle(position.translate(1, 1), size / 2, shadowPaint);
  }

  // ==========================================================================
  // MARKER SHAPES
  // ==========================================================================

  /// Draws marker shape based on type.
  void _drawMarkerShape(
    Canvas canvas,
    Offset position,
    double size,
    MarkerShape shape,
    Paint paint,
  ) {
    final radius = size / 2;

    switch (shape) {
      case MarkerShape.circle:
        canvas.drawCircle(position, radius, paint);

      case MarkerShape.square:
        final rect = Rect.fromCenter(
          center: position,
          width: size,
          height: size,
        );
        canvas.drawRect(rect, paint);

      case MarkerShape.triangle:
        _drawTriangle(canvas, position, radius, paint);

      case MarkerShape.diamond:
        _drawDiamond(canvas, position, radius, paint);

      case MarkerShape.cross:
        _drawCross(canvas, position, radius, paint);

      case MarkerShape.x:
        _drawX(canvas, position, radius, paint);
    }
  }

  /// Draws triangle marker.
  void _drawTriangle(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();

    // Equilateral triangle pointing up
    path.moveTo(center.dx, center.dy - radius);
    path.lineTo(center.dx + radius, center.dy + radius * 0.5);
    path.lineTo(center.dx - radius, center.dy + radius * 0.5);
    path.close();

    canvas.drawPath(path, paint);
  }

  /// Draws diamond marker.
  void _drawDiamond(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();

    path.moveTo(center.dx, center.dy - radius); // Top
    path.lineTo(center.dx + radius, center.dy); // Right
    path.lineTo(center.dx, center.dy + radius); // Bottom
    path.lineTo(center.dx - radius, center.dy); // Left
    path.close();

    canvas.drawPath(path, paint);
  }

  /// Draws cross/plus marker.
  void _drawCross(Canvas canvas, Offset center, double radius, Paint paint) {
    final strokePaint = Paint()
      ..color = paint.color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Vertical line
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      strokePaint,
    );

    // Horizontal line
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      strokePaint,
    );
  }

  /// Draws X marker (diagonal cross).
  void _drawX(Canvas canvas, Offset center, double radius, Paint paint) {
    final strokePaint = Paint()
      ..color = paint.color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Same arm length as the plus-shaped cross
    final arm = radius * math.sqrt1_2;

    canvas.drawLine(
      center.translate(-arm, -arm),
      center.translate(arm, arm),
      strokePaint,
    );
    canvas.drawLine(
      center.translate(-arm, arm),
      center.translate(arm, -arm),
      strokePaint,
    );
  }

  // ==========================================================================
  // LAYER LIFECYCLE
  // ==========================================================================

  @override
  bool shouldRepaint(covariant FusionMarkerLayer oldLayer) {
    return oldLayer.series != series;
  }

  @override
  String toString() {
    return 'FusionMarkerLayer(series: ${series.length}, '
        'borders: $enableBorders, shadows: $enableShadows)';
  }
}
