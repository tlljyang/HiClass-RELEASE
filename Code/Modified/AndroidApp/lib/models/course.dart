import 'dcn.pb.dart' as pb;

class Course {
  final String code;
  final String title;
  final String section;
  final String instructor;
  final String day;
  final String startTime;
  final String endTime;
  final String classroom;
  final String must;
  final String mustnot;

  const Course({
    this.code = '',
    this.title = '',
    this.section = '',
    this.instructor = '',
    this.day = '',
    this.startTime = '',
    this.endTime = '',
    this.classroom = '',
    this.must = '',
    this.mustnot = '',
  });

  String get timeDisplay => '$day $startTime-$endTime';

  pb.Course toProto() {
    return pb.Course(
      code: code,
      title: title,
      section: section,
      instructor: instructor,
      day: day,
      startTime: startTime,
      endTime: endTime,
      classroom: classroom,
      must: must,
      mustnot: mustnot,
    );
  }

  static Course fromProto(pb.Course c) {
    return Course(
      code: c.code,
      title: c.title,
      section: c.section,
      instructor: c.instructor,
      day: c.day,
      startTime: c.startTime,
      endTime: c.endTime,
      classroom: c.classroom,
      must: c.must,
      mustnot: c.mustnot,
    );
  }

  Course copyWith({
    String? code,
    String? title,
    String? section,
    String? instructor,
    String? day,
    String? startTime,
    String? endTime,
    String? classroom,
    String? must,
    String? mustnot,
  }) {
    return Course(
      code: code ?? this.code,
      title: title ?? this.title,
      section: section ?? this.section,
      instructor: instructor ?? this.instructor,
      day: day ?? this.day,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      classroom: classroom ?? this.classroom,
      must: must ?? this.must,
      mustnot: mustnot ?? this.mustnot,
    );
  }
}
