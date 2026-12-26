import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';
import 'package:fusion_charts_flutter/src/charts/base/fusion_series_data.dart';

import 'cartesian_test_helpers.dart';

const _zoomable = FusionChartConfiguration(
  enableZoom: true,
  enablePanning: true,
);

const _instantZoom = FusionChartConfiguration(
  enableZoom: true,
  zoomBehavior: FusionZoomConfiguration(
    animateZoom: false,
    requireModifierForWheelZoom: false,
  ),
);

Future<void> _wheelZoomIn(WidgetTester tester, Type chart) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(
      position: globalOf(tester, chart, const Offset(200, 120)),
      scrollDelta: const Offset(0, -100),
    ),
  );
  await tester.pump();
}

Future<void> _doubleTap(WidgetTester tester, Type chart) async {
  final position = globalOf(tester, chart, const Offset(200, 120));
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(position);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  group('tap callbacks', () {
    testWidgets('line chart reports tapped and long-pressed points', (
      tester,
    ) async {
      final taps = <String>[];
      final presses = <String>[];
      await tester.pumpWidget(
        app(
          FusionLineChart(
            series: [
              line([10, 50, 20]),
            ],
            onPointTap: (p, name) => taps.add('$name:${p.y}'),
            onPointLongPress: (p, name) => presses.add('$name:${p.y}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final position = globalOf(
        tester,
        FusionLineChart,
        linePainter(
          tester,
        ).coordSystem.dataToScreen(const FusionDataPoint(1, 50)),
      );

      await tester.tapAt(position);
      await tester.pump(const Duration(seconds: 5));
      await tester.longPressAt(position);
      await tester.pump(const Duration(seconds: 5));

      expect(taps, ['a:50.0']);
      expect(presses, ['a:50.0']);
    });

    testWidgets('bar chart reports tapped and long-pressed bars', (
      tester,
    ) async {
      final taps = <String>[];
      final presses = <String>[];
      await tester.pumpWidget(
        app(
          FusionBarChart(
            series: [
              bar([10, 50, 20]),
            ],
            onBarTap: (p, name) => taps.add('$name:${p.y}'),
            onBarLongPress: (p, name) => presses.add('$name:${p.y}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final position = globalOf(
        tester,
        FusionBarChart,
        barPainter(
          tester,
        ).coordSystem.dataToScreen(const FusionDataPoint(1, 20)),
      );

      await tester.tapAt(position);
      await tester.pump(const Duration(seconds: 5));
      await tester.longPressAt(position);
      await tester.pump(const Duration(seconds: 5));

      expect(taps, ['a:50.0']);
      expect(presses, ['a:50.0']);
    });

    testWidgets('stacked chart reports the segment under the finger', (
      tester,
    ) async {
      final taps = <String>[];
      await tester.pumpWidget(
        app(
          FusionStackedBarChart(
            series: [
              stack([10]),
              stack([-20], name: 'b'),
              stack([30], name: 'c'),
              stack([-40], name: 'd'),
            ],
            onBarTap: (p, name) => taps.add(name),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final coords = stackedPainter(tester).coordSystem;

      // Positives stack up to 10 and 40, negatives down to -20 and -60
      for (final y in [5.0, 25.0, -10.0, -40.0]) {
        await tester.tapAt(
          globalOf(
            tester,
            FusionStackedBarChart,
            coords.dataToScreen(FusionDataPoint(0, y)),
          ),
        );
        await tester.pump(const Duration(seconds: 5));
      }

      expect(taps, ['a', 'c', 'b', 'd']);
    });

    testWidgets('stacked chart separates side-by-side groups', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(
        app(
          FusionStackedBarChart(
            series: [
              stack([50], group: 'x'),
              stack([50], name: 'b', group: 'y'),
            ],
            onBarTap: (p, name) => taps.add(name),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final coords = stackedPainter(tester).coordSystem;

      for (final x in [-0.2, 0.2]) {
        await tester.tapAt(
          globalOf(
            tester,
            FusionStackedBarChart,
            coords.dataToScreen(FusionDataPoint(x, 20)),
          ),
        );
        await tester.pump(const Duration(seconds: 5));
      }

      expect(taps, ['a', 'b']);
    });
  });

  group('data shapes', () {
    testWidgets('bar charts accept empty series', (tester) async {
      for (final chart in [
        FusionBarChart(series: [bar([])]),
        FusionBarChart(
          series: [
            bar([]),
            bar([1, 2], name: 'b'),
          ],
        ),
        FusionStackedBarChart(series: [stack([])]),
        FusionStackedBarChart(
          series: [
            stack([]),
            stack([1, 2], name: 'b'),
          ],
        ),
      ]) {
        await tester.pumpWidget(app(chart));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('categories follow the longest series', (tester) async {
      await tester.pumpWidget(
        app(
          FusionBarChart(
            series: [
              bar([1, 2]),
              bar([1, 2, 3, 4], name: 'b'),
            ],
          ),
        ),
      );
      expect(barPainter(tester).coordSystem.dataXMax, 3.5);

      await tester.pumpWidget(
        app(
          FusionStackedBarChart(
            series: [
              stack([1, 2]),
              stack([1, 2, 30, 4], name: 'b'),
            ],
          ),
        ),
      );
      expect(stackedPainter(tester).coordSystem.dataXMax, 3.5);
      expect(
        stackedPainter(tester).coordSystem.dataYMax,
        greaterThanOrEqualTo(30),
      );
    });

    testWidgets('negative bars are inside the Y range', (tester) async {
      for (final ys in [
        [5.0, -8.0],
        [-5.0, -8.0],
      ]) {
        await tester.pumpWidget(app(FusionBarChart(series: [bar(ys)])));
        expect(barPainter(tester).coordSystem.dataYMin, lessThanOrEqualTo(-8));
        expect(
          barPainter(tester).coordSystem.dataYMax,
          greaterThanOrEqualTo(0),
        );
      }
    });

    testWidgets('stacked range sums positives and negatives separately', (
      tester,
    ) async {
      final series = [
        stack([10]),
        stack([-20], name: 'b'),
        stack([30], name: 'c'),
        stack([-40], name: 'd'),
      ];
      await tester.pumpWidget(app(FusionStackedBarChart(series: series)));
      expect(
        stackedPainter(tester).coordSystem.dataYMin,
        lessThanOrEqualTo(-60),
      );
      expect(
        stackedPainter(tester).coordSystem.dataYMax,
        greaterThanOrEqualTo(40),
      );

      await tester.pumpWidget(
        app(
          FusionStackedBarChart(
            series: series,
            config: const FusionStackedBarChartConfiguration(
              isStacked100: true,
            ),
          ),
        ),
      );
      expect(stackedPainter(tester).coordSystem.dataYMin, -100);
      expect(stackedPainter(tester).coordSystem.dataYMax, 100);
    });

    testWidgets('hidden stacked series do not affect the scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          FusionStackedBarChart(
            series: [
              stack([10, 10]),
              stack([1000, 1000], name: 'b', visible: false),
            ],
          ),
        ),
      );
      expect(stackedPainter(tester).coordSystem.dataYMax, lessThan(50));
    });

    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      testWidgets('$bad values do not affect the range', (tester) async {
        final ys = [1.0, bad, 3.0, bad];

        await tester.pumpWidget(app(FusionLineChart(series: [line(ys)])));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(linePainter(tester).coordSystem.dataYMax, lessThan(10));

        await tester.pumpWidget(app(FusionBarChart(series: [bar(ys)])));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(barPainter(tester).coordSystem.dataYMax, lessThan(10));

        expect(stackedValueRange([stack(ys)]), (min: 0.0, max: 3.0));
      });
    }
  });

  group('axis bounds', () {
    test('one configured bound beyond the data gives a valid range', () {
      const below = FusionAxisConfiguration(max: -50);
      const above = FusionAxisConfiguration(min: 50);

      final yAbove = ChartBoundsCalculator.calculateNiceYBounds(
        dataMinY: 1,
        dataMaxY: 3,
        yAxisConfig: above,
      );
      final yBelow = ChartBoundsCalculator.calculateNiceYBounds(
        dataMinY: 1,
        dataMaxY: 3,
        yAxisConfig: below,
      );
      final xAbove = ChartBoundsCalculator.calculateNiceXBounds(
        dataMinX: 0,
        dataMaxX: 2,
        xAxisConfig: above,
      );
      final xBelow = ChartBoundsCalculator.calculateNiceXBounds(
        dataMinX: 0,
        dataMaxX: 2,
        xAxisConfig: below,
      );

      expect(yAbove.minY, 50);
      expect(yAbove.maxY, greaterThan(50));
      expect(yBelow.maxY, -50);
      expect(yBelow.minY, lessThan(-50));
      expect(xAbove, (minX: 50.0, maxX: 52.0));
      expect(xBelow, (minX: -52.0, maxX: -50.0));
    });

    test('bounds of the axis type are used unless configured directly', () {
      final y = ChartBoundsCalculator.calculateNiceYBounds(
        dataMinY: 1,
        dataMaxY: 3,
        yAxisConfig: const FusionAxisConfiguration(
          axisType: FusionNumericAxis(min: -10, max: 40),
          max: 20,
        ),
      );
      expect(y, (minY: -10.0, maxY: 20.0));

      final start = DateTime(2025);
      final end = DateTime(2026);
      final x = ChartBoundsCalculator.calculateNiceXBounds(
        dataMinX: 0,
        dataMaxX: 1,
        xAxisConfig: FusionAxisConfiguration(
          axisType: FusionDateTimeAxis(min: start, max: end),
        ),
      );
      expect(x.minX, start.millisecondsSinceEpoch);
      expect(x.maxX, end.millisecondsSinceEpoch);
    });

    testWidgets('bar charts apply axis-only changes', (tester) async {
      final bars = [
        bar([10, 50]),
      ];
      final stacks = [
        stack([10, 50]),
      ];
      for (final max in [100.0, 200.0]) {
        final yAxis = FusionAxisConfiguration(min: 5, max: max);

        await tester.pumpWidget(
          app(
            Column(
              children: [
                Expanded(
                  child: FusionBarChart(series: bars, yAxis: yAxis),
                ),
                Expanded(
                  child: FusionStackedBarChart(series: stacks, yAxis: yAxis),
                ),
              ],
            ),
          ),
        );

        expect(barPainter(tester).coordSystem.dataYMax, max);
        expect(stackedPainter(tester).coordSystem.dataYMax, max);
        expect(stackedPainter(tester).coordSystem.dataYMin, 5);
      }
    });
  });

  group('parent rebuilds', () {
    testWidgets('equal inline series do not restart the animation', (
      tester,
    ) async {
      Widget build() => app(
        Column(
          children: [
            Expanded(
              child: FusionLineChart(
                series: [
                  line([10]),
                ],
              ),
            ),
            Expanded(
              child: FusionBarChart(
                series: [
                  bar([10, 50]),
                ],
              ),
            ),
            Expanded(
              child: FusionStackedBarChart(
                series: [
                  stack([10, 50]),
                ],
              ),
            ),
          ],
        ),
      );
      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      await tester.pumpWidget(build());
      await tester.pump();

      expect(linePainter(tester).animationProgress, 1);
      expect(barPainter(tester).animationProgress, 1);
      expect(stackedPainter(tester).animationProgress, 1);
    });

    testWidgets('changed bar data still animates', (tester) async {
      await tester.pumpWidget(
        app(
          FusionBarChart(
            series: [
              bar([10, 50]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        app(
          FusionBarChart(
            series: [
              bar([10, 60]),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(barPainter(tester).animationProgress, lessThan(1));
    });

    testWidgets('a new range animates for descending x values', (tester) async {
      Widget build(double offset) => app(
        FusionLineChart(
          series: [
            FusionLineSeries(
              name: 'a',
              color: Colors.blue,
              dataPoints: [
                for (var i = 9; i >= 0; i--) FusionDataPoint(offset + i, 5),
              ],
            ),
          ],
        ),
      );
      await tester.pumpWidget(build(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(build(1000));
      await tester.pump();

      expect(linePainter(tester).animationProgress, lessThan(1));
    });

    testWidgets('disabling the animation at runtime shows the full chart', (
      tester,
    ) async {
      Widget build({required bool animate}) {
        final config = FusionChartConfiguration(enableAnimation: animate);
        return app(
          Column(
            children: [
              Expanded(
                child: FusionLineChart(
                  config: config,
                  series: [
                    line([1, 2]),
                  ],
                ),
              ),
              Expanded(
                child: FusionBarChart(
                  config: config,
                  series: [
                    bar([1, 2]),
                  ],
                ),
              ),
              Expanded(
                child: FusionStackedBarChart(
                  config: config,
                  series: [
                    stack([1, 2]),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      await tester.pumpWidget(build(animate: true));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(build(animate: false));

      expect(linePainter(tester).animationProgress, 1);
      expect(barPainter(tester).animationProgress, 1);
      expect(stackedPainter(tester).animationProgress, 1);

      // The replaced controller must not leave an active ticker behind
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('zoom and tooltip survive a rebuild with equal data', (
      tester,
    ) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      Widget build() => app(
        FusionLineChart(
          controller: controller,
          config: _zoomable,
          series: [
            line([10, 50, 20]),
          ],
        ),
      );
      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      controller.zoomIn();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final zoomed = linePainter(tester).coordSystem;
      expect(zoomed.dataXRange, lessThan(2));
      expect(controller.isZoomed, isTrue);

      final gesture = await tester.startGesture(
        globalOf(
          tester,
          FusionLineChart,
          zoomed.dataToScreen(const FusionDataPoint(1, 50)),
        ),
      );
      await tester.pump();
      expect(linePainter(tester).tooltipData, isNotNull);
      await tester.pumpWidget(build());

      expect(linePainter(tester).tooltipData, isNotNull);
      expect(linePainter(tester).coordSystem.dataXRange, zoomed.dataXRange);

      await gesture.up();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a new data range replaces zoom and tooltip', (tester) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      Widget build(List<double> ys) => app(
        FusionLineChart(
          controller: controller,
          config: _instantZoom,
          series: [line(ys)],
        ),
      );
      await tester.pumpWidget(build([10, 50, 20]));
      await tester.pumpAndSettle();
      controller.zoomIn();
      await tester.pump();
      final gesture = await tester.startGesture(
        globalOf(tester, FusionLineChart, const Offset(200, 120)),
      );
      await tester.pump();
      await tester.pumpWidget(build([10, 50, 20, 30, 40, 50]));

      expect(linePainter(tester).coordSystem.dataXMax, 5);
      expect(linePainter(tester).tooltipData, isNull);

      await gesture.up();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('interaction settings can change at runtime', (tester) async {
      final series = [
        line([10, 50, 20]),
      ];
      await tester.pumpWidget(app(FusionLineChart(series: series)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        app(
          FusionLineChart(
            series: series,
            config: _instantZoom.copyWith(enableTooltip: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        globalOf(tester, FusionLineChart, const Offset(200, 120)),
      );
      await tester.pump();
      expect(linePainter(tester).tooltipData, isNull);
      await gesture.up();
      await tester.pump(const Duration(seconds: 5));

      await _wheelZoomIn(tester, FusionLineChart);
      expect(linePainter(tester).coordSystem.dataXRange, lessThan(2));
    });

    testWidgets('painters repaint when config or an axis changes', (
      tester,
    ) async {
      final lines = [
        line([1, 2]),
      ];
      final bars = [
        bar([1, 2]),
      ];
      final stacks = [
        stack([1, 2]),
      ];
      Widget build({FusionChartConfiguration? config, String? title}) {
        final axis = FusionAxisConfiguration(title: title);
        return app(
          Column(
            children: [
              Expanded(
                child: FusionLineChart(
                  series: lines,
                  config: config,
                  xAxis: axis,
                ),
              ),
              Expanded(
                child: FusionBarChart(
                  series: bars,
                  config: config,
                  xAxis: axis,
                ),
              ),
              Expanded(
                child: FusionStackedBarChart(
                  series: stacks,
                  config: config,
                  xAxis: axis,
                ),
              ),
            ],
          ),
        );
      }

      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      for (final next in [
        build(title: 'Month'),
        build(config: const FusionChartConfiguration(enableGrid: false)),
      ]) {
        final oldLine = linePainter(tester);
        final oldBar = barPainter(tester);
        final oldStacked = stackedPainter(tester);
        await tester.pumpWidget(next);

        expect(linePainter(tester).shouldRepaint(oldLine), isTrue);
        expect(barPainter(tester).shouldRepaint(oldBar), isTrue);
        expect(stackedPainter(tester).shouldRepaint(oldStacked), isTrue);
      }
    });
  });

  testWidgets('bar chart keeps annotations of a plain configuration', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        FusionBarChart(
          series: [
            bar([10, 50]),
          ],
          config: const FusionChartConfiguration(
            annotations: [FusionReferenceLine(value: 30)],
          ),
        ),
      ),
    );
    expect(barPainter(tester).config!.annotations, hasLength(1));
  });

  group('zoom and pan', () {
    testWidgets('double tap zooms', (tester) async {
      await tester.pumpWidget(
        app(
          FusionLineChart(
            config: _zoomable,
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _doubleTap(tester, FusionLineChart);
      expect(linePainter(tester).coordSystem.dataXRange, closeTo(1, 0.01));

      await tester.pumpWidget(
        app(
          FusionBarChart(
            config: _zoomable,
            series: [
              bar([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _doubleTap(tester, FusionBarChart);
      expect(barPainter(tester).coordSystem.dataXRange, closeTo(1.5, 0.01));
    });

    for (final stacked in [false, true]) {
      testWidgets('dragging pans a zoomed ${stacked ? 'stacked ' : ''}'
          'bar chart', (tester) async {
        final controller = FusionChartController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          app(
            stacked
                ? FusionStackedBarChart(
                    controller: controller,
                    config: _zoomable,
                    series: [
                      stack([10, 50, 20, 30]),
                    ],
                  )
                : FusionBarChart(
                    controller: controller,
                    config: _zoomable,
                    series: [
                      bar([10, 50, 20, 30]),
                    ],
                  ),
          ),
        );
        await tester.pumpAndSettle();
        controller.zoomIn();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        double left() => stacked
            ? stackedPainter(tester).coordSystem.dataXMin
            : barPainter(tester).coordSystem.dataXMin;
        final before = left();

        final gesture = await tester.startGesture(
          globalOf(
            tester,
            stacked ? FusionStackedBarChart : FusionBarChart,
            const Offset(300, 120),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await gesture.moveBy(const Offset(-30, 0));
          await tester.pump();
        }
        final after = left();
        await gesture.up();
        await tester.pump(const Duration(seconds: 5));

        expect(after, greaterThan(before + 0.1));
      });
    }

    testWidgets('programmatic zoom repaints without animation', (tester) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          FusionLineChart(
            controller: controller,
            config: _instantZoom,
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.zoomIn();
      await tester.pump();

      expect(linePainter(tester).coordSystem.dataXRange, lessThan(2));
    });

    testWidgets('reset wins over a running zoom animation', (tester) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          FusionLineChart(
            controller: controller,
            config: _zoomable,
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.zoomIn();
      await tester.pump(const Duration(milliseconds: 100));
      controller.resetZoom();
      await tester.pump(const Duration(seconds: 1));

      expect(linePainter(tester).coordSystem.dataXRange, 2);
    });

    testWidgets('zoom mode x leaves the Y range alone', (tester) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          FusionLineChart(
            controller: controller,
            config: const FusionChartConfiguration(
              enableZoom: true,
              zoomBehavior: FusionZoomConfiguration(
                zoomMode: FusionZoomMode.x,
                animateZoom: false,
              ),
            ),
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = linePainter(tester).coordSystem.dataYRange;
      controller.zoomIn();
      await tester.pump();

      expect(linePainter(tester).coordSystem.dataYRange, before);
      expect(linePainter(tester).coordSystem.dataXRange, lessThan(2));
    });

    testWidgets('wheel zoom on a single point does not crash', (tester) async {
      await tester.pumpWidget(
        app(
          FusionLineChart(
            config: _instantZoom,
            series: [
              line([10]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _wheelZoomIn(tester, FusionLineChart);

      expect(tester.takeException(), isNull);
    });
  });

  group('FusionChartController', () {
    testWidgets('listeners may rebuild while charts mount and unmount', (
      tester,
    ) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      Widget build({required bool showChart}) => app(
        Column(
          children: [
            ListenableBuilder(
              listenable: controller,
              builder: (_, _) => Text('attached ${controller.isAttached}'),
            ),
            if (showChart)
              Expanded(
                child: FusionLineChart(
                  controller: controller,
                  series: [
                    line([1, 2, 3]),
                  ],
                ),
              ),
          ],
        ),
      );

      await tester.pumpWidget(build(showChart: true));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('attached true'), findsOneWidget);

      await tester.pumpWidget(build(showChart: false));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('attached false'), findsOneWidget);
    });

    testWidgets('stays attached when one chart replaces another', (
      tester,
    ) async {
      final controller = FusionChartController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(
          FusionLineChart(
            controller: controller,
            series: [
              line([1, 2, 3]),
            ],
          ),
        ),
      );
      await tester.pumpWidget(
        app(
          FusionBarChart(
            controller: controller,
            series: [
              bar([1, 2, 3]),
            ],
          ),
        ),
      );

      expect(controller.isAttached, isTrue);
    });
  });

  group('tooltip timers', () {
    testWidgets('hover shows the tooltip after the activation delay', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          FusionLineChart(
            config: const FusionChartConfiguration(
              tooltipBehavior: FusionTooltipBehavior(
                activationDelay: Duration(milliseconds: 100),
              ),
            ),
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        globalOf(
          tester,
          FusionLineChart,
          linePainter(
            tester,
          ).coordSystem.dataToScreen(const FusionDataPoint(1, 50)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final tooltip = linePainter(tester).tooltipData;
      await mouse.removePointer();
      await tester.pump(const Duration(seconds: 5));

      expect(tooltip, isNotNull);
    });

    testWidgets('releasing after the chart is gone starts no timer', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          FusionLineChart(
            config: const FusionChartConfiguration(
              tooltipBehavior: FusionTooltipBehavior(
                dismissStrategy: FusionDismissStrategy.onTimer,
              ),
            ),
            series: [
              line([10, 50, 20]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        globalOf(tester, FusionLineChart, const Offset(200, 120)),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await gesture.up();
      await tester.pump();
      // The test binding fails the test if a timer is still pending
    });
  });

  testWidgets('error boundary restores the global error builder', (
    tester,
  ) async {
    final original = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = original);
    await tester.pumpWidget(
      app(const FusionChartErrorBoundary(child: Text('chart'))),
    );
    await tester.pumpWidget(const SizedBox());
    final restored = ErrorWidget.builder;
    ErrorWidget.builder = original;

    expect(identical(restored, original), isTrue);
  });
}
