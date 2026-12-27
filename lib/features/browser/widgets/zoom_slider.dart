import 'package:flutter/material.dart';
import 'package:zoomview/core/constants.dart';
import 'package:zoomview/core/extensions.dart';
import 'package:zoomview/l10n/app_localizations.dart';

class ZoomSlider extends StatelessWidget {
  final double zoomLevel;
  final double minZoom;
  final double maxZoom;
  final double defaultZoom;
  final ValueChanged<double> onChanged;

  const ZoomSlider({
    super.key,
    required this.zoomLevel,
    required this.minZoom,
    required this.maxZoom,
    this.defaultZoom = AppConstants.defaultZoom,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l = AppLocalizations.of(context)!;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final zoom = zoomLevel.clamp(minZoom, maxZoom);
    final percent = '${(zoom * 100).round()}%';
    void step(double delta) => onChanged(
      double.parse((zoom + delta).clamp(minZoom, maxZoom).toStringAsFixed(1)),
    );

    return Container(
      decoration: BoxDecoration(
        color: colors.zoomBg,
        border: Border(top: BorderSide(color: colors.border, width: 0.5)),
      ),
      padding: EdgeInsets.only(
        left: 4,
        right: 8,
        top: 2,
        bottom: 2 + bottomPadding,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: l.zoomOut,
            icon: Icon(Icons.zoom_out, size: 20, color: colors.fg2),
            onPressed: () => step(-AppConstants.zoomStep),
          ),
          Expanded(
            child: Slider(
              value: zoom,
              min: minZoom,
              max: maxZoom,
              divisions: ((maxZoom - minZoom) / AppConstants.zoomStep).round(),
              label: percent,
              semanticFormatterCallback: (v) => '${(v * 100).round()}%',
              onChanged: (v) => onChanged(double.parse(v.toStringAsFixed(1))),
            ),
          ),
          IconButton(
            tooltip: l.zoomIn,
            icon: Icon(Icons.zoom_in, size: 20, color: colors.fg2),
            onPressed: () => step(AppConstants.zoomStep),
          ),
          Tooltip(
            message: l.resetZoom,
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                foregroundColor: colors.fg,
              ),
              onPressed: () => onChanged(
                double.parse(
                  defaultZoom.clamp(minZoom, maxZoom).toStringAsFixed(1),
                ),
              ),
              child: Text(
                percent,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
