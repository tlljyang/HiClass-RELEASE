import 'course.dart';

enum ButtonStyle { green, grey, yellow, red }

class CourseDisplayItem {
  final Course course;
  final bool canAdd;
  final String buttonText;
  final ButtonStyle style;
  final String jumpToCode;
  final bool isBlocked;

  const CourseDisplayItem({
    required this.course,
    this.canAdd = true,
    this.buttonText = 'Add to Timetable',
    this.style = ButtonStyle.green,
    this.jumpToCode = '',
    this.isBlocked = false,
  });

  static CourseDisplayItem compute(Course course, List<Course> selected, {Set<String>? blocked}) {
    final blockKey = '${course.code}|${course.section}';
    if (blocked != null && blocked.contains(blockKey)) {
      return CourseDisplayItem(
        course: course,
        canAdd: false,
        buttonText: 'Blocked',
        style: ButtonStyle.grey,
        isBlocked: true,
      );
    }
    final codeSelected = selected.any((s) => s.code == course.code);
    final timeClash = !codeSelected && hasTimeConflict(course, selected);

    final missingPrereq = !codeSelected &&
        !timeClash &&
        course.must.isNotEmpty &&
        course.must
            .split(',')
            .any((m) => m.trim().isNotEmpty && !selected.any((s) => s.code == m.trim()));

    final forbiddenSelected = !codeSelected &&
        !timeClash &&
        course.mustnot.isNotEmpty &&
        course.mustnot
            .split(',')
            .any((m) => m.trim().isNotEmpty && selected.any((s) => s.code == m.trim()));

    if (codeSelected) {
      return CourseDisplayItem(
        course: course,
        canAdd: false,
        buttonText: 'Selected',
        style: ButtonStyle.grey,
      );
    }
    if (timeClash) {
      return CourseDisplayItem(
        course: course,
        canAdd: false,
        buttonText: 'Time Clash',
        style: ButtonStyle.grey,
      );
    }
    if (forbiddenSelected) {
      return CourseDisplayItem(
        course: course,
        canAdd: false,
        buttonText: 'Course Clash',
        style: ButtonStyle.red,
        jumpToCode: course.mustnot,
      );
    }
    if (missingPrereq) {
      return CourseDisplayItem(
        course: course,
        canAdd: false,
        buttonText: 'Course Requirement',
        style: ButtonStyle.yellow,
        jumpToCode: course.must,
      );
    }
    return CourseDisplayItem(
      course: course,
      canAdd: true,
      buttonText: 'Add to Timetable',
      style: ButtonStyle.green,
    );
  }

  static bool hasTimeConflict(Course course, List<Course> selected) {
    if (course.startTime.isEmpty || course.endTime.isEmpty) return false;
    final s2 = _parseTime(course.startTime);
    final e2 = _parseTime(course.endTime);
    if (s2 == null || e2 == null) return false;
    return selected.any((sc) {
      if (sc.day.toLowerCase() != course.day.toLowerCase()) return false;
      final s1 = _parseTime(sc.startTime);
      final e1 = _parseTime(sc.endTime);
      if (s1 == null || e1 == null) return false;
      return s1 < e2 && s2 < e1;
    });
  }

  static int? _parseTime(String t) {
    final parts = t.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }
}
