using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: AssemblyTitle("OpenYAMM 한국어 검토판 설치")]
[assembly: AssemblyDescription("OpenYAMM 3.10용 한국어 대사 및 컷신 자막 설치")]
[assembly: AssemblyFileVersion("3.10.1.0")]

internal static class ReviewSetup
{
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length != 0)
            return InstallFromCommandLine(args);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new SetupForm());
        return 0;
    }

    private static int InstallFromCommandLine(string[] args)
    {
        if (args.Length < 2 || args[0] != "--install" || args.Length % 2 != 0)
            return 2;
        string ffmpeg = null;
        string log = null;
        for (int i = 2; i < args.Length; i += 2)
        {
            if (args[i] == "--ffmpeg")
                ffmpeg = args[i + 1];
            else if (args[i] == "--log")
                log = args[i + 1];
            else
                return 2;
        }
        var progress = new InstallLog(log);
        try
        {
            string shortcut = ReviewInstall.Install(args[1], ffmpeg, progress, CancellationToken.None);
            progress.Report("설치 완료 " + shortcut);
            return 0;
        }
        catch (Exception ex)
        {
            progress.Report(ex.ToString());
            return 1;
        }
    }

    private sealed class InstallLog : IProgress<string>
    {
        private readonly string path;

        internal InstallLog(string path)
        {
            this.path = path;
        }

        public void Report(string value)
        {
            if (path != null)
                File.AppendAllText(path, value + Environment.NewLine);
        }
    }
}

internal sealed class SetupForm : Form
{
    private readonly TextBox root = new TextBox { Dock = DockStyle.Fill };
    private readonly Button browse = new Button { Text = "찾아보기", AutoSize = true };
    private readonly Button chooseFfmpeg = new Button { Text = "기존 FFmpeg 선택", AutoSize = true };
    private readonly Button install = new Button { Text = "설치", AutoSize = true };
    private readonly Button close = new Button { Text = "닫기", AutoSize = true };
    private readonly Label status = new Label { AutoSize = true, Dock = DockStyle.Fill };
    private readonly ProgressBar activity = new ProgressBar { Dock = DockStyle.Fill, Height = 18, Visible = false };
    private CancellationTokenSource cancellation;
    private string ffmpeg;
    private string shortcut;

    internal SetupForm()
    {
        Text = "OpenYAMM 3.10 한국어 검토판";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(660, 330);
        ClientSize = new Size(660, 295);
        Font = new Font("맑은 고딕", 10);
        AutoScaleMode = AutoScaleMode.Font;

        var content = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            Padding = new Padding(22),
            ColumnCount = 2,
            RowCount = 8
        };
        content.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        content.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        for (int i = 0; i < 5; i++)
            content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        content.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        Controls.Add(content);

        AddWide(content, new Label
        {
            Text = "한국어 대사와 MM6~MM9 컷신 자막 22개를 설치합니다.",
            Font = new Font(Font, FontStyle.Bold),
            AutoSize = true,
            Margin = new Padding(3, 0, 3, 12)
        }, 0);
        AddWide(content, new Label { Text = "OpenYAMM 3.10 설치 폴더", AutoSize = true }, 1);
        content.Controls.Add(root, 0, 2);
        content.Controls.Add(browse, 1, 2);
        var encoder = new Label
        {
            Text = "자막 처리 도구를 약 120 MB 내려받습니다.",
            AutoSize = true,
            Margin = new Padding(3, 8, 3, 5)
        };
        content.Controls.Add(encoder, 0, 3);
        content.Controls.Add(chooseFfmpeg, 1, 3);
        AddWide(content, activity, 4);
        AddWide(content, status, 5);
        var actions = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            FlowDirection = FlowDirection.RightToLeft,
            WrapContents = false
        };
        actions.Controls.Add(close);
        actions.Controls.Add(install);
        AddWide(content, actions, 7);
        root.Text = FindDefaultRoot();
        status.Text = "설치 폴더에 한국어 검토판 바로가기를 만듭니다.";

        browse.Click += delegate
        {
            using (var picker = new FolderBrowserDialog())
            {
                picker.Description = "OpenYAMM.exe와 app 폴더가 있는 곳을 선택하세요.";
                if (Directory.Exists(root.Text))
                    picker.SelectedPath = root.Text;
                if (picker.ShowDialog(this) == DialogResult.OK)
                    root.Text = picker.SelectedPath;
            }
        };
        chooseFfmpeg.Click += delegate
        {
            using (var picker = new OpenFileDialog { Filter = "FFmpeg 실행 파일|ffmpeg.exe", Title = "FFmpeg 실행 파일 선택" })
            {
                if (picker.ShowDialog(this) == DialogResult.OK)
                {
                    ffmpeg = picker.FileName;
                    encoder.Text = "선택한 FFmpeg를 사용합니다.";
                }
            }
        };
        install.Click += InstallClicked;
        close.Click += delegate { Close(); };
        FormClosing += delegate(object sender, FormClosingEventArgs e)
        {
            if (cancellation != null)
            {
                e.Cancel = true;
                status.Text = "설치를 취소하고 있습니다.";
                cancellation.Cancel();
            }
        };
        AcceptButton = install;
    }

    private async void InstallClicked(object sender, EventArgs args)
    {
        if (shortcut != null)
        {
            try { Process.Start(shortcut); }
            catch (Exception ex) { MessageBox.Show(this, ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error); }
            return;
        }

        string installRoot;
        try { installRoot = ReviewInstall.ValidateRoot(root.Text); }
        catch (Exception ex)
        {
            MessageBox.Show(this, ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return;
        }

        root.Enabled = browse.Enabled = chooseFfmpeg.Enabled = install.Enabled = false;
        close.Text = "취소";
        activity.Style = ProgressBarStyle.Marquee;
        activity.Visible = true;
        cancellation = new CancellationTokenSource();
        try
        {
            var progress = new Progress<string>(message => status.Text = message);
            CancellationToken token = cancellation.Token;
            shortcut = await Task.Run(() => ReviewInstall.Install(installRoot, ffmpeg, progress, token));
            status.Text = "설치가 완료되었습니다. 아래 버튼이나 설치 폴더의 한국어 검토판 바로가기로 실행할 수 있습니다.";
            install.Text = "검토판 실행";
        }
        catch (OperationCanceledException)
        {
            status.Text = "설치를 취소했습니다.";
        }
        catch (Exception ex)
        {
            status.Text = "설치를 완료하지 못했습니다.";
            MessageBox.Show(this, ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        finally
        {
            cancellation.Dispose();
            cancellation = null;
            activity.Visible = false;
            close.Text = "닫기";
            root.Enabled = browse.Enabled = chooseFfmpeg.Enabled = shortcut == null;
            install.Enabled = true;
        }
    }

    private static void AddWide(TableLayoutPanel panel, Control control, int row)
    {
        panel.Controls.Add(control, 0, row);
        panel.SetColumnSpan(control, 2);
    }

    private static string FindDefaultRoot()
    {
        string adjacent = AppDomain.CurrentDomain.BaseDirectory;
        if (File.Exists(Path.Combine(adjacent, "app", "current")))
            return adjacent;
        return DriveInfo.GetDrives().Where(drive => drive.DriveType == DriveType.Fixed)
            .Select(drive => Path.Combine(drive.RootDirectory.FullName, "OpenYAMM"))
            .FirstOrDefault(path => File.Exists(Path.Combine(path, "app", "current"))) ?? "";
    }
}
