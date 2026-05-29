import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/course.dart';
import '../theme/colors.dart';

class TimetableGrid extends StatelessWidget {
  final List<Course> selectedCourses;

  const TimetableGrid({super.key, required this.selectedCourses});

  @override
  Widget build(BuildContext context) {
    final startHour = AppConfig.timetableStartHour;
    final endHour = AppConfig.timetableEndHour;
    final days = AppConfig.days;
    final totalHours = endHour - startHour;

    // Assign colors to courses
    final colorMap = <String, Color>{};
    var colorIdx = 0;
    for (final c in selectedCourses) {
      final key = '${c.code}-${c.section}';
      colorMap.putIfAbsent(key, () {
        final color = AppColors.courseColors[colorIdx % AppColors.courseColors.length];
        colorIdx++;
        return color;
      });
    }

    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: Column(
        children: [
          // Header row
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text('', style: Theme.of(context).textTheme.labelSmall),
              ),
              ...days.map((d) => Expanded(
                    child: Center(
                      child: Text(d, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                  )),
            ],
          ),
          const Divider(height: 1),
          // Time rows
          ...List.generate(totalHours, (i) {
            final hour = startHour + i;
            '${hour.toString().padLeft(2, '0')}:00';
            return Column(
              children: [
                _buildHourRow(context, hour, days, startHour, selectedCourses, colorMap),
                Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3)),
              ],
            );
          }),
          // Hour label footer
          Padding(
            padding: const EdgeInsets.only(left: 56),
            child: Text('${endHour.toString().padLeft(2, '0')}:00', style: Theme.of(context).textTheme.labelSmall),
          ),
        ],
      ),
    );
  }

  Widget _buildHourRow(
    BuildContext context,
    int hour,
    List<String> days,
    int startHour,
    List<Course> selectedCourses,
    Map<String, Color> colorMap,
  ) {
    final rowHeight = 56.0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Time label
          SizedBox(
            width: 56,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${hour.toString().padLeft(2, '0')}:00',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
          // Day cells
          ...days.map((day) {
            final coursesInSlot = selectedCourses.where((c) {
              if (c.day != day) return false;
              final start = _parseHour(c.startTime);
              final end = _parseHour(c.endTime);
              if (start == null || end == null) return false;
              return start <= hour && hour < end;
            }).toList();

            return Expanded(
              child: Container(
                height: rowHeight,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                    width: 0.5,
                  ),
                ),
                child: coursesInSlot.isEmpty
                    ? const SizedBox.shrink()
                    : Stack(
                        children: coursesInSlot.map((c) {
                          final key = '${c.code}-${c.section}';
                          final color = colorMap[key] ?? AppColors.courseColors[0];
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.all(1),
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${c.code}\n${c.classroom}',
                                  style: const TextStyle(
                                    fontSize: 8,
                                    color: AppColors.courseText,
                                    height: 1.2,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            );
          }),
        ],
      ),
    );
  }

  int? _parseHour(String time) {
    final parts = time.split(':');
    if (parts.isEmpty) return null;
    return int.tryParse(parts[0]);
  }
}
