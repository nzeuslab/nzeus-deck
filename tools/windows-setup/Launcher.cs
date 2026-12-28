using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

internal static class Launcher
{
    [STAThread]
    private static void Main()
    {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(root, "app", "Setup.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show("Extract the entire ZIP before opening NZEUS Deck Setup.", "NZEUS Deck Setup");
            return;
        }

        try
        {
            string powershell = Path.Combine(Environment.SystemDirectory,
                @"WindowsPowerShell\v1.0\powershell.exe");
            var options = new ProcessStartInfo(powershell,
                "-NoProfile -STA -ExecutionPolicy Bypass -File \"" + script + "\"");
            options.UseShellExecute = false;
            options.CreateNoWindow = true;
            options.WorkingDirectory = root;
            options.EnvironmentVariables.Remove("NZ_RK_FAKE_DISKS");
            options.EnvironmentVariables.Remove("NZ_RK_RELEASE");
            options.EnvironmentVariables.Remove("NZ_RK_CONSOLE_DIR");
            using (Process installer = Process.Start(options))
            {
                installer.WaitForExit();
                if (installer.ExitCode != 0)
                    MessageBox.Show("The installer could not start. Extract the full ZIP again.", "NZEUS Deck Setup");
            }
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "NZEUS Deck Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
