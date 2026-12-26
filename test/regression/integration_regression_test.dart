import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';

import 'cartesian_test_helpers.dart';

/// Records what a painter draws.
class _RecordingCanvas extends Fake implements Canvas {
  final List<Rect> bars = [];
  final List<Offset> texts = [];
  final List<Color> circles = [];
  int _saves = 1;

  @override
  void noSuchMethod(Invocation invocation) {
    final args = invocation.positionalArguments;
    switch (invocation.memberName) {
      case #drawRect:
        bars.add(args[0] as Rect);
      case #drawRRect:
        bars.add((args[0] as RRect).outerRect);
      case #drawParagraph:
        texts.add(args[1] as Offset);
      case #drawCircle:
        circles.add((args[2] as Paint).color);
    }
  }

  @override
  int getSaveCount() => _saves;
  @override
  void save() => _saves++;
  @override
  void restore() => _saves--;
}

void main() {
  for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
    for (final stacked100 in [false, true]) {
      testWidgets('stacked bars (100%: $stacked100) paint around $bad', (
        tester,
      ) async {
        await tester.pumpWidget(
          app(
            FusionStackedBarChart(
              series: [
                stack([1, bad, 3]),
                stack([4, 5, 6], name: 'b'),
              ],
              config: FusionStackedBarChartConfiguration(
                isStacked100: stacked100,
                enableAnimation: false,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        final canvas = _RecordingCanvas();
        stackedPainter(tester).paint(canvas, const Size(392, 292));
        expect(canvas.bars.where((r) => !r.isFinite), isEmpty);
      });
    }

    testWidgets('grouped bars paint around $bad', (tester) async {
      await tester.pumpWidget(
        app(
          FusionBarChart(
            series: [
              bar([1, bad, 3]),
              bar([4, 5, 6], name: 'b'),
            ],
            config: const FusionBarChartConfiguration(
              enableAnimation: false,
              enableDataLabels: true,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final canvas = _RecordingCanvas();
      barPainter(tester).paint(canvas, const Size(392, 292));
      expect(canvas.bars.where((r) => !r.isFinite), isEmpty);
    });
  }

  testWidgets('grouped bar labels sit on their own bar', (tester) async {
    List<Offset> labels(bool enabled) {
      final canvas = _RecordingCanvas();
      barPainter(tester).paint(canvas, const Size(392, 292));
      return canvas.texts;
    }

    FusionBarSeries series(String name, double y) => FusionBarSeries(
      name: name,
      dataPoints: [FusionDataPoint(2020, y)],
      color: Colors.blue,
      showDataLabels: true,
    );

    Future<List<Offset>> paint({required bool enableDataLabels}) async {
      await tester.pumpWidget(
        app(
          FusionBarChart(
            key: ValueKey(enableDataLabels),
            series: [series('a', 50), series('b', 50)],
            config: FusionBarChartConfiguration(
              enableAnimation: false,
              enableDataLabels: enableDataLabels,
            ),
          ),
        ),
      );
      return labels(enableDataLabels);
    }

    final without = await paint(enableDataLabels: false);
    final withLabels = await paint(enableDataLabels: true);
    final added = withLabels.where((o) => !without.contains(o)).toList();
    expect(added, hasLength(2));
    expect((added[0].dx - added[1].dx).abs(), greaterThan(50));
  });

  testWidgets('changing only an annotation repaints the chart', (tester) async {
    final lines = [
      line([1, 9]),
    ];
    final bars = [
      bar([1, 9]),
    ];

    Future<List<CustomPainter>> show(FusionReferenceLine annotation) async {
      final config = FusionChartConfiguration(
        enableAnimation: false,
        annotations: [annotation],
      );
      await tester.pumpWidget(
        app(FusionLineChart(series: lines, config: config)),
      );
      final painter = linePainter(tester);
      await tester.pumpWidget(
        app(FusionBarChart(series: bars, config: config)),
      );
      return [painter, barPainter(tester)];
    }

    final before = await show(const FusionReferenceLine(value: 3));
    final same = await show(FusionReferenceLine(value: [3.0].first));
    final moved = await show(const FusionReferenceLine(value: 7));
    final restyled = await show(
      const FusionReferenceLine(value: 3, showDot: true),
    );
    for (var i = 0; i < before.length; i++) {
      expect(same[i].shouldRepaint(before[i]), isFalse);
      expect(moved[i].shouldRepaint(before[i]), isTrue);
      expect(restyled[i].shouldRepaint(before[i]), isTrue);
    }
  });
}
