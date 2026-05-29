using System.Collections.Generic;

namespace ClientGUI.Models
{
    public enum ResponseStatus
    {
        Success,
        Failure,
        ErrorMalformed,
        ErrorUnauthorized,
        NotFound
    }

    public class UserInfo
    {
        public string Username { get; set; } = "";
        public string Role { get; set; } = "";
        public bool Enabled { get; set; } = true;
    }

    public class ServerResponse
    {
        public ResponseStatus Status { get; set; }
        public string Message { get; set; } = "";
        public List<Course> Courses { get; set; } = new();
        public List<UserInfo> Users { get; set; } = new();

        public static ServerResponse Parse(byte[] protobufBytes)
        {
            var resp = new ServerResponse();
            if (protobufBytes == null || protobufBytes.Length == 0) return resp;

            var proto = Dcn.Response.Parser.ParseFrom(protobufBytes);
            resp.Status = proto.Status switch
            {
                Dcn.ResponseStatus.Success => ResponseStatus.Success,
                Dcn.ResponseStatus.Failure => ResponseStatus.Failure,
                Dcn.ResponseStatus.ErrorMalformed => ResponseStatus.ErrorMalformed,
                Dcn.ResponseStatus.ErrorUnauthorized => ResponseStatus.ErrorUnauthorized,
                Dcn.ResponseStatus.ErrorNotFound => ResponseStatus.NotFound,
                _ => ResponseStatus.Failure
            };
            resp.Message = proto.Message;
            foreach (var c in proto.Courses)
            {
                resp.Courses.Add(Course.FromProto(c));
            }
            foreach (var u in proto.Users)
            {
                resp.Users.Add(new UserInfo { Username = u.Username, Role = u.Role, Enabled = u.Enabled });
            }
            return resp;
        }
    }
}
