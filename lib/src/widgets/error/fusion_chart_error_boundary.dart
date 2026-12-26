import 'package:flutter/material.dart';

class FusionChartErrorBoundary extends StatefulWidget {
  const FusionChartErrorBoundary({
    required this.child,
    super.key,
    this.onError,
    this.fallback,
  });

  final Widget child;
  final void Function(Object error, StackTrace stack)? onError;
  final Widget Function(Object error)? fallback;

  @override
  State<FusionChartErrorBoundary> createState() =>
      _FusionChartErrorBoundaryState();
}

class _FusionChartErrorBoundaryState extends State<FusionChartErrorBoundary> {
  Object? _error;
  late final ErrorWidgetBuilder _previousBuilder;

  @override
  void initState() {
    super.initState();
    _previousBuilder = ErrorWidget.builder;
    ErrorWidget.builder = _handleError;
  }

  @override
  void dispose() {
    // A boundary mounted later may have replaced the builder; it then still
    // delegates to this one, which passes errors on once unmounted
    if (ErrorWidget.builder == _handleError) {
      ErrorWidget.builder = _previousBuilder;
    }
    super.dispose();
  }

  Widget _handleError(FlutterErrorDetails details) {
    if (!mounted) return _previousBuilder(details);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _error = details.exception;
      });
      widget.onError?.call(
        details.exception,
        details.stack ?? StackTrace.current,
      );
    });
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return widget.fallback?.call(_error!) ?? _buildDefaultError();
    }

    return widget.child;
  }

  Widget _buildDefaultError() {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          const Text(
            'Chart Error',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            _error.toString(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
