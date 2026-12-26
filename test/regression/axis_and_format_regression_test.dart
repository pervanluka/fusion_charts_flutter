import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart'
    hide DateFormat;
import 'package:fusion_charts_flutter/src/core/axis/datetime/fusion_datetime_axis_renderer.dart';
import 'package:fusion_charts_flutter/src/core/axis/numeric/numeric_axis_renderer.dart';
import 'package:intl/intl.dart';

List<AxisLabel> _numericLabels(
  double min,
  double max, {
  double? interval,
  FusionAxisConfiguration? configuration,
  bool isVertical = true,
}) {
  final renderer = NumericAxisRenderer(
    axis: const FusionNumericAxis(),
    configuration:
        configuration ??
        FusionAxisConfiguration(min: min, max: max, interval: interval),
    isVertical: isVertical,
  );
  return renderer.generateLabels(renderer.calculateBounds([min, max]));
}

List<AxisLabel> _dateLabels(
  DateTime min,
  DateTime max, {
  Duration? interval,
  FusionAxisConfiguration configuration = const FusionAxisConfiguration(),
}) {
  final renderer = DateTimeAxisRenderer(
    axis: FusionDateTimeAxis(interval: interval),
    configuration: configuration,
  );
  return renderer.generateLabels(
    renderer.calculateBounds([
      min.millisecondsSinceEpoch.toDouble(),
      max.millisecondsSinceEpoch.toDouble(),
    ]),
  );
}

List<String> _texts(List<AxisLabel> labels) =>
    labels.map((l) => l.text).toList();

List<double> _values(List<AxisLabel> labels) =>
    labels.map((l) => l.value).toList();

List<String> _days(List<AxisLabel> labels) => labels
    .map(
      (l) => DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime.fromMillisecondsSinceEpoch(l.value.toInt())),
    )
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FusionDataFormatter', () {
    test('trims trailing zeros of abbreviated numbers', () {
      expect(FusionDataFormatter.formatLargeNumber(1500, decimals: 2), '1.5K');
      expect(FusionDataFormatter.formatLargeNumber(1050, decimals: 2), '1.05K');
      expect(FusionDataFormatter.formatLargeNumber(10000, decimals: 2), '10K');
    });

    test('moves to the next unit when rounding reaches 1000', () {
      expect(FusionDataFormatter.formatLargeNumber(999.6), '1K');
      expect(FusionDataFormatter.formatLargeNumber(999950), '1M');
      expect(FusionDataFormatter.formatLargeNumber(-999999999), '-1B');
      expect(FusionDataFormatter.formatLargeNumber(1e15), '1000T');
    });

    test('has no negative zero', () {
      expect(FusionDataFormatter.formatLargeNumber(-0.2), '0');
    });

    test('groups thousands of negative numbers', () {
      expect(FusionDataFormatter.formatWithThousands(-123456), '-123,456.00');
      expect(FusionDataFormatter.formatWithThousands(-1234), '-1,234.00');
    });

    test('formats currency with swapped separators', () {
      expect(
        FusionDataFormatter.formatCurrency(
          1234567.89,
          symbol: '€',
          thousandSeparator: '.',
          decimalSeparator: ',',
        ),
        '€1.234.567,89',
      );
    });

    test('formats negative and rounded values with a custom pattern', () {
      expect(FusionDataFormatter.formatCustom(-1.5, '0.00'), '-1.50');
      expect(FusionDataFormatter.formatCustom(-5, '00'), '-05');
      expect(FusionDataFormatter.formatCustom(1.999, '0.00'), '2.00');
      expect(FusionDataFormatter.formatCustom(-0.001, '0.00'), '0.00');
    });
  });

  group('Numeric axis labels', () {
    test('abbreviates thousands and keeps whole numbers plain', () {
      expect(_texts(_numericLabels(0, 2000, interval: 500)), [
        '0',
        '500',
        '1K',
        '1.5K',
        '2K',
      ]);
      expect(_texts(_numericLabels(0, 40, interval: 20)), ['0', '20', '40']);
    });

    test('shows fractions below 1000', () {
      expect(_texts(_numericLabels(-0.2, 0.4, interval: 0.2)), [
        '-0.2',
        '0',
        '0.2',
        '0.4',
      ]);
      expect(_texts(_numericLabels(0, 0.002, interval: 0.001)), [
        '0',
        '0.001',
        '0.002',
      ]);
    });

    test('keeps ticks of fractional intervals at their value', () {
      expect(_values(_numericLabels(0, 10, interval: 2.5)), [
        0,
        2.5,
        5,
        7.5,
        10,
      ]);
      expect(_values(_numericLabels(0, 1, interval: 0.25)), [
        0,
        0.25,
        0.5,
        0.75,
        1,
      ]);
    });

    test('keeps ticks of very small ranges apart', () {
      final texts = _texts(_numericLabels(0, 0.00004, interval: 0.00001));
      expect(texts, ['0', '0.00001', '0.00002', '0.00003', '0.00004']);
    });

    test('still snaps a fractional x start to whole numbers', () {
      final labels = _numericLabels(
        0.5,
        5.5,
        configuration: const FusionAxisConfiguration(),
        isVertical: false,
      );
      expect(_texts(labels).take(5), ['1', '2', '3', '4', '5']);
    });

    test('does not round labelGenerator values', () {
      final labels = _numericLabels(
        0,
        10,
        configuration: FusionAxisConfiguration(
          min: 0,
          max: 10,
          labelGenerator: (_, _, _) => [0, 3.75, 10],
        ),
      );
      expect(_values(labels), [0, 3.75, 10]);
      expect(_texts(labels), ['0', '3.75', '10']);
    });

    test('uses scientific notation when asked, with default abbreviation', () {
      final labels = _numericLabels(
        0,
        2e6,
        configuration: const FusionAxisConfiguration(
          min: 0,
          max: 2e6,
          interval: 1e6,
          useScientificNotation: true,
        ),
      );
      expect(_texts(labels), ['0', '1.00e+6', '2.00e+6']);
    });
  });

  group('Date axis labels', () {
    test('do not repeat for any range', () {
      final start = DateTime(2024);
      for (final range in const [
        Duration(minutes: 1),
        Duration(hours: 5),
        Duration(days: 3),
        Duration(days: 30),
        Duration(days: 100),
        Duration(days: 400),
        Duration(days: 1096),
        Duration(days: 4000),
      ]) {
        final texts = _texts(_dateLabels(start, start.add(range)));
        expect(texts.toSet().length, texts.length, reason: '$range: $texts');
      }
    });

    test('labelGenerator keeps the format of the range', () {
      final labels = _dateLabels(
        DateTime(2024),
        DateTime(2024, 4, 10),
        configuration: FusionAxisConfiguration(
          labelGenerator: (_, _, _) => [
            for (var month = 1; month <= 4; month++)
              DateTime(2024, month).millisecondsSinceEpoch.toDouble(),
          ],
        ),
      );
      expect(_texts(labels), ['Jan 2024', 'Feb 2024', 'Mar 2024', 'Apr 2024']);
    });

    test('custom intervals step by exactly what was asked', () {
      final start = DateTime(2024);
      expect(
        _days(
          _dateLabels(
            start,
            DateTime(2024, 1, 31),
            interval: const Duration(days: 10),
          ),
        ),
        ['2024-01-01', '2024-01-11', '2024-01-21', '2024-01-31'],
      );
      expect(
        _days(
          _dateLabels(
            start,
            DateTime(2024, 5),
            interval: const Duration(days: 45),
          ),
        ),
        ['2024-01-01', '2024-02-15', '2024-03-31'],
      );
      expect(
        _texts(
          _dateLabels(
            start,
            DateTime(2024, 1, 4),
            interval: const Duration(hours: 36),
          ),
        ),
        ['Jan 01 00:00', 'Jan 02 12:00', 'Jan 04 00:00'],
      );
    });

    test('month and year intervals follow the calendar', () {
      for (final days in [28, 30, 31]) {
        expect(
          _days(
            _dateLabels(
              DateTime(2024),
              DateTime(2024, 4),
              interval: Duration(days: days),
            ),
          ),
          ['2024-01-01', '2024-02-01', '2024-03-01', '2024-04-01'],
        );
      }
      for (final days in [365, 366]) {
        expect(
          _texts(
            _dateLabels(
              DateTime(2022),
              DateTime(2025),
              interval: Duration(days: days),
            ),
          ),
          ['2022', '2023', '2024', '2025'],
        );
      }
    });

    test('monthly steps from a month end return to the month end', () {
      expect(
        _days(
          _dateLabels(
            DateTime(2024, 1, 31),
            DateTime(2024, 5, 31),
            interval: const Duration(days: 30),
          ),
        ),
        ['2024-01-31', '2024-02-29', '2024-03-31', '2024-04-30', '2024-05-31'],
      );
    });
  });

  // A regression here loops forever synchronously, which no test timeout stops.
  group('Generated ranges end', () {
    test('minorTicks with a zero interval', () {
      const bounds = AxisBounds(
        min: 0,
        max: 10,
        interval: 5,
        minorTickInterval: 0,
      );
      expect(bounds.minorTicks, isEmpty);
    });

    test('majorTicks when the interval is lost in a huge value', () {
      const bounds = AxisBounds(min: 1e16, max: 1e16 + 10, interval: 1);
      expect(bounds.majorTicks.last, 1e16 + 10);
    });

    test('majorTicks includes a negative max', () {
      const bounds = AxisBounds(min: -10, max: -5, interval: 5);
      expect(bounds.majorTicks, [-10, -5]);
    });

    test('generateDateRange with a zero interval', () {
      final start = DateTime(2024);
      expect(
        FusionDateTimeUtils.generateDateRange(
          start,
          DateTime(2025),
          Duration.zero,
        ),
        [start],
      );
    });

    // Only meaningful in a time zone with DST, e.g. TZ=Europe/Berlin.
    test('generateDateRange keeps the local hour across DST', () {
      final dates = FusionDateTimeUtils.generateDateRange(
        DateTime(2025, 1, 1, 9),
        DateTime(2025, 12, 31, 9),
        const Duration(days: 1),
      );
      expect(dates, hasLength(365));
      expect(dates.every((d) => d.hour == 9), isTrue);
    });

    test('interpolateMissing uses the usual gap for timestamps', () {
      final start = DateTime.utc(2024).millisecondsSinceEpoch;
      const day = Duration.millisecondsPerDay;
      final result = DataValidator(interpolateMissing: true).validate([
        for (final i in [0, 1, 2, 5])
          FusionDataPoint((start + i * day).toDouble(), i.toDouble()),
      ]);
      expect(result.validData.map((p) => p.y), [0, 1, 2, 3, 4, 5]);
    });

    test('interpolateMissing fills small x values one unit apart', () {
      final result = DataValidator(
        interpolateMissing: true,
      ).validate(const [FusionDataPoint(0, 0), FusionDataPoint(4, 4)]);
      expect(result.validData.map((p) => p.x), [0, 1, 2, 3, 4]);
    });
  });

  test('a trend line of one point starts at startX', () {
    const line = FusionTrendLine(slope: 2, intercept: 1);
    expect(line.generatePoints(3, 10, 1), const [FusionDataPoint(3, 7)]);
  });

  group('Axis equality', () {
    test('FusionAxisConfiguration compares formatting and styling', () {
      const base = FusionAxisConfiguration();
      expect(base, const FusionAxisConfiguration());
      expect(base.hashCode, const FusionAxisConfiguration().hashCode);
      expect(base, isNot(base.copyWith(showGrid: false)));
      expect(base, isNot(base.copyWith(labelRotation: 45)));
      expect(base, isNot(base.copyWith(labelFormatter: (v) => '$v')));
    });

    test('FusionNumericAxis compares labelFormatter and titleStyle', () {
      const base = FusionNumericAxis();
      expect(base, isNot(FusionNumericAxis(labelFormatter: (v) => '$v')));
      expect(
        base,
        isNot(const FusionNumericAxis(titleStyle: TextStyle(fontSize: 20))),
      );
    });

    test('FusionDateTimeAxis compares dateFormat and isInversed', () {
      final year = FusionDateTimeAxis(dateFormat: DateFormat('yyyy'));
      final sameYear = FusionDateTimeAxis(dateFormat: DateFormat('yyyy'));
      expect(year, sameYear);
      expect(year.hashCode, sameYear.hashCode);
      expect(year, isNot(FusionDateTimeAxis(dateFormat: DateFormat('MMM'))));
      expect(
        const FusionDateTimeAxis(),
        isNot(const FusionDateTimeAxis(isInversed: true)),
      );
    });
  });

  test('the live API is available from the package import', () {
    final controller = FusionLiveChartController(
      retentionPolicy: const RetentionPolicy.rollingCount(2),
    );
    addTearDown(controller.dispose);
    for (var i = 0; i < 3; i++) {
      controller.addPoint('a', FusionDataPoint(i.toDouble(), 1));
    }
    expect(controller.getPointCount('a'), 2);
  });
}
