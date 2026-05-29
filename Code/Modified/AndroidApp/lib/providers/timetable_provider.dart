import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import '../models/course_display_item.dart';

final selectedCoursesProvider = StateNotifierProvider<SelectedCoursesNotifier, List<Course>>((ref) {
  return SelectedCoursesNotifier();
});

class SelectedCoursesNotifier extends StateNotifier<List<Course>> {
  SelectedCoursesNotifier() : super([]);

  void addCourse(Course course) {
    if (state.any((c) => c.code == course.code)) return;
    if (CourseDisplayItem.hasTimeConflict(course, state)) return;
    state = [...state, course];
  }

  void removeCourse(String code) {
    state = state.where((c) => c.code != code).toList();
  }

  void clear() => state = [];
}

final courseDisplayProvider = Provider.family<CourseDisplayItem, Course>((ref, course) {
  // Watch selected courses so display updates reactively
  final selected = ref.watch(selectedCoursesProvider);
  return CourseDisplayItem.compute(course, selected);
});
