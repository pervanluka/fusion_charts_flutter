import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../configuration/fusion_axis_configuration.dart';
import '../configuration/fusion_chart_configuration.dart';
import '../configuration/fusion_crosshair_configuration.dart';
import '../configuration/fusion_pan_configuration.dart';
import '../configuration/fusion_stacked_bar_chart_configuration.dart';
import '../configuration/fusion_stacked_tooltip_builder.dart';
import '../configuration/fusion_tooltip_configuration.dart';
import '../configuration/fusion_zoom_configuration.dart';
import '../controllers/fusion_chart_controller.dart';
import '../core/enums/interaction_anchor_mode.dart';
import '../data/fusion_data_point.dart';
import '../rendering/engine/fusion_paint_pool.dart';
import '../rendering/engine/fusion_shader_cache.dart';
import '../rendering/fusion_coordinate_system.dart';
import '../rendering/layers/fusion_selection_rect_layer.dart';
import '../rendering/painters/fusion_stacked_bar_chart_painter.dart';
import '../series/fusion_stacked_bar_series.dart';
import '../utils/chart_bounds_calculator.dart';
import '../utils/fusion_margin_calculator.dart';
import 'base/fusion_chart_header.dart';
import 'base/fusion_series_data.dart';
import 'fusion_stacked_bar_interactive_state.dart';

/// A professional stacked bar chart widget.
///
/// Displays bars stacked on top of each other to show cumulative values
/// and individual contributions.
///
/// ## Features
///
/// - **Regular stacking**: Shows actual cumulative values
/// - **100% stacking**: Normalizes to 100% via config
/// - **Multiple groups**: Use `groupName` to create multiple stacks
/// - **Vertical/Horizontal**: Control via `isVertical` on series
/// - **Animations**: Smooth entry animations
/// - **Interactivity**: Multi-line tooltips showing all segments
/// - **Custom tooltips**: Full control over tooltip rendering
///
/// ## Example
///
/// ```dart
/// FusionStackedBarChart(
///   config: FusionStackedBarChartConfiguration(
///     isStacked100: false,
///     tooltipValueFormatter: (value, segment, info) {
///       return '\$${value.toStringAsFixed(0)}';
///     },
///   ),
///   series: [
///     FusionStackedBarSeries(
///       name: 'Product A',
///       dataPoints: [
///         FusionDataPoint(0, 30, label: 'Q1'),
///         FusionDataPoint(1, 40, label: 'Q2'),
///       ],
///       color: Colors.blue,
///     ),
///     FusionStackedBarSeries(
///       name: 'Product B',
///       dataPoints: [
///         FusionDataPoint(0, 20, label: 'Q1'),
///         FusionDataPoint(1, 25, label: 'Q2'),
///       ],
///       color: Colors.green,
///     ),
///   ],
/// )
/// ```
///
/// ## 100% Stacked Mode
///
/// ```dart
/// FusionStackedBarChart(
///   config: FusionStackedBarChartConfiguration(
///     isStacked100: true,
///   ),
///   series: [...],
/// )
/// ```
class FusionStackedBarChart extends StatefulWidget {
  const FusionStackedBarChart({
    required this.series,
    super.key,
    this.config,
    this.xAxis,
    this.yAxis,
    this.title,
    this.subtitle,
    this.controller,
    this.onBarTap,
    this.onBarLongPress,
  }) : assert(series.length > 0, 'At least one series is required');

  /// All stacked bar series to display.
  final List<FusionStackedBarSeries> series;

  /// Chart configuration with stacked bar-specific settings.
  ///
  /// Use [FusionStackedBarChartConfiguration] for full type-safe access
  /// to stacked bar specific options like:
  /// - `isStacked100` - Enable 100% stacking mode
  /// - `tooltipBuilder` - Custom tooltip widget
  /// - `tooltipValueFormatter` - Custom value formatting
  /// - `tooltipTotalFormatter` - Custom total formatting
  ///
  /// Also accepts base [FusionChartConfiguration] for shared settings only.
  final FusionChartConfiguration? config;

  /// X-axis configuration.
  final FusionAxisConfiguration? xAxis;

  /// Y-axis configuration.
  final FusionAxisConfiguration? yAxis;

  /// Optional chart title.
  final String? title;

  /// Optional chart subtitle.
  final String? subtitle;

  /// Controller for programmatic zoom/pan control.
  final FusionChartController? controller;

  /// Callback when a bar segment is tapped.
  final void Function(FusionDataPoint point, String seriesName)? onBarTap;

  /// Callback when a bar segment is long-pressed.
  final void Function(FusionDataPoint point, String seriesName)? onBarLongPress;

  @override
  State<FusionStackedBarChart> createState() => _FusionStackedBarChartState();
}

class _FusionStackedBarChartState extends State<FusionStackedBarChart>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late CurvedAnimation _animation;
  late FusionStackedBarInteractiveState _interactiveState;
  final FusionPaintPool _paintPool = FusionPaintPool();
  final FusionShaderCache _shaderCache = FusionShaderCache();

  FusionCoordinateSystem? _coordSystem;

  /// Gets the stacked bar specific configuration or defaults.
  FusionStackedBarChartConfiguration get _stackedConfig {
    final config = widget.config;
    if (config is FusionStackedBarChartConfiguration) {
      return config;
    }
    // Wrap base config with stacked defaults
    return FusionStackedBarChartConfiguration(
      theme: config?.theme,
      tooltipBehavior: config?.tooltipBehavior ?? const FusionTooltipBehavior(),
      crosshairBehavior:
          config?.crosshairBehavior ?? const FusionCrosshairConfiguration(),
      zoomBehavior: config?.zoomBehavior ?? const FusionZoomConfiguration(),
      panBehavior: config?.panBehavior ?? const FusionPanConfiguration(),
      enableAnimation: config?.enableAnimation ?? true,
      enableTooltip: config?.enableTooltip ?? true,
      enableCrosshair: config?.enableCrosshair ?? true,
      enableZoom: config?.enableZoom ?? false,
      enablePanning: config?.enablePanning ?? false,
      enableSelection: config?.enableSelection ?? true,
      enableLegend: config?.enableLegend ?? true,
      enableDataLabels: config?.enableDataLabels ?? false,
      enableGrid: config?.enableGrid ?? true,
      enableAxis: config?.enableAxis ?? true,
      padding: config?.padding ?? const EdgeInsets.all(4),
      animationDuration: config?.animationDuration,
      animationCurve: config?.animationCurve,
      interactionAnchorMode:
          config?.interactionAnchorMode ?? InteractionAnchorMode.screenPosition,
      enableBorder: config?.enableBorder ?? false,
    );
  }

  @override
  void initState() {
    super.initState();
    _initAnimation();
    _initInteractiveState();
    _attachController();
  }

  void _attachController() {
    widget.controller?.attach(_interactiveState, deferNotification: true);
  }

  void _detachController(FusionChartController? controller) {
    controller?.detach(state: _interactiveState, deferNotification: true);
  }

  void _initAnimation() {
    final config = _stackedConfig;

    _animationController = AnimationController(
      duration: config.enableAnimation
          ? config.effectiveAnimationDuration
          : Duration.zero,
      vsync: this,
    );

    _animation = CurvedAnimation(
      parent: _animationController,
      curve: config.effectiveAnimationCurve,
    );

    if (config.enableAnimation) {
      _animationController.forward();
    } else {
      _animationController.value = 1.0;
    }
  }

  void _initInteractiveState() {
    final config = _stackedConfig;
    _coordSystem = _createPlaceholderCoordSystem();

    _interactiveState = FusionStackedBarInteractiveState(
      config: config,
      initialCoordSystem: _coordSystem!,
      series: widget.series,
      isStacked100: config.isStacked100,
    );
    _interactiveState
      ..onPointTap = widget.onBarTap
      ..onPointLongPress = widget.onBarLongPress
      ..initialize()
      ..addListener(_onInteractionChanged);
  }

  FusionCoordinateSystem _createPlaceholderCoordSystem() {
    final yBounds = _calculateYBounds();

    return FusionCoordinateSystem(
      chartArea: const Rect.fromLTWH(60, 10, 300, 200),
      dataXMin: -0.5,
      dataXMax: math.max(categoryPoints(widget.series).length, 1) - 0.5,
      dataYMin: yBounds.minY,
      dataYMax: yBounds.maxY,
    );
  }

  ({double minY, double maxY}) _calculateYBounds() {
    final range = stackedValueRange(widget.series);
    if (_stackedConfig.isStacked100) {
      return (minY: range.min < 0 ? -100.0 : 0.0, maxY: 100.0);
    }

    final isEmpty = range.min == 0 && range.max == 0;
    return ChartBoundsCalculator.calculateNiceYBounds(
      dataMinY: range.min,
      dataMaxY: isEmpty ? 100 : range.max,
      yAxisConfig: widget.yAxis,
      startFromZero: true,
    );
  }

  void _onInteractionChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(FusionStackedBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);

    final config = _stackedConfig;
    _interactiveState
      ..config = config
      ..series = widget.series
      ..isStacked100 = config.isStacked100
      ..onPointTap = widget.onBarTap
      ..onPointLongPress = widget.onBarLongPress;

    if (isAnimationConfigChange(widget.config, oldWidget.config)) {
      _animation.dispose();
      _animationController.dispose();
      _initAnimation();
    }

    if (widget.series != oldWidget.series &&
        !hasSameSeriesData(widget.series, oldWidget.series)) {
      // The shown values are outdated
      _interactiveState
        ..hideTooltip()
        ..hideCrosshair();

      if (config.enableAnimation) _animationController.forward(from: 0);
    }

    // Handle controller changes
    if (widget.controller != oldWidget.controller) {
      _detachController(oldWidget.controller);
      _attachController();
    }
  }

  @override
  void dispose() {
    _detachController(widget.controller);
    _animation.dispose();
    _animationController.dispose();
    _interactiveState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = _stackedConfig;
    final theme = config.theme;
    final title = widget.title;
    final subtitle = widget.subtitle;
    final hasCustomBuilder = config.tooltipBuilder != null;

    return Padding(
      padding: config.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) FusionChartTitle(title: title, theme: theme),
          if (subtitle != null)
            FusionChartSubtitle(subtitle: subtitle, theme: theme),
          Expanded(
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, child) {
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    _updateCoordinateSystem(size);

                    if (_coordSystem != null) {
                      _interactiveState.updateCoordinateSystem(_coordSystem!);
                    }

                    // Build the chart
                    Widget chartWidget = MouseRegion(
                      onExit: _interactiveState.handlePointerExit,
                      child: Listener(
                        onPointerDown: _interactiveState.handlePointerDown,
                        onPointerMove: _interactiveState.handlePointerMove,
                        onPointerUp: _interactiveState.handlePointerUp,
                        onPointerCancel: _interactiveState.handlePointerCancel,
                        onPointerHover: _interactiveState.handlePointerHover,
                        onPointerSignal: _interactiveState.handlePointerSignal,
                        child: RawGestureDetector(
                          gestures: _interactiveState.getGestureRecognizers(),
                          child: Stack(
                            children: [
                              CustomPaint(
                                size: size,
                                painter: FusionStackedBarChartPainter(
                                  series: widget.series,
                                  coordSystem: _interactiveState.coordSystem,
                                  theme: theme,
                                  xAxis: widget.xAxis,
                                  yAxis: widget.yAxis,
                                  animationProgress: _animation.value,
                                  // Only pass tooltip data if NOT using custom builder
                                  stackedTooltipData: hasCustomBuilder
                                      ? null
                                      : _interactiveState.tooltipData,
                                  crosshairPosition: null,
                                  crosshairPoint: null,
                                  config: config,
                                  paintPool: _paintPool,
                                  shaderCache: _shaderCache,
                                  isStacked100: config.isStacked100,
                                  tooltipValueFormatter:
                                      config.tooltipValueFormatter,
                                  tooltipTotalFormatter:
                                      config.tooltipTotalFormatter,
                                ),
                              ),
                              // Selection rectangle overlay
                              if (_interactiveState.selectionRect != null)
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: FusionSelectionRectLayer(
                                      selectionRect:
                                          _interactiveState.selectionRect!,
                                      fillColor: theme.primaryColor.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderColor: theme.primaryColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );

                    // If custom builder, wrap with Stack for overlay tooltip
                    if (hasCustomBuilder) {
                      chartWidget = Stack(
                        clipBehavior: Clip.none,
                        children: [
                          chartWidget,
                          if (_interactiveState.tooltipData != null)
                            _buildCustomTooltip(
                              context,
                              _interactiveState.tooltipData!,
                              config,
                            ),
                        ],
                      );
                    }

                    return chartWidget;
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Builds a custom tooltip widget using the builder.
  Widget _buildCustomTooltip(
    BuildContext context,
    StackedTooltipData data,
    FusionStackedBarChartConfiguration config,
  ) {
    final info = FusionStackedTooltipInfo(
      categoryIndex: 0,
      categoryLabel: data.categoryLabel,
      segments: data.segments
          .map(
            (s) => FusionStackedSegment(
              seriesName: s.seriesName,
              color: s.seriesColor,
              value: s.value,
              percentage: s.percentage,
            ),
          )
          .toList(),
      totalValue: data.totalValue,
      isStacked100: config.isStacked100,
      hitSegmentIndex: data.hitSegmentIndex,
    );

    final customWidget = config.tooltipBuilder!(context, info);
    if (customWidget == null) {
      return const SizedBox.shrink();
    }

    // Position the custom tooltip
    return Positioned(
      left: data.screenPosition.dx,
      top: data.screenPosition.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -1.1),
        child: customWidget,
      ),
    );
  }

  void _updateCoordinateSystem(Size size) {
    final config = _stackedConfig;

    final pointCount = math.max(categoryPoints(widget.series).length, 1);

    // Coordinate system uses -0.5 to pointCount-0.5 for bar centering
    const minX = -0.5;
    final maxX = pointCount - 0.5;

    // Calculate nice Y-axis bounds using shared utility
    final (:minY, :maxY) = _calculateYBounds();

    // For margin calculation, use actual label positions (0 to pointCount-1)
    // This ensures correct label width calculations
    const marginMinX = 0.0;
    final marginMaxX = (pointCount - 1).toDouble();

    // Calculate dynamic margins based on axis labels
    final margins = FusionMarginCalculator.calculate(
      enableAxis: config.enableAxis,
      xAxis: widget.xAxis,
      yAxis: widget.yAxis,
      minX: marginMinX,
      maxX: marginMaxX,
      minY: minY,
      maxY: maxY,
    );

    final chartArea = Rect.fromLTRB(
      margins.left,
      margins.top,
      size.width - margins.right,
      size.height - margins.bottom,
    );

    _coordSystem = FusionCoordinateSystem(
      chartArea: chartArea,
      dataXMin: minX,
      dataXMax: maxX,
      dataYMin: minY,
      dataYMax: maxY,
    );
  }
}
