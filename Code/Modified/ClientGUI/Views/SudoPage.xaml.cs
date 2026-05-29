using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using ClientGUI.Models;

namespace ClientGUI.Views
{
    public class SudoUserInfo
    {
        public string Username { get; set; } = "";
        public string Role { get; set; } = "";
        public bool Enabled { get; set; } = true;
        public string StatusDisplay => Enabled ? "Active" : "Disabled";
        public Brush StatusBrush => Enabled
            ? new SolidColorBrush(Microsoft.UI.Colors.Green)
            : new SolidColorBrush(Microsoft.UI.Colors.OrangeRed);
    }

    public sealed partial class SudoPage : Page
    {
        private MainWindow? _mainWindow;
        private ObservableCollection<SudoUserInfo> _allUsers = new();
        private List<UserInfo> _allUsersList = new();
        private UserInfo? _selectedUpdateUser;
        private UserInfo? _selectedDeleteUser;
        private bool _suppressTextChanged;

        public SudoPage()
        {
            this.InitializeComponent();
        }

        protected override void OnNavigatedTo(Microsoft.UI.Xaml.Navigation.NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _mainWindow = e.Parameter as MainWindow;
            if (_mainWindow != null)
            {
                SudoText.Text = _mainWindow.Network.CurrentUser;
                _mainWindow.Network.OnUsersChanged -= OnRemoteUsersChanged;
                _mainWindow.Network.OnUsersChanged += OnRemoteUsersChanged;
            }
            _ = LoadUsersAsync();
        }

        private void OnRemoteUsersChanged()
        {
            DispatcherQueue.TryEnqueue(async () =>
            {
                await LoadUsersAsync();
                if (_selectedDeleteUser != null)
                {
                    var updated = _allUsersList.FirstOrDefault(u => u.Username == _selectedDeleteUser.Username);
                    if (updated != null)
                    {
                        _selectedDeleteUser = updated;
                        ShowDeleteUserSelection(updated);
                    }
                }
            });
        }

        private async System.Threading.Tasks.Task LoadUsersAsync()
        {
            if (_mainWindow == null) return;
            var response = await _mainWindow.Network.ListUsersAsync();
            _allUsers.Clear();
            _allUsersList.Clear();
            if (response.Status == ResponseStatus.Success)
            {
                foreach (var u in response.Users)
                {
                    _allUsers.Add(new SudoUserInfo { Username = u.Username, Role = u.Role, Enabled = u.Enabled });
                    _allUsersList.Add(u);
                }
            }
            ViewAllCount.Text = $"Total: {_allUsers.Count} users";
            ViewAllList.ItemsSource = _allUsers;
        }

        private List<UserInfo> FuzzySearchUsers(string text)
        {
            return _allUsersList.Where(u =>
                u.Username.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                u.Role.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0
            ).ToList();
        }

        // === View All Search ===

        private void ViewAllSearchBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                ViewAllList.ItemsSource = _allUsers;
                ViewAllCount.Text = $"Total: {_allUsers.Count} users";
                return;
            }
            var matches = FuzzySearchUsers(text);
            sender.ItemsSource = matches.Select(u => $"{u.Username} ({u.Role})").ToList();
            var filtered = matches.Select(u => new SudoUserInfo { Username = u.Username, Role = u.Role, Enabled = u.Enabled }).ToList();
            ViewAllList.ItemsSource = filtered;
            ViewAllCount.Text = $"Showing: {filtered.Count} user(s)";
        }

        private void ViewAllSearchBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var parenIdx = item.IndexOf(" (");
                if (parenIdx > 0)
                {
                    string username = item.Substring(0, parenIdx);
                    var match = _allUsersList.FirstOrDefault(u => u.Username == username);
                    if (match != null)
                    {
                        sender.Text = match.Username;
                        var filtered = new List<SudoUserInfo> { new SudoUserInfo { Username = match.Username, Role = match.Role, Enabled = match.Enabled } };
                        ViewAllList.ItemsSource = filtered;
                        ViewAllCount.Text = "Showing: 1 user";
                    }
                }
            }
        }

        // === Create User ===

        private async void CreateUser_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;

            string username = CreateUsernameBox.Text?.Trim() ?? "";
            string password = CreatePasswordBox.Password ?? "";
            string role = CreateRoleCombo.SelectedItem?.ToString() ?? "student";

            if (string.IsNullOrEmpty(username) || string.IsNullOrEmpty(password))
            {
                ShowStatus("Username and password are required.", InfoBarSeverity.Warning);
                return;
            }

            var resp = await _mainWindow.Network.CreateUserAsync(username, password, role);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? $"User '{username}' created successfully!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            if (resp.Status == ResponseStatus.Success)
            {
                CreateUsernameBox.Text = "";
                CreatePasswordBox.Password = "";
                CreateRoleCombo.SelectedIndex = 1;
                await LoadUsersAsync();
            }
        }

        // === Update User ===

        private void UpdateUserBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (_suppressTextChanged) return;
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (_selectedUpdateUser != null &&
                text.Equals(_selectedUpdateUser.Username, StringComparison.OrdinalIgnoreCase))
            {
                return;
            }
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                _selectedUpdateUser = null;
                UpdateUserFieldsPanel.Visibility = Visibility.Collapsed;
                return;
            }
            _selectedUpdateUser = null;
            UpdateUserFieldsPanel.Visibility = Visibility.Collapsed;
            var matches = FuzzySearchUsers(text);
            sender.ItemsSource = matches.Select(u => $"{u.Username} ({u.Role})").ToList();
        }

        private void UpdateUserBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var parenIdx = item.IndexOf(" (");
                if (parenIdx > 0)
                {
                    string username = item.Substring(0, parenIdx);
                    var match = _allUsersList.FirstOrDefault(u => u.Username == username);
                    if (match != null)
                    {
                        _selectedUpdateUser = match;
                        _suppressTextChanged = true;
                        sender.Text = match.Username;
                        DispatcherQueue.TryEnqueue(() => { _suppressTextChanged = false; });
                        ShowUpdateUserSelection(match);
                    }
                }
            }
        }

        private void ShowUpdateUserSelection(UserInfo match)
        {
            UpdateUserFieldsPanel.Visibility = Visibility.Visible;
            UpdateNewUsernameBox.Text = match.Username;
            UpdateNewPasswordBox.Password = "";
            for (int i = 0; i < UpdateRoleCombo.Items.Count; i++)
            {
                if (UpdateRoleCombo.Items[i] is string s && s == match.Role)
                {
                    UpdateRoleCombo.SelectedIndex = i;
                    break;
                }
            }
            ShowStatus($"Selected: {match.Username} ({match.Role})", InfoBarSeverity.Success);
        }

        private async void UpdateUser_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;
            if (_selectedUpdateUser == null)
            {
                ShowStatus("Please select a user from the dropdown first.", InfoBarSeverity.Warning);
                return;
            }

            string oldUsername = _selectedUpdateUser.Username;
            string newUsername = UpdateNewUsernameBox.Text?.Trim() ?? oldUsername;
            string newPassword = UpdateNewPasswordBox.Password ?? "";
            string newRole = UpdateRoleCombo.SelectedItem?.ToString() ?? _selectedUpdateUser.Role;

            var resp = await _mainWindow.Network.UpdateUserAsync(oldUsername, newUsername, newPassword, newRole);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? "User updated!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            await LoadUsersAsync();

            if (resp.Status == ResponseStatus.Success)
            {
                _selectedUpdateUser = null;
                UpdateUserFieldsPanel.Visibility = Visibility.Collapsed;
                UpdateUserBox.Text = "";
            }
        }

        // === Common ===

        private void Logout_Click(object sender, RoutedEventArgs e)
        {
            _mainWindow?.Network.Disconnect();
            _mainWindow?.NavigateToLogin();
        }

        private async void RefreshUsers_Click(object sender, RoutedEventArgs e)
        {
            await LoadUsersAsync();
        }

        private void ShowStatus(string message, InfoBarSeverity severity)
        {
            StatusInfo.Message = message;
            StatusInfo.Severity = severity;
            StatusInfo.IsOpen = true;
        }

        // === Delete User ===

        private void DeleteUserBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (_suppressTextChanged) return;
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (_selectedDeleteUser != null &&
                text.Equals(_selectedDeleteUser.Username, StringComparison.OrdinalIgnoreCase))
            {
                return;
            }
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                _selectedDeleteUser = null;
                DeleteUserPanel.Visibility = Visibility.Collapsed;
                return;
            }
            _selectedDeleteUser = null;
            DeleteUserPanel.Visibility = Visibility.Collapsed;
            var matches = FuzzySearchUsers(text);
            sender.ItemsSource = matches.Select(u => $"{u.Username} ({u.Role})").ToList();
        }

        private void DeleteUserBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var parenIdx = item.IndexOf(" (");
                if (parenIdx > 0)
                {
                    string username = item.Substring(0, parenIdx);
                    var match = _allUsersList.FirstOrDefault(u => u.Username == username);
                    if (match != null)
                    {
                        _selectedDeleteUser = match;
                        _suppressTextChanged = true;
                        sender.Text = match.Username;
                        DispatcherQueue.TryEnqueue(() => { _suppressTextChanged = false; });
                        ShowDeleteUserSelection(match);
                    }
                }
            }
        }

        private void ShowDeleteUserSelection(UserInfo user)
        {
            DeleteUserPanel.Visibility = Visibility.Visible;

            bool isSudo = user.Role == "sudo";
            bool isSelf = _mainWindow != null && user.Username == _mainWindow.Network.CurrentUser;

            string statusText = $"Selected: {user.Username} ({user.Role})";
            if (!user.Enabled) statusText += " [DISABLED]";
            else statusText += " [ACTIVE]";
            if (isSudo) statusText += " - Cannot modify sudo";
            if (isSelf) statusText += " - Cannot modify yourself";
            DeleteUserInfo.Text = statusText;

            DisableUserBtn.IsEnabled = !isSudo && !isSelf && user.Enabled;
            EnableUserBtn.IsEnabled = !isSudo && !isSelf && !user.Enabled;
            DeleteUserBtn.IsEnabled = !isSudo && !isSelf;
        }

        private async void DisableUser_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null || _selectedDeleteUser == null) return;

            var dialog = new ContentDialog
            {
                Title = "Confirm Disable",
                Content = $"Are you sure you want to disable user '{_selectedDeleteUser.Username}'? They will be immediately logged out and cannot log in again until re-enabled.",
                PrimaryButtonText = "Disable",
                CloseButtonText = "Cancel",
                DefaultButton = ContentDialogButton.Close,
                XamlRoot = this.XamlRoot
            };
            var result = await dialog.ShowAsync();
            if (result != ContentDialogResult.Primary) return;

            var resp = await _mainWindow.Network.DisableUserAsync(_selectedDeleteUser.Username);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? $"User '{_selectedDeleteUser.Username}' disabled successfully!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            if (resp.Status == ResponseStatus.Success)
            {
                await RefreshAfterUserChange(_selectedDeleteUser.Username);
            }
        }

        private async void EnableUser_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null || _selectedDeleteUser == null) return;

            var resp = await _mainWindow.Network.EnableUserAsync(_selectedDeleteUser.Username);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? $"User '{_selectedDeleteUser.Username}' enabled successfully!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            if (resp.Status == ResponseStatus.Success)
            {
                await RefreshAfterUserChange(_selectedDeleteUser.Username);
            }
        }

        private async void DeleteUser_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null || _selectedDeleteUser == null) return;

            var dialog = new ContentDialog
            {
                Title = "Confirm Permanent Deletion",
                Content = $"Are you sure you want to PERMANENTLY DELETE user '{_selectedDeleteUser.Username}'? This action cannot be undone. The user will be immediately logged out.",
                PrimaryButtonText = "Delete Permanently",
                CloseButtonText = "Cancel",
                DefaultButton = ContentDialogButton.Close,
                XamlRoot = this.XamlRoot
            };
            var result = await dialog.ShowAsync();
            if (result != ContentDialogResult.Primary) return;

            var resp = await _mainWindow.Network.DeleteUserAsync(_selectedDeleteUser.Username);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? $"User '{_selectedDeleteUser.Username}' permanently deleted!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            if (resp.Status == ResponseStatus.Success)
            {
                string deletedUser = _selectedDeleteUser.Username;
                _selectedDeleteUser = null;
                await LoadUsersAsync();
                DeleteUserPanel.Visibility = Visibility.Collapsed;
                DeleteUserBox.Text = "";
            }
        }

        private async System.Threading.Tasks.Task RefreshAfterUserChange(string username)
        {
            await LoadUsersAsync();
            var updated = _allUsersList.FirstOrDefault(u => u.Username == username);
            if (updated != null)
            {
                _selectedDeleteUser = updated;
                ShowDeleteUserSelection(updated);
            }
            else
            {
                _selectedDeleteUser = null;
                DeleteUserPanel.Visibility = Visibility.Collapsed;
                DeleteUserBox.Text = "";
            }
        }
    }
}
