using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using ClientGUI.Models;

namespace ClientGUI.Views
{
    public sealed partial class LoginPage : Page
    {
        private MainWindow? _mainWindow;

        public LoginPage()
        {
            this.InitializeComponent();
        }

        protected override void OnNavigatedTo(Microsoft.UI.Xaml.Navigation.NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _mainWindow = e.Parameter as MainWindow;
        }

        private void ServerField_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == Windows.System.VirtualKey.Enter && ConnectBtn.IsEnabled)
            {
                Connect_Click(sender, e);
                e.Handled = true;
            }
        }

        private void LoginField_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == Windows.System.VirtualKey.Enter && LoginBtn.IsEnabled)
            {
                Login_Click(sender, e);
                e.Handled = true;
            }
        }

        private async void Connect_Click(object sender, RoutedEventArgs e)
        {
            ConnectBtn.IsEnabled = false;
            StatusInfo.Message = "Connecting...";
            StatusInfo.Severity = InfoBarSeverity.Informational;
            StatusInfo.IsOpen = true;

            string ip = ServerIpBox.Text.Trim();
            if (!int.TryParse(ServerPortBox.Text.Trim(), out int port)) port = 50000;

            bool connected = await _mainWindow!.Network.ConnectAsync(ip, port);

            if (connected)
            {
                StatusInfo.Message = "Connected to server!";
                StatusInfo.Severity = InfoBarSeverity.Success;
                LoginBtn.IsEnabled = true;
            }
            else
            {
                StatusInfo.Message = "Connection failed. Check server IP and port.";
                StatusInfo.Severity = InfoBarSeverity.Error;
                ConnectBtn.IsEnabled = true;
            }
        }

        private async void Login_Click(object sender, RoutedEventArgs e)
        {
            string username = UsernameBox.Text.Trim();
            string password = PasswordBox.Password;

            if (string.IsNullOrEmpty(username) || string.IsNullOrEmpty(password))
            {
                StatusInfo.Message = "Please enter both username and password.";
                StatusInfo.Severity = InfoBarSeverity.Warning;
                StatusInfo.IsOpen = true;
                return;
            }

            LoginBtn.IsEnabled = false;
            StatusInfo.Message = "Authenticating...";
            StatusInfo.Severity = InfoBarSeverity.Informational;
            StatusInfo.IsOpen = true;

            var response = await _mainWindow!.Network.LoginAsync(username, password);

            if (response.Status == ResponseStatus.Success)
            {
                StatusInfo.Message = $"Welcome, {username}! Role: {_mainWindow.Network.CurrentRole}";
                StatusInfo.Severity = InfoBarSeverity.Success;

                if (_mainWindow.Network.CurrentRole == "admin")
                    _mainWindow.NavigateToAdmin();
                else if (_mainWindow.Network.CurrentRole == "sudo")
                    _mainWindow.NavigateToSudo();
                else
                    _mainWindow.NavigateToQuery();
            }
            else
            {
                StatusInfo.Message = $"Login failed: {response.Message}";
                StatusInfo.Severity = InfoBarSeverity.Error;
                LoginBtn.IsEnabled = true;
            }
        }
    }
}
