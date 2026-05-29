using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using ClientGUI.Models;
using Google.Protobuf;

namespace ClientGUI.Services
{
    public static class Crypto
    {
        private static readonly byte[] Key = DeriveKey("DCN2026SECURE");

        public static byte[] EncryptRaw(byte[] plaintext)
        {
            byte[] nonce = RandomNumberGenerator.GetBytes(12);
            byte[] ciphertext = new byte[plaintext.Length];
            byte[] tag = new byte[16];

            using (var aes = new AesGcm(Key, 16))
            {
                aes.Encrypt(nonce, plaintext, ciphertext, tag);
            }

            byte[] output = new byte[12 + ciphertext.Length + 16];
            Buffer.BlockCopy(nonce, 0, output, 0, 12);
            Buffer.BlockCopy(ciphertext, 0, output, 12, ciphertext.Length);
            Buffer.BlockCopy(tag, 0, output, 12 + ciphertext.Length, 16);

            return output;
        }

        public static byte[] DecryptRaw(byte[] raw)
        {
            if (raw.Length < 28) return null;

            int ctLen = raw.Length - 12 - 16;
            byte[] nonce = new byte[12];
            byte[] tag = new byte[16];
            byte[] ct = new byte[ctLen];
            byte[] plain = new byte[ctLen];

            Buffer.BlockCopy(raw, 0, nonce, 0, 12);
            Buffer.BlockCopy(raw, 12, ct, 0, ctLen);
            Buffer.BlockCopy(raw, 12 + ctLen, tag, 0, 16);

            try
            {
                using (var aes = new AesGcm(Key, 16))
                {
                    aes.Decrypt(nonce, ct, tag, plain);
                }
            }
            catch
            {
                return null;
            }

            return plain;
        }

        private static byte[] DeriveKey(string passphrase)
        {
            using var deriveBytes = new Rfc2898DeriveBytes(
                passphrase,
                Encoding.UTF8.GetBytes("DCN2026SALT"),
                310000,
                HashAlgorithmName.SHA256);
            return deriveBytes.GetBytes(32);
        }
    }

    public class NetworkService
    {
        private TcpClient? _client;
        private NetworkStream? _stream;
        private string _serverIp = "127.0.0.1";
        private int _serverPort = 50000;

        private Thread? _readThread;
        private volatile bool _reading;
        private TaskCompletionSource<byte[]>? _pendingResponse;

        public string CurrentUser { get; private set; } = "";
        public string CurrentRole { get; private set; } = "";
        public bool IsConnected => _client?.Connected ?? false;

        public event Action? OnDataChanged;
        public event Action? OnBlockChanged;
        public event Action? OnAccountKicked;
        public event Action? OnUsersChanged;

        private readonly HashSet<string> _blockedCourses = new();
        public HashSet<string> BlockedCourses => _blockedCourses;

        public async Task<bool> ConnectAsync(string ip, int port)
        {
            try
            {
                Disconnect();
                _serverIp = ip;
                _serverPort = port;
                _client = new TcpClient();
                await _client.ConnectAsync(ip, port);
                _stream = _client.GetStream();
                StartBackgroundReader();
                return true;
            }
            catch
            {
                return false;
            }
        }

        public void Disconnect()
        {
            _reading = false;

            if (IsConnected)
            {
                try { SendRaw(BuildLogoutRequest(CurrentUser)); } catch { }
            }

            _pendingResponse?.TrySetCanceled();
            _pendingResponse = null;

            try { _stream?.Close(); } catch { }
            try { _client?.Close(); } catch { }
            _stream = null;
            _client = null;
            _readThread?.Join(2000);
            _readThread = null;
            CurrentUser = "";
            CurrentRole = "";
            _blockedCourses.Clear();
        }

        public async Task<ServerResponse> LoginAsync(string username, string password)
        {
            var response = await SendAndReceive(BuildLoginRequest(username, password));
            if (response.Status == ResponseStatus.Success)
            {
                CurrentUser = username;
                var parts = response.Message.Split('|');
                CurrentRole = parts.Length > 1 ? parts[1] : "student";
            }
            return response;
        }

        public async Task<ServerResponse> QueryByCourseAsync(string code)
        {
            return await SendAndReceive(BuildQueryByCourse(code));
        }

        public async Task<ServerResponse> QueryByInstructorAsync(string instructor)
        {
            return await SendAndReceive(BuildQueryByInstructor(instructor));
        }

        public async Task<ServerResponse> QueryAllAsync()
        {
            return await SendAndReceive(BuildQueryAll());
        }

        public async Task<ServerResponse> QueryByTimeSlotAsync(string day, string time)
        {
            return await SendAndReceive(BuildQueryByTimeSlot(day, time));
        }

        public async Task<ServerResponse> AddCourseAsync(Course course)
        {
            return await SendAndReceive(BuildAddCourse(course));
        }

        public async Task<ServerResponse> UpdateCourseAsync(string code, string section, Course course)
        {
            return await SendAndReceive(BuildUpdateCourse(code, section, course));
        }

        public async Task<ServerResponse> DeleteCourseAsync(string code, string section)
        {
            return await SendAndReceive(BuildDeleteCourse(code, section));
        }

        public async Task<ServerResponse> BlockCourseAsync(string code, string section)
        {
            var resp = await SendAndReceive(BuildBlockCourse(code, section));
            if (resp.Status == ResponseStatus.Success)
            {
                _blockedCourses.Add(code + "|" + section);
            }
            return resp;
        }

        public async Task<ServerResponse> UnblockCourseAsync(string code, string section)
        {
            var resp = await SendAndReceive(BuildUnblockCourse(code, section));
            if (resp.Status == ResponseStatus.Success)
            {
                _blockedCourses.Remove(code + "|" + section);
            }
            return resp;
        }

        public async Task<ServerResponse> UpdateProfileAsync(string newUsername, string newPassword)
        {
            var resp = await SendAndReceive(BuildUpdateProfile(newUsername, newPassword));
            if (resp.Status == ResponseStatus.Success)
            {
                if (!string.IsNullOrEmpty(newUsername)) CurrentUser = newUsername;
            }
            return resp;
        }

        public async Task<ServerResponse> ListUsersAsync()
        {
            return await SendAndReceive(BuildListUsers());
        }

        public async Task<ServerResponse> CreateUserAsync(string username, string password, string role)
        {
            return await SendAndReceive(BuildCreateUser(username, password, role));
        }

        public async Task<ServerResponse> UpdateUserAsync(string oldUsername, string newUsername, string newPassword, string newRole)
        {
            return await SendAndReceive(BuildUpdateUser(oldUsername, newUsername, newPassword, newRole));
        }

        public async Task<ServerResponse> DisableUserAsync(string username)
        {
            return await SendAndReceive(BuildDisableUser(username));
        }

        public async Task<ServerResponse> EnableUserAsync(string username)
        {
            return await SendAndReceive(BuildEnableUser(username));
        }

        public async Task<ServerResponse> DeleteUserAsync(string username)
        {
            return await SendAndReceive(BuildDeleteUser(username));
        }

        private async Task<ServerResponse> SendAndReceive(byte[] requestProto)
        {
            try
            {
                var tcs = new TaskCompletionSource<byte[]>();
                _pendingResponse = tcs;
                SendRaw(requestProto);
                var delayTask = Task.Delay(10000);
                var completed = await Task.WhenAny(tcs.Task, delayTask);
                if (completed == delayTask)
                {
                    _pendingResponse = null;
                    return new ServerResponse { Status = ResponseStatus.Failure, Message = "Request timed out (10s)" };
                }
                byte[] raw = await tcs.Task;
                return ServerResponse.Parse(raw);
            }
            catch (OperationCanceledException)
            {
                return new ServerResponse { Status = ResponseStatus.Failure, Message = "Connection closed" };
            }
            catch (Exception ex)
            {
                _pendingResponse = null;
                return new ServerResponse { Status = ResponseStatus.Failure, Message = $"Network error: {ex.Message}" };
            }
        }

        private void SendRaw(byte[] protobufPayload)
        {
            if (_stream == null) throw new InvalidOperationException("Not connected");
            byte[] encrypted = Crypto.EncryptRaw(protobufPayload);
            byte[] header = BuildHeader(0x00, (uint)encrypted.Length);
            _stream.Write(header, 0, header.Length);
            _stream.Write(encrypted, 0, encrypted.Length);
            _stream.Flush();
        }

        private void StartBackgroundReader()
        {
            _reading = true;
            _stream.ReadTimeout = 5000;
            _readThread = new Thread(() =>
            {
                try
                {
                    var recvBuf = new List<byte>();
                    var readBuf = new byte[8192];

                    while (_reading && _client?.Connected == true)
                    {
                        if (_stream == null) break;
                        int bytesRead;
                        try { bytesRead = _stream.Read(readBuf, 0, readBuf.Length); }
                        catch (System.IO.IOException) { continue; }
                        if (bytesRead == 0) break;

                        recvBuf.AddRange(new ReadOnlySpan<byte>(readBuf, 0, bytesRead).ToArray());

                        while (true)
                        {
                            if (recvBuf.Count < 8) break;

                            uint payloadLen = ((uint)recvBuf[4] << 24) | ((uint)recvBuf[5] << 16) |
                                              ((uint)recvBuf[6] << 8) | (uint)recvBuf[7];
                            byte flags = recvBuf[3];

                            if (recvBuf[0] != 0xDC || recvBuf[1] != 0xA1 || recvBuf[2] != 0x01)
                            {
                                recvBuf.Clear();
                                break;
                            }

                            int totalFrame = 8 + (int)payloadLen;
                            if (recvBuf.Count < totalFrame) break;

                            byte[] payload = recvBuf.GetRange(8, (int)payloadLen).ToArray();
                            recvBuf.RemoveRange(0, totalFrame);

                            byte[] decrypted = Crypto.DecryptRaw(payload);
                            if (decrypted == null) continue;

                            bool isNotify = (flags & 0x02) != 0;
                            if (isNotify)
                            {
                                // Parse notification to determine type
                                try
                                {
                                    var notifProto = Dcn.Response.Parser.ParseFrom(decrypted);
                                    if (notifProto.Message.Contains("BLOCK_CHANGED"))
                                    {
                                        OnBlockChanged?.Invoke();
                                    }
                                    else if (notifProto.Message.Contains("ACCOUNT_KICKED"))
                                    {
                                        OnAccountKicked?.Invoke();
                                    }
                                    else if (notifProto.Message.Contains("USERS_CHANGED"))
                                    {
                                        OnUsersChanged?.Invoke();
                                    }
                                    else
                                    {
                                        OnDataChanged?.Invoke();
                                    }
                                }
                                catch
                                {
                                    OnDataChanged?.Invoke();
                                }
                            }
                            else
                            {
                                var old = _pendingResponse;
                                _pendingResponse = null;
                                old?.TrySetResult(decrypted);
                            }
                        }

                        if (recvBuf.Count > 16 * 1024 * 1024) break;
                    }
                }
                catch { }

                _pendingResponse?.TrySetResult(null);
                _pendingResponse = null;
            });
            _readThread.IsBackground = true;
            _readThread.Start();
        }

        // Header helpers
        private static byte[] BuildHeader(byte flags, uint payloadLen)
        {
            return new byte[] {
                0xDC, 0xA1, 0x01, flags,
                (byte)((payloadLen >> 24) & 0xFF),
                (byte)((payloadLen >> 16) & 0xFF),
                (byte)((payloadLen >> 8) & 0xFF),
                (byte)(payloadLen & 0xFF)
            };
        }

        // Request builders — return serialized protobuf bytes
        private static byte[] BuildLoginRequest(string username, string password)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.Login, Username = username, Password = password };
            return req.ToByteArray();
        }

        private static byte[] BuildLogoutRequest(string username)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.Logout, Username = username };
            return req.ToByteArray();
        }

        private static byte[] BuildQueryByCourse(string courseCode)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.QueryCourse, Param1 = courseCode };
            return req.ToByteArray();
        }

        private static byte[] BuildQueryByInstructor(string instructor)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.QueryInstructor, Param1 = instructor };
            return req.ToByteArray();
        }

        private static byte[] BuildQueryAll()
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.QueryAll };
            return req.ToByteArray();
        }

        private static byte[] BuildQueryByTimeSlot(string day, string time)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.QueryTimeslot, Param1 = day, Param2 = time };
            return req.ToByteArray();
        }

        private static byte[] BuildAddCourse(Course c)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.AddCourse, CourseData = c.ToProto() };
            return req.ToByteArray();
        }

        private static byte[] BuildUpdateCourse(string code, string section, Course c)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.UpdateCourse, Param1 = code, Param2 = section, CourseData = c.ToProto() };
            return req.ToByteArray();
        }

        private static byte[] BuildDeleteCourse(string code, string section)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.DeleteCourse, Param1 = code, Param2 = section };
            return req.ToByteArray();
        }

        private static byte[] BuildBlockCourse(string code, string section)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.BlockCourse, Param1 = code, Param2 = section };
            return req.ToByteArray();
        }

        private static byte[] BuildUnblockCourse(string code, string section)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.UnblockCourse, Param1 = code, Param2 = section };
            return req.ToByteArray();
        }

        private static byte[] BuildUpdateProfile(string newUsername, string newPassword)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.UpdateProfile, Param1 = newUsername ?? "", Password = newPassword ?? "" };
            return req.ToByteArray();
        }

        private static byte[] BuildListUsers()
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.ListUsers };
            return req.ToByteArray();
        }

        private static byte[] BuildCreateUser(string username, string password, string role)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.CreateUser, Username = username, Password = password, Param1 = role };
            return req.ToByteArray();
        }

        private static byte[] BuildUpdateUser(string oldUsername, string newUsername, string newPassword, string newRole)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.UpdateUser, Param1 = oldUsername, Param2 = newUsername, Password = newPassword ?? "", Param3 = newRole };
            return req.ToByteArray();
        }

        private static byte[] BuildDisableUser(string username)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.DisableUser, Param1 = username };
            return req.ToByteArray();
        }

        private static byte[] BuildEnableUser(string username)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.EnableUser, Param1 = username };
            return req.ToByteArray();
        }

        private static byte[] BuildDeleteUser(string username)
        {
            var req = new Dcn.Request { Type = Dcn.RequestType.DeleteUser, Param1 = username };
            return req.ToByteArray();
        }
    }
}
