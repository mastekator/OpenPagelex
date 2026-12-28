import 'package:flutter/widgets.dart';

import '../app_scope.dart';

/// Builds a screen again when the store changes, but not while another screen covers it: then only
/// once, when it is seen again.
class StoreBuilder extends StatefulWidget {
  const StoreBuilder(this.builder, {super.key});

  final WidgetBuilder builder;

  @override
  State<StoreBuilder> createState() => _StoreBuilderState();
}

class _StoreBuilderState extends State<StoreBuilder> {
  Widget? _last;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppScope.of(context).store,
    builder: (context, _) {
      final isSeen = TickerMode.valuesOf(context).enabled;
      final last = _last;
      // The same widget is not built again.
      return !isSeen && last != null ? last : _last = widget.builder(context);
    },
  );
}
