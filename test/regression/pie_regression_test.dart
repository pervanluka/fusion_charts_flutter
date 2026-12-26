import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';
import 'package:fusion_charts_flutter/src/charts/pie/fusion_pie_chart_painter.dart';

const _red = Color(0xFFFF0000);
const _green = Color(0xFF00FF00);
const _blue = Color(0xFF0000FF);
const _static = FusionPieChartConfiguration(enableAnimation: false);

FusionPieSeries _series(
  List<double> values, {
  List<Color>? pointColors,
  PieSortMode sortMode = PieSortMode.none,
}) => FusionPieSeries(
  sortMode: sortMode,
  dataPoints: [
    for (final (i, v) in values.indexed)
      FusionPieDataPoint(v, label: 'p$i', color: pointColors?[i]),
  ],
);

List<ComputedPieSegment> _compute(
  FusionPieSeries series, [
  FusionPieChartConfiguration config = _static,
]) => FusionPieSegmentComputer(
  series: series,
  config: config,
  center: const Offset(200, 200),
  availableRadius: 100,
  defaultPalette: FusionColorPalette.material,
).compute();

Widget _host(
  FusionPieSeries series, {
  FusionPieChartConfiguration? config = _static,
  void Function(int, FusionPieSeries)? onTap,
  void Function(Set<int>)? onSelection,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 400,
        height: 300,
        child: FusionPieChart(
          series: series,
          config: config,
          onSegmentTap: onTap,
          onSelectionChanged: onSelection,
        ),
      ),
    ),
  ),
);

final _chart = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is FusionPieChartPainter,
);

FusionPieChartPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_chart).painter! as FusionPieChartPainter;

ComputedPieSegment _slice(WidgetTester tester, String label) =>
    _painter(tester).segments.firstWhere((s) => s.label == label);

Offset _centerOf(WidgetTester tester, String label) =>
    tester.getTopLeft(_chart) + _slice(tester, label).centroid;

/// Lets tooltip and selection timers finish.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

void main() {
  group('widget updates', () {
    testWidgets('new values with the same slice count are shown', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_series([50, 50])));
      await tester.pumpWidget(_host(_series([90, 10])));

      expect(_painter(tester).segments.map((s) => s.value), [90, 10]);
    });

    testWidgets('pie-specific configuration changes are applied', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_series([10, 30, 60])));
      await tester.pumpWidget(
        _host(
          _series([10, 30, 60]),
          config: const FusionPieChartConfiguration(
            enableAnimation: false,
            innerRadiusPercent: 0.5,
            sortMode: PieSortMode.descending,
          ),
        ),
      );

      final segments = _painter(tester).segments;
      expect(segments.map((s) => s.value), [60, 30, 10]);
      expect(segments.first.innerRadius, greaterThan(0));
    });

    testWidgets('the latest onSegmentTap closure is used', (tester) async {
      var called = '';
      await tester.pumpWidget(
        _host(_series([1, 1]), onTap: (_, _) => called = 'old'),
      );
      await tester.pumpWidget(
        _host(_series([1, 1]), onTap: (_, _) => called = 'new'),
      );
      await tester.tapAt(_centerOf(tester, 'p0'));
      await _settle(tester);

      expect(called, 'new');
    });

    testWidgets('selection survives a parent rebuild with inline config', (
      tester,
    ) async {
      late StateSetter rebuild;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (_, setState) {
            rebuild = setState;
            return _host(
              _series([1, 1]),
              config: FusionPieChartConfiguration(
                tooltipBehavior: FusionTooltipBehavior(
                  duration: Duration(seconds: [3].first),
                ),
              ),
              onSelection: (_) => rebuild(() {}),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('p0'));
      await tester.pump();

      expect(_painter(tester).selectedIndices, {0});
      expect(_painter(tester).animationProgress, 1.0);
      await _settle(tester);
    });

    testWidgets('selection follows its slice when new values re-sort the pie', (
      tester,
    ) async {
      FusionPieSeries sorted(List<double> v) =>
          _series(v, sortMode: PieSortMode.descending);
      await tester.pumpWidget(_host(sorted([10, 60, 30])));
      await tester.tap(find.text('p1'));
      await tester.pumpWidget(_host(sorted([80, 5, 30])));

      expect(_slice(tester, 'p1').index, 2);
      expect(_slice(tester, 'p1').isSelected, isTrue);
      expect(_painter(tester).segments.where((s) => s.isSelected).length, 1);
      await _settle(tester);
    });

    testWidgets('selection resets when the slice count changes', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_series([1, 1, 1])));
      await tester.tap(find.text('p2'));
      await tester.pumpWidget(_host(_series([1, 1])));

      expect(_painter(tester).selectedIndices, isEmpty);
      await _settle(tester);
    });

    testWidgets('disabling animation later is honoured', (tester) async {
      await tester.pumpWidget(_host(_series([1, 1]), config: null));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(_series([1, 1, 1])));

      expect(_painter(tester).animationProgress, 1.0);
    });

    test('equality covers values and pie-specific settings', () {
      expect(_series([50, 50]), isNot(_series([90, 10])));
      expect(_series([50, 50]), _series([50, 50]));
      expect(_series([50, 50]).hashCode, _series([50, 50]).hashCode);
      expect(
        const FusionPieChartConfiguration(innerRadiusPercent: 0.5),
        isNot(const FusionPieChartConfiguration()),
      );
      expect(
        FusionPieChartConfiguration(startAngle: [10.0].first),
        const FusionPieChartConfiguration(startAngle: 10),
      );
    });
  });

  group('geometry', () {
    test('counter-clockwise slices tile the circle in reverse order', () {
      final segments = _compute(
        _series([30, 70]),
        const FusionPieChartConfiguration(
          direction: PieDirection.counterClockwise,
        ),
      );

      int? sliceAt(double angle) {
        final point = FusionPolarMath.pointOnCircle(
          const Offset(200, 200),
          50,
          angle,
        );
        final drawn = segments.where((s) => s.path.contains(point));
        expect(drawn.length, 1, reason: 'angle $angle');
        expect(drawn.single.containsPoint(point), isTrue);
        return drawn.single.index;
      }

      for (var angle = 0.5; angle < 360; angle++) {
        sliceAt(angle);
      }
      expect(sliceAt(-91), 0, reason: "first slice is left of 12 o'clock");
      expect(sliceAt(-89), 1);
    });

    for (final position in [
      LegendPosition.left,
      LegendPosition.right,
      LegendPosition.top,
      LegendPosition.bottom,
    ]) {
      testWidgets('legend ${position.name}: pie is centred in its area', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            _series([1, 1]),
            config: FusionPieChartConfiguration(
              enableAnimation: false,
              legendPosition: position,
            ),
          ),
        );
        final area = tester.getSize(_chart);
        final center = _painter(tester).center;

        expect(center.dx, moreOrLessEquals(area.width / 2));
        expect(center.dy, moreOrLessEquals(area.height / 2));
      });
    }

    testWidgets('series centerWidget gets the donut hole of the series', (
      tester,
    ) async {
      const key = Key('center');
      await tester.pumpWidget(
        _host(
          FusionPieSeries(
            innerRadiusPercent: 0.6,
            centerWidget: const SizedBox(key: key, width: 20, height: 20),
            dataPoints: const [FusionPieDataPoint(1)],
          ),
        ),
      );

      expect(tester.getSize(find.byKey(key)), const Size(20, 20));
    });
  });

  group('sorting and grouping', () {
    test('slices keep their own colour when sorted', () {
      final segments = _compute(
        _series(
          [10, 60, 30],
          pointColors: [_red, _green, _blue],
          sortMode: PieSortMode.descending,
        ),
      );

      expect(segments.map((s) => s.color), [_green, _blue, _red]);
      expect(segments.map((s) => s.originalIndex), [1, 2, 0]);
    });

    test('automatic colours still follow the drawing order', () {
      final segments = _compute(
        _series([10, 60, 30], sortMode: PieSortMode.descending),
      );

      expect(segments.map((s) => s.color), [
        for (var i = 0; i < 3; i++) FusionColorPalette.material.colorAt(i),
      ]);
    });

    test('grouped slice uses groupColor and has original index -1', () {
      final segments = _compute(
        _series([1, 1, 98], pointColors: [_red, _green, _blue]),
        const FusionPieChartConfiguration(
          groupSmallSegments: true,
          groupColor: Color(0xFF123456),
        ),
      );

      expect(segments.map((s) => s.color), [_blue, const Color(0xFF123456)]);
      expect(segments.map((s) => s.originalIndex), [2, -1]);
    });

    testWidgets('only the flagged slice is exploded in a sorted pie', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          FusionPieSeries(
            sortMode: PieSortMode.descending,
            dataPoints: const [
              FusionPieDataPoint(10, label: 'a', explode: true),
              FusionPieDataPoint(60, label: 'b'),
            ],
          ),
        ),
      );

      expect(_slice(tester, 'a').isExploded, isTrue);
      expect(_slice(tester, 'b').isExploded, isFalse);
    });

    testWidgets('callbacks report the original data point index', (
      tester,
    ) async {
      final tapped = <int>[];
      Set<int>? selected;
      await tester.pumpWidget(
        _host(
          _series([1, 60, 38, 1], sortMode: PieSortMode.ascending),
          config: const FusionPieChartConfiguration(
            enableAnimation: false,
            groupSmallSegments: true,
          ),
          onTap: (index, _) => tapped.add(index),
          onSelection: (indices) => selected = indices,
        ),
      );
      await tester.tapAt(_centerOf(tester, 'p1'));
      await tester.tapAt(_centerOf(tester, 'Other'));
      await tester.tap(find.text('p2'));

      expect(tapped, [1, -1]);
      expect(selected, {2});
      await _settle(tester);
    });
  });

  group('interaction', () {
    const explodeOnSelection = FusionPieChartConfiguration(
      enableAnimation: false,
      explodeOnSelection: true,
    );

    testWidgets('explodeOnSelection explodes only the selected slice', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(_series([1, 1]), config: explodeOnSelection),
      );
      for (final label in ['p0', 'p1']) {
        final gesture = await tester.startGesture(_centerOf(tester, label));
        await tester.pump();
        expect(
          _painter(tester).segments.where((s) => s.isExploded).single.label,
          label,
        );
        await gesture.up();
      }
      await _settle(tester);

      expect(_painter(tester).segments.any((s) => s.isExploded), isFalse);
    });

    testWidgets('explodeOnHover explodes the hovered slice', (tester) async {
      await tester.pumpWidget(
        _host(
          _series([1, 1]),
          config: const FusionPieChartConfiguration(
            enableAnimation: false,
            explodeOnHover: true,
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(_centerOf(tester, 'p0'));
      await tester.pump();
      expect(_slice(tester, 'p0').isExploded, isTrue);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(_slice(tester, 'p0').isExploded, isFalse);
      await mouse.removePointer();
    });

    for (final mode in [
      FusionTooltipActivationMode.hover,
      FusionTooltipActivationMode.longPress,
      FusionTooltipActivationMode.none,
    ]) {
      testWidgets('tap and selection work with ${mode.name} tooltips', (
        tester,
      ) async {
        var taps = 0;
        await tester.pumpWidget(
          _host(
            _series([1, 1]),
            config: FusionPieChartConfiguration(
              enableAnimation: false,
              tooltipBehavior: FusionTooltipBehavior(activationMode: mode),
            ),
            onTap: (_, _) => taps++,
          ),
        );
        final gesture = await tester.startGesture(_centerOf(tester, 'p0'));
        await tester.pump();

        expect(taps, 1);
        expect(_painter(tester).selectedIndices, {0});
        await gesture.up();
        await _settle(tester);
      });
    }

    testWidgets('selection callback receives a snapshot', (tester) async {
      final received = <Set<int>>[];
      await tester.pumpWidget(
        _host(_series([1, 1]), onSelection: received.add),
      );
      await tester.tapAt(_centerOf(tester, 'p0'));
      await _settle(tester);

      expect(received, [
        {0},
        <int>{},
      ]);
    });

    testWidgets('dragging to another slice reports the new selection', (
      tester,
    ) async {
      final received = <Set<int>>[];
      await tester.pumpWidget(
        _host(_series([1, 1]), onSelection: received.add),
      );
      final gesture = await tester.startGesture(_centerOf(tester, 'p0'));
      await gesture.moveTo(_centerOf(tester, 'p1'));
      await gesture.moveBy(const Offset(1, 1));

      expect(received, [
        {0},
        {1},
      ]);
      await gesture.up();
      await _settle(tester);
    });

    testWidgets('legend taps respect enableSelection', (tester) async {
      var changes = 0;
      await tester.pumpWidget(
        _host(
          _series([1, 1]),
          config: const FusionPieChartConfiguration(
            enableAnimation: false,
            enableSelection: false,
          ),
          onSelection: (_) => changes++,
        ),
      );
      await tester.tap(find.text('p0'));

      expect(changes, 0);
    });

    testWidgets('disabled slices ignore taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          FusionPieSeries(
            dataPoints: const [
              FusionPieDataPoint(1, label: 'off', enabled: false),
              FusionPieDataPoint(1, label: 'on'),
            ],
          ),
          onTap: (_, _) => taps++,
        ),
      );
      await tester.tapAt(_centerOf(tester, 'off'));
      expect(taps, 0);
      await tester.tapAt(_centerOf(tester, 'on'));
      expect(taps, 1);
      await _settle(tester);
    });

    test('hidden slices are not rendered but keep their share', () {
      final segments = _compute(
        FusionPieSeries(
          dataPoints: const [
            FusionPieDataPoint(1, visible: false),
            FusionPieDataPoint(3),
          ],
        ),
      );

      expect(segments.single.originalIndex, 1);
      expect(segments.single.percentage, 75);
      expect(segments.single.startAngle, 0);
    });
  });
}
