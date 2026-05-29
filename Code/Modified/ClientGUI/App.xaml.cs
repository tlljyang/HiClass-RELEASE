using System;
using Microsoft.UI.Xaml;

namespace ClientGUI
{
    public partial class App : Application
    {
        public static Window? MainWindow { get; private set; }

        public App()
        {
            this.InitializeComponent();
            this.UnhandledException += OnUnhandledException;
            AppDomain.CurrentDomain.UnhandledException += (s, e) =>
            {
                System.IO.File.WriteAllText("crash.log",
                    $"[AppDomain] {DateTime.Now}\n{e.ExceptionObject}\n");
            };
        }

        private void OnUnhandledException(object sender, Microsoft.UI.Xaml.UnhandledExceptionEventArgs e)
        {
            System.IO.File.WriteAllText("crash.log",
                $"[WinUI] {DateTime.Now}\n{e.Exception}\n");
            e.Handled = true;
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args)
        {
            try
            {
                MainWindow = new MainWindow();
                MainWindow.Activate();
            }
            catch (Exception ex)
            {
                System.IO.File.WriteAllText("crash.log",
                    $"[OnLaunched] {DateTime.Now}\n{ex}\n");
            }
        }
    }
}
