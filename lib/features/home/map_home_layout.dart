import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

/// The controls and actions take part in layout, never overlay the native map.
/// Bound the header on short screens / large text while keeping it scrollable.
class MapHomeLayout extends StatelessWidget {
  const MapHomeLayout({
    super.key,
    required this.header,
    required this.map,
    required this.actions,
  });

  final Widget header;
  final Widget map;
  final Widget actions;

  static const mapKey = ValueKey('home-map-viewport');
  static const headerKey = ValueKey('home-map-header');
  static const actionsKey = ValueKey('home-map-actions');

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            key: headerKey,
            constraints: BoxConstraints(
              maxHeight: constraints.maxHeight * 0.42,
            ),
            child: SingleChildScrollView(primary: false, child: header),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ColoredBox(
                  key: mapKey,
                  color: AppTheme.background,
                  child: map,
                ),
              ),
            ),
          ),
          Padding(
            key: actionsKey,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: actions,
          ),
        ],
      ),
    ),
  );
}

class HomeMapActions extends StatelessWidget {
  const HomeMapActions({
    super.key,
    required this.onDocument,
    required this.onClean,
  });

  final VoidCallback onDocument;
  final VoidCallback onClean;

  @override
  Widget build(BuildContext context) {
    final documentButton = FilledButton.icon(
      key: const ValueKey('home-document-button'),
      onPressed: onDocument,
      icon: const Icon(Icons.camera_alt_outlined),
      label: const Text('وثّقها', maxLines: 1),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.primaryForeground,
      ),
    );
    final cleanButton = OutlinedButton.icon(
      key: const ValueKey('home-clean-button'),
      onPressed: onClean,
      icon: const Icon(Icons.cleaning_services_outlined),
      label: const Text('نظّفها', maxLines: 1),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.clean,
        backgroundColor: AppTheme.card,
        side: const BorderSide(color: AppTheme.clean),
      ),
    );

    // Match the stacked portrait design while preserving map space in landscape.
    if (MediaQuery.sizeOf(context).height < 420) {
      return Row(
        children: [
          Expanded(child: documentButton),
          const SizedBox(width: 10),
          Expanded(child: cleanButton),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [documentButton, const SizedBox(height: 10), cleanButton],
    );
  }
}
