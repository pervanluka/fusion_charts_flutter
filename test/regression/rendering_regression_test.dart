import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';
import 'package:fusion_charts_flutter/src/rendering/engine/fusion_paint_pool.dart';
import 'package:fusion_charts_flutter/src/rendering/engine/fusion_render_context.dart';
import 'package:fusion_charts_flutter/src/rendering/engine/fusion_shader_cache.dart';
import 'package:fusion_charts_flutter/src/rendering/fusion_path_builder.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_crosshair_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_data_label_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_marker_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_reference_line_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_render_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_series_layer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_stacked_bar_series_renderer.dart';
import 'package:fusion_charts_flutter/src/rendering/layers/fusion_tooltip_layer.dart';

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _size = Size(100, 100);

typedef _Call = ({String name, List<dynamic> args, int? color});

/// Records draw calls, copying the colour because paints are pooled.
class _RecordingCanvas implements Canvas {
  final calls = <_Call>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.positionalArguments;
    calls.add((
      name: invocation.memberName.toString().split('"')[1],
      args: args,
      color: args.whereType<Paint>().firstOrNull?.color.toARGB32(),
    ));
    return null;
  }

  Iterable<_Call> named(String name) => calls.where((c) => c.name == name);

  /// Bounds of every rect or rounded rect filled or stroked in [color].
  List<Rect> rects(Color color) => [
    for (final c in calls)
      if (c.color == color.toARGB32())
        if (c.name == 'drawRRect')
          (c.args[0] as RRect).outerRect
        else if (c.name == 'drawRect')
          c.args[0] as Rect,
  ];

  /// X position of each painted text.
  List<double> get textX => [
    for (final c in named('drawParagraph')) (c.args[1] as Offset).dx,
  ];
}

/// Fails instead of hanging when a dash loop does not terminate.
class _GuardedPattern extends ListBase<double> {
  _GuardedPattern(this._values);

  final List<double> _values;
  int _reads = 0;

  @override
  int get length => _values.length;

  @override
  set length(int value) => throw UnsupportedError('fixed length');

  @override
  double operator [](int index) {
    if (++_reads > 1000) throw StateError('dash loop does not terminate');
    return _values[index];
  }

  @override
  void operator []=(int index, double value) =>
      throw UnsupportedError('read only');
}

FusionCoordinateSystem _coords({
  double xMin = 0,
  double xMax = 100,
  double yMin = 0,
  double yMax = 100,
  double height = 100,
}) => FusionCoordinateSystem(
  chartArea: Rect.fromLTWH(0, 0, 100, height),
  dataXMin: xMin,
  dataXMax: xMax,
  dataYMin: yMin,
  dataYMax: yMax,
);

FusionRenderContext _context(
  FusionCoordinateSystem coords, {
  FusionAxisConfiguration? xAxis,
}) => FusionRenderContext(
  chartArea: coords.chartArea,
  coordSystem: coords,
  theme: FusionLightTheme(),
  paintPool: FusionPaintPool(),
  shaderCache: FusionShaderCache(),
  xAxis: xAxis,
);

_RecordingCanvas _paint(FusionRenderLayer layer, [FusionCoordinateSystem? cs]) {
  final canvas = _RecordingCanvas();
  layer.paint(canvas, _size, _context(cs ?? _coords()));
  return canvas;
}

FusionLineSeries _line(
  List<FusionDataPoint> points, {
  MarkerShape shape = MarkerShape.circle,
  FusionDataLabelDisplay display = FusionDataLabelDisplay.all,
}) => FusionLineSeries(
  name: 'line',
  color: _red,
  dataPoints: points,
  showMarkers: true,
  markerSize: 16,
  markerShape: shape,
  showDataLabels: true,
  dataLabelDisplay: display,
);

FusionBarSeries _bar(String name, Color color, List<FusionDataPoint> points) =>
    FusionBarSeries(
      name: name,
      color: color,
      dataPoints: points,
      showDataLabels: true,
    );

void main() {
  group('dash patterns', () {
    test('a zero-length line pattern is solid instead of hanging', () {
      final path = Path()..lineTo(100, 0);
      final dashed = FusionPathBuilder.createDashedPath(
        path,
        _GuardedPattern([0, 0]),
      );
      expect(dashed.computeMetrics().single.length, 100);
    });

    test('a zero-length trackball pattern is solid instead of hanging', () {
      final canvas = _paint(
        FusionTooltipLayer(
          tooltipBehavior: FusionTooltipBehavior(
            position: FusionTooltipPosition.top,
            trackballLineDashPattern: _GuardedPattern([0, 0]),
          ),
          tooltipData: const TooltipRenderData(
            point: FusionDataPoint(50, 5),
            seriesName: 'line',
            seriesColor: _red,
            screenPosition: Offset(50, 95),
          ),
        ),
      );
      expect(canvas.named('drawLine'), hasLength(1));
    });

    List<_Call> referenceLine(List<double> pattern) => _paint(
      FusionReferenceLineLayer(
        annotations: [FusionReferenceLine(value: 50, lineDashPattern: pattern)],
      ),
    ).named('drawLine').toList();

    test('a zero-length reference line pattern is solid', () {
      expect(referenceLine([0, 0]).single.args[1], const Offset(100, 50));
    });

    test('a single-value reference line pattern repeats', () {
      expect(referenceLine([5]), hasLength(10));
    });

    test('a long reference line pattern covers the full width', () {
      final last = referenceLine([10, 10, 1, 1]).last;
      expect((last.args[1] as Offset).dx, greaterThan(85));
    });

    test('a single-value crosshair pattern repeats', () {
      final canvas = _paint(
        FusionCrosshairLayer(
          crosshairConfig: const FusionCrosshairConfiguration(
            lineDashArray: [5],
            showHorizontalLine: false,
          ),
          position: const Offset(50, 50),
        ),
      );
      expect(canvas.named('drawLine'), hasLength(10));
    });
  });

  group('reference line labels', () {
    test('a badge taller than the plot does not throw', () {
      final canvas = _paint(
        FusionReferenceLineLabelLayer(
          annotations: const [FusionReferenceLine(value: 50, label: 'avg')],
        ),
        _coords(height: 10),
      );
      expect(canvas.named('drawParagraph'), hasLength(1));
    });

    test('the dot sits on the bar when x values are not indices', () {
      final canvas = _paint(
        FusionReferenceLineLabelLayer(
          annotations: const [FusionReferenceLine(value: 80, showDot: true)],
          allSeries: [
            _bar('a', _red, const [
              FusionDataPoint(2020, 50),
              FusionDataPoint(2021, 80),
            ]),
          ],
        ),
        _coords(xMin: -0.5, xMax: 1.5),
      );
      expect(canvas.named('drawCircle').last.args[0], const Offset(75, 20));
    });
  });

  group('bar series', () {
    final coords = _coords(xMin: -0.5, xMax: 0.5);

    test('an empty first series does not hide the others', () {
      final canvas = _paint(
        FusionSeriesLayer(
          series: [
            _bar('a', _red, const []),
            _bar('b', _blue, const [FusionDataPoint(0, 50)]),
          ],
        ),
        coords,
      );
      expect(canvas.rects(_blue), hasLength(1));
    });

    test('series with equal name and colour are painted once each', () {
      final canvas = _paint(
        FusionSeriesLayer(
          series: [
            _bar('', _red, const [FusionDataPoint(0, 50)]),
            _bar('', _red, const [FusionDataPoint(0, 80)]),
          ],
        ),
        coords,
      );
      expect(canvas.rects(_red).map((r) => r.height), [50, 80]);
    });

    test('bars fit their category when the first series is shorter', () {
      final canvas = _paint(
        FusionSeriesLayer(
          series: [
            _bar('a', _red, const [FusionDataPoint(0, 50)]),
            _bar('b', _blue, const [
              FusionDataPoint(0, 50),
              FusionDataPoint(1, 50),
            ]),
          ],
        ),
        _coords(xMin: -0.5, xMax: 1.5),
      );
      final last = canvas.rects(_blue).last;
      expect(last.left, greaterThan(50));
      expect(last.right, lessThan(100));
    });
  });

  group('stacked bars', () {
    _RecordingCanvas render(
      List<FusionStackedBarSeries> series,
      FusionCoordinateSystem coords,
    ) {
      final canvas = _RecordingCanvas();
      const FusionStackedBarSeriesRenderer().render(
        canvas,
        _context(coords),
        series,
      );
      return canvas;
    }

    FusionStackedBarSeries stacked(
      Color color,
      List<double> values, {
      double borderRadius = 0,
      Color? borderColor,
    }) => FusionStackedBarSeries(
      name: '$color',
      color: color,
      borderRadius: borderRadius,
      borderColor: borderColor,
      borderWidth: 2,
      dataPoints: [
        for (final (i, y) in values.indexed) FusionDataPoint(i.toDouble(), y),
      ],
    );

    final signed = _coords(xMin: -0.5, xMax: 0.5, yMin: -50, yMax: 50);

    test('negative values stack down from zero, positive ones up', () {
      final canvas = render([
        stacked(_red, [30]),
        stacked(_blue, [-20]),
        stacked(Colors.green, [10]),
      ], signed);
      (double, double) span(Color c) {
        final rect = canvas.rects(c).single;
        return (rect.top, rect.bottom);
      }

      expect(span(_red), (20, 50));
      expect(span(_blue), (50, 70));
      expect(span(Colors.green), (10, 20));
    });

    test('a negative segment is rounded at its lower end', () {
      final canvas = render([
        stacked(_red, [-30], borderRadius: 8),
      ], signed);
      final rrect = canvas.named('drawRRect').single.args[0] as RRect;
      expect(rrect.tlRadius, Radius.zero);
      expect(rrect.blRadius, const Radius.circular(8));
    });

    test('points beyond the first series are drawn', () {
      final canvas = render([
        stacked(_red, [40]),
        stacked(_blue, [30, 20]),
      ], _coords(xMin: -0.5, xMax: 1.5));
      expect(canvas.rects(_blue).map((r) => r.height), [30, 20]);
    });

    test('the border follows the shape of the fill', () {
      final canvas = render([
        stacked(_red, [40], borderRadius: 8, borderColor: _blue),
      ], signed);
      final shapes = canvas.named('drawRRect').map((c) => c.args[0]).toList();
      expect(shapes, hasLength(2));
      expect(shapes[1], shapes[0]);
    });
  });

  group('grid', () {
    test('a dense explicit interval gets sparser but covers the plot', () {
      final canvas = _RecordingCanvas();
      FusionGridLayer(showHorizontal: false, showVertical: true).paint(
        canvas,
        _size,
        _context(
          _coords(xMax: 250),
          xAxis: const FusionAxisConfiguration(interval: 1),
        ),
      );
      final lines = canvas.named('drawLine');
      expect(lines.length, lessThanOrEqualTo(101));
      expect((lines.last.args[0] as Offset).dx, greaterThan(98));
    });

    test('exactly 100 steps include the last line', () {
      final canvas = _RecordingCanvas();
      FusionGridLayer(showHorizontal: false, showVertical: true).paint(
        canvas,
        _size,
        _context(_coords(), xAxis: const FusionAxisConfiguration(interval: 1)),
      );
      expect(canvas.named('drawLine'), hasLength(101));
    });
  });

  group('markers', () {
    test('points on the right and bottom plot edges are drawn', () {
      final canvas = _paint(
        FusionMarkerLayer(
          enableBorders: false,
          series: [
            _line(const [
              FusionDataPoint(0, 0),
              FusionDataPoint(50, 50),
              FusionDataPoint(100, 100),
            ]),
          ],
        ),
      );
      expect(canvas.named('drawCircle'), hasLength(3));
    });

    for (final shape in [MarkerShape.cross, MarkerShape.x]) {
      test('${shape.name} is visible with borders enabled', () async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
        FusionMarkerLayer(
          series: [
            _line(const [FusionDataPoint(50, 50)], shape: shape),
          ],
        ).paint(canvas, _size, _context(_coords()));
        final image = await recorder.endRecording().toImage(100, 100);
        final bytes = (await image.toByteData())!;
        const offset = (50 * 100 + 50) * 4;
        expect(bytes.getUint8(offset), greaterThan(200));
        expect(bytes.getUint8(offset + 1), lessThan(100));
      });
    }

    test('x is a diagonal cross', () {
      final canvas = _paint(
        FusionMarkerLayer(
          series: [
            _line(const [FusionDataPoint(50, 50)], shape: MarkerShape.x),
          ],
        ),
      );
      final lines = canvas.named('drawLine').toList();
      expect(lines, hasLength(2));
      for (final line in lines) {
        final delta = (line.args[1] as Offset) - (line.args[0] as Offset);
        expect(delta.dx.abs(), closeTo(delta.dy.abs(), 1e-9));
      }
    });
  });

  group('data labels', () {
    test('labels follow their bars when x values are not indices', () {
      final canvas = _paint(
        FusionDataLabelLayer(
          series: [
            _bar('a', _red, const [
              FusionDataPoint(2020, 50),
              FusionDataPoint(2021, 80),
            ]),
          ],
        ),
        _coords(xMin: -0.5, xMax: 1.5),
      );
      expect(canvas.textX, hasLength(2));
      expect(canvas.textX.first, lessThan(canvas.textX.last));
    });

    test('side-by-side bars get separate labels, overlapped ones share x', () {
      final series = [
        _bar('a', _red, const [FusionDataPoint(0, 50)]),
        _bar('b', _blue, const [FusionDataPoint(0, 80)]),
      ];
      List<double> labels({required bool sideBySide}) => _paint(
        FusionDataLabelLayer(
          series: series,
          enableSideBySideSeriesPlacement: sideBySide,
        ),
        _coords(xMin: -0.5, xMax: 0.5),
      ).textX;

      final [a, b] = labels(sideBySide: true);
      expect(a, lessThan(b));
      expect(labels(sideBySide: false).toSet(), hasLength(1));
    });

    test('missing values are skipped and do not affect the maximum', () {
      const points = [
        FusionDataPoint(0, 90),
        FusionDataPoint(50, double.nan),
        FusionDataPoint(100, 3),
      ];
      expect(
        _paint(FusionDataLabelLayer(series: [_line(points)])).textX,
        hasLength(2),
      );
      final max = _paint(
        FusionDataLabelLayer(
          series: [_line(points, display: FusionDataLabelDisplay.maxOnly)],
        ),
      );
      expect(max.textX.single, lessThan(50));
    });

    test('text painters are disposed after painting', () {
      var alive = 0;
      void track(ObjectEvent event) {
        if (event.object is! TextPainter) return;
        if (event is ObjectCreated) alive++;
        if (event is ObjectDisposed) alive--;
      }

      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );

      final series = [
        _line(const [FusionDataPoint(50, 50)]),
      ];
      _paint(FusionDataLabelLayer(series: series));
      _paint(
        FusionReferenceLineLabelLayer(
          annotations: const [FusionReferenceLine(value: 50, label: 'avg')],
        ),
      );
      _paint(
        FusionTooltipLayer(
          tooltipBehavior: const FusionTooltipBehavior(),
          tooltipData: const TooltipRenderData(
            point: FusionDataPoint(50, 50),
            seriesName: 'line',
            seriesColor: _red,
            screenPosition: Offset(50, 50),
          ),
        ),
      );
      expect(alive, 0);
    });
  });

  test('tooltip marker is drawn when the chart paints no data labels', () {
    int circles({required bool labels}) => _paint(
      FusionTooltipLayer(
        tooltipBehavior: const FusionTooltipBehavior(),
        dataLabelsEnabled: labels,
        allSeries: [
          _line(const [FusionDataPoint(50, 50)]),
        ],
        tooltipData: const TooltipRenderData(
          point: FusionDataPoint(50, 50),
          seriesName: 'line',
          seriesColor: _red,
          screenPosition: Offset(50, 50),
        ),
      ),
    ).named('drawCircle').length;

    expect(circles(labels: false), greaterThan(0));
    expect(circles(labels: true), 0);
  });

  group('shader cache', () {
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    const colors = [_red, _blue];
    const base = LinearGradient(colors: colors);

    test('reuses the shader of an equal gradient', () {
      final cache = FusionShaderCache();
      expect(
        cache.getShader(LinearGradient(colors: colors.toList()), bounds),
        same(cache.getShader(base, bounds)),
      );
    });

    test('distinguishes everything that changes the shader', () {
      final cache = FusionShaderCache();
      final shaders = {
        cache.getShader(base, bounds),
        cache.getShader(base, bounds.deflate(0.2)),
        cache.getShader(
          const LinearGradient(colors: colors, tileMode: TileMode.mirror),
          bounds,
        ),
        cache.getShader(
          const LinearGradient(colors: colors, transform: GradientRotation(1)),
          bounds,
        ),
        cache.getShader(
          const LinearGradient(colors: colors, stops: [0.001, 1]),
          bounds,
        ),
        cache.getShader(
          const LinearGradient(colors: colors, stops: [0.004, 1]),
          bounds,
        ),
      };
      expect(shaders, hasLength(6));
    });
  });
}
