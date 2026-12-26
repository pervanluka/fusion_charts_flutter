import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';
import 'package:fusion_charts_flutter/src/rendering/painters/fusion_bar_chart_painter.dart';
import 'package:fusion_charts_flutter/src/rendering/painters/fusion_line_chart_painter.dart';
import 'package:fusion_charts_flutter/src/rendering/painters/fusion_stacked_bar_chart_painter.dart';

T _painter<T>(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<T>()
    .single;

FusionLineChartPainter linePainter(WidgetTester tester) => _painter(tester);
FusionBarChartPainter barPainter(WidgetTester tester) => _painter(tester);
FusionStackedBarChartPainter stackedPainter(WidgetTester tester) =>
    _painter(tester);

/// Points at x = 0, 1, 2, ... with the given y values.
List<FusionDataPoint> points(List<double> ys) => [
  for (var i = 0; i < ys.length; i++) FusionDataPoint(i.toDouble(), ys[i]),
];

FusionLineSeries line(List<double> ys, {String name = 'a'}) =>
    FusionLineSeries(name: name, dataPoints: points(ys), color: Colors.blue);

FusionBarSeries bar(List<double> ys, {String name = 'a'}) =>
    FusionBarSeries(name: name, dataPoints: points(ys), color: Colors.blue);

FusionStackedBarSeries stack(
  List<double> ys, {
  String name = 'a',
  String group = '',
  bool visible = true,
}) => FusionStackedBarSeries(
  name: name,
  dataPoints: points(ys),
  color: Colors.blue,
  groupName: group,
  visible: visible,
);

Widget app(Widget chart) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 400, height: 300, child: chart),
    ),
  ),
);

/// Global position of a chart-local offset (charts have a padding of 4).
Offset globalOf(WidgetTester tester, Type chart, Offset local) =>
    tester.getTopLeft(find.byType(chart)) + const Offset(4, 4) + local;
