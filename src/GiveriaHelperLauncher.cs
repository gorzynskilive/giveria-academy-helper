using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

internal sealed class HelperForm : Form
{
    private readonly TextBox hpBox = new TextBox();
    private readonly TextBox mpBox = new TextBox();
    private readonly Button startButton = new Button();
    private readonly Button stopButton = new Button();
    private readonly Label statusLabel = new Label();
    private readonly Timer timer = new Timer();
    private Process helper;
    private readonly string baseDir;
    private readonly string settingsPath;

    public HelperForm()
    {
        baseDir = AppDomain.CurrentDomain.BaseDirectory;
        settingsPath = Path.Combine(baseDir, "GiveriaHelper.settings");

        Text = "Giveria Academy Helper v0.14";
        ClientSize = new Size(360, 235);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        Font = new Font("Segoe UI", 9F);

        var title = new Label { Text = "Giveria Academy Helper", Font = new Font("Segoe UI", 14F, FontStyle.Bold), AutoSize = true, Location = new Point(24, 18) };
        var hint = new Label { Text = "Podaj aktualne wartości maksymalne.\nBieżące HP i MP nie muszą być pełne.", AutoSize = true, Location = new Point(25, 52) };
        var hpLabel = new Label { Text = "Max HP", AutoSize = true, Location = new Point(25, 101) };
        var mpLabel = new Label { Text = "Max MP", AutoSize = true, Location = new Point(185, 101) };

        hpBox.Location = new Point(25, 121); hpBox.Size = new Size(145, 24);
        mpBox.Location = new Point(185, 121); mpBox.Size = new Size(145, 24);
        startButton.Text = "Start"; startButton.Location = new Point(25, 160); startButton.Size = new Size(145, 32);
        stopButton.Text = "Zatrzymaj"; stopButton.Location = new Point(185, 160); stopButton.Size = new Size(145, 32); stopButton.Enabled = false;
        statusLabel.Text = "Status: zatrzymany"; statusLabel.AutoSize = true; statusLabel.Location = new Point(25, 205);

        Controls.AddRange(new Control[] { title, hint, hpLabel, mpLabel, hpBox, mpBox, startButton, stopButton, statusLabel });
        AcceptButton = startButton;

        startButton.Click += ToggleHelper;
        stopButton.Click += StopHelper;
        FormClosing += OnClosing;
        timer.Interval = 500;
        timer.Tick += CheckHelper;
        timer.Start();
        DeleteOldLogs();
        LoadSettings();
    }

    private void DeleteOldLogs()
    {
        try
        {
            foreach (string file in Directory.GetFiles(baseDir, "GiveriaHelper-v*.log", SearchOption.TopDirectoryOnly))
                File.Delete(file);
        }
        catch { }
    }

    private void ToggleHelper(object sender, EventArgs e)
    {
        if (helper != null && !helper.HasExited)
        {
            try
            {
                File.WriteAllText(Path.Combine(baseDir, "GiveriaHelper.control"), Guid.NewGuid().ToString());
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "Nie udało się zmienić stanu:\n" + ex.Message, "Błąd", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            return;
        }

        int hp, mp;
        if (!int.TryParse(hpBox.Text.Trim(), out hp) || hp <= 0 || !int.TryParse(mpBox.Text.Trim(), out mp) || mp <= 0)
        {
            MessageBox.Show(this, "Wpisz poprawne dodatnie liczby Max HP i Max MP.", "Niepoprawne wartości", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }

        string script = Path.Combine(baseDir, "GiveriaAcademyHelper.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show(this, "Brakuje pliku GiveriaAcademyHelper.ps1 obok aplikacji.", "Brak pliku", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }

        try
        {
            SaveSettings();
            var info = new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" -MaxHp " + hp + " -MaxMana " + mp + " -StartRunning",
                UseShellExecute = false,
                CreateNoWindow = true,
                WorkingDirectory = baseDir
            };
            helper = Process.Start(info);
            SetRunning(true);
            startButton.Text = "Pauza";
            statusLabel.Text = "Status: automatyka włączona";
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, "Nie udało się uruchomić helpera:\n" + ex.Message, "Błąd", MessageBoxButtons.OK, MessageBoxIcon.Error);
            SetRunning(false);
        }
    }

    private void StopHelper(object sender, EventArgs e)
    {
        if (helper != null && !helper.HasExited)
        {
            try { helper.Kill(); helper.WaitForExit(1500); } catch { }
        }
        helper = null;
        SetRunning(false);
        startButton.Text = "Start";
        statusLabel.Text = "Status: zatrzymany";
    }

    private void CheckHelper(object sender, EventArgs e)
    {
        if (helper != null && helper.HasExited)
        {
            helper.Dispose();
            helper = null;
            SetRunning(false);
            startButton.Text = "Start";
            statusLabel.Text = "Status: helper zakończył działanie";
            return;
        }

        if (helper != null && !helper.HasExited)
        {
            try
            {
                string statePath = Path.Combine(baseDir, "GiveriaHelper.state");
                if (!File.Exists(statePath)) return;
                string state = File.ReadAllText(statePath).Trim();
                if (state == "ON")
                {
                    startButton.Text = "Pauza";
                    statusLabel.Text = "Status: automatyka włączona";
                }
                else if (state == "OFF")
                {
                    startButton.Text = "Wznów";
                    statusLabel.Text = "Status: pauza";
                }
            }
            catch { }
        }
    }

    private void SetRunning(bool running)
    {
        startButton.Enabled = true;
        stopButton.Enabled = running;
        hpBox.Enabled = !running;
        mpBox.Enabled = !running;
    }

    private void LoadSettings()
    {
        try
        {
            if (!File.Exists(settingsPath)) return;
            string[] values = File.ReadAllLines(settingsPath);
            if (values.Length > 0) hpBox.Text = values[0];
            if (values.Length > 1) mpBox.Text = values[1];
        }
        catch { }
    }

    private void SaveSettings()
    {
        try { File.WriteAllLines(settingsPath, new[] { hpBox.Text.Trim(), mpBox.Text.Trim() }); } catch { }
    }

    private void OnClosing(object sender, FormClosingEventArgs e)
    {
        if (helper != null && !helper.HasExited)
        {
            var answer = MessageBox.Show(this, "Helper nadal działa. Zatrzymać go i zamknąć aplikację?", "Zamykanie", MessageBoxButtons.YesNo, MessageBoxIcon.Question);
            if (answer == DialogResult.No) { e.Cancel = true; return; }
            StopHelper(null, EventArgs.Empty);
        }
    }
}

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new HelperForm());
    }
}
