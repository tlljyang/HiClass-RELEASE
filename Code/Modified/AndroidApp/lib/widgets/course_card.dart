import 'package:flutter/material.dart';

import '../models/course_display_item.dart' as models;
import '../theme/colors.dart';

class CourseCard extends StatelessWidget {
  final models.CourseDisplayItem item;
  final VoidCallback? onAdd;
  final void Function(String code)? onJump;
  final VoidCallback? onBlock;

  const CourseCard({super.key, required this.item, this.onAdd, this.onJump, this.onBlock});

  @override
  Widget build(BuildContext context) {
    final c = item.course;
    final theme = Theme.of(context);

    Color btnColor;
    Color btnTextColor;
    switch (item.style) {
      case models.ButtonStyle.green:
        btnColor = AppColors.btnGreen;
        btnTextColor = Colors.white;
      case models.ButtonStyle.yellow:
        btnColor = AppColors.btnYellow;
        btnTextColor = Colors.black;
      case models.ButtonStyle.red:
        btnColor = AppColors.btnRed;
        btnTextColor = Colors.white;
      case models.ButtonStyle.grey:
        btnColor = AppColors.btnGrey;
        btnTextColor = Colors.grey;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    c.code,
                    style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Section ${c.section}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(Icons.schedule, size: 12, color: AppColors.lightText),
                const SizedBox(width: 4),
                Text(c.timeDisplay, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
              ],
            ),
            const SizedBox(height: 6),
            Text(c.title, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.person_outline, size: 14, color: AppColors.lightText),
                const SizedBox(width: 4),
                Text(c.instructor, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
                const SizedBox(width: 16),
                Icon(Icons.room_outlined, size: 14, color: AppColors.lightText),
                const SizedBox(width: 4),
                Text(c.classroom, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: ElevatedButton(
                onPressed: item.style == models.ButtonStyle.grey
                    ? null
                    : () {
                        if (item.jumpToCode.isNotEmpty) {
                          onJump?.call(item.jumpToCode);
                        } else if (item.canAdd) {
                          onAdd?.call();
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: btnColor,
                  foregroundColor: btnTextColor,
                  disabledBackgroundColor: btnColor,
                  disabledForegroundColor: btnTextColor,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                ),
                child: Text(item.buttonText, style: const TextStyle(fontSize: 13)),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 32,
              child: ElevatedButton(
                onPressed: item.isBlocked ? null : onBlock,
                style: ElevatedButton.styleFrom(
                  backgroundColor: item.isBlocked ? AppColors.btnGrey : const Color(0xFFEA4335),
                  foregroundColor: item.isBlocked ? Colors.grey : Colors.white,
                  disabledBackgroundColor: AppColors.btnGrey,
                  disabledForegroundColor: Colors.grey,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                ),
                child: Text(
                  item.isBlocked ? 'Blocked' : 'Block',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
