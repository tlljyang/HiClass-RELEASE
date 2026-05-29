namespace ClientGUI.Models
{
    public class Course
    {
        public string Code { get; set; } = "";
        public string Title { get; set; } = "";
        public string Section { get; set; } = "";
        public string Instructor { get; set; } = "";
        public string Day { get; set; } = "";
        public string StartTime { get; set; } = "";
        public string EndTime { get; set; } = "";
        public string Classroom { get; set; } = "";
        public string Must { get; set; } = "";
        public string MustNot { get; set; } = "";

        public string TimeDisplay => $"{Day} {StartTime}-{EndTime}";

        public Dcn.Course ToProto()
        {
            return new Dcn.Course
            {
                Code = Code, Title = Title, Section = Section,
                Instructor = Instructor, Day = Day,
                StartTime = StartTime, EndTime = EndTime,
                Classroom = Classroom, Must = Must, Mustnot = MustNot
            };
        }

        public static Course FromProto(Dcn.Course c)
        {
            return new Course
            {
                Code = c.Code, Title = c.Title, Section = c.Section,
                Instructor = c.Instructor, Day = c.Day,
                StartTime = c.StartTime, EndTime = c.EndTime,
                Classroom = c.Classroom, Must = c.Must, MustNot = c.Mustnot
            };
        }
    }
}
