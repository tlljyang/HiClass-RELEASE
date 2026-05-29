using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using ClientGUI.Services;
using ClientGUI.Views;

namespace ClientGUI
{
    public sealed partial class MainWindow : Window
    {
        public NetworkService Network { get; } = new();
        public CacheService Cache { get; } = new();

        public MainWindow()
        {
            this.InitializeComponent();
            this.Title = "Course Timetable Inquiry System";
            this.AppWindow.Resize(new global::Windows.Graphics.SizeInt32(2000, 1400));

            Network.OnAccountKicked += OnAccountKicked;

            NavigateToLogin();
        }

        private void OnAccountKicked()
        {
            DispatcherQueue.TryEnqueue(() =>
            {
                Network.Disconnect();
                var dialog = new ContentDialog
                {
                    Title = "Account Disabled",
                    Content = "Your account has been disabled or deleted by an administrator. You will be returned to the login page.",
                    CloseButtonText = "OK",
                    XamlRoot = this.Content.XamlRoot
                };
                dialog.ShowAsync();
                NavigateToLogin();
            });
        }

        public void NavigateToLogin()
        {
            RootFrame.Navigate(typeof(LoginPage), this);
        }

        public void NavigateToQuery()
        {
            RootFrame.Navigate(typeof(QueryPage), this);
        }

        public void NavigateToAdmin()
        {
            RootFrame.Navigate(typeof(AdminPage), this);
        }

        public void NavigateToSudo()
        {
            RootFrame.Navigate(typeof(SudoPage), this);
        }
    }
}
