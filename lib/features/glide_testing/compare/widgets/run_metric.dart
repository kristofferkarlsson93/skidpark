import 'package:material_ui/material_ui.dart';

enum RunMetricsSize { large, small }

class RunMetrics extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final Color? color;

  final RunMetricsSize? size;

  const RunMetrics({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.size,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isLarge = size == RunMetricsSize.large;
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Row(
            children: [
              Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: isLarge ? 20 : null,
                  color: color,
                ),
              ),
            ],
          ),
          Text(unit, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
