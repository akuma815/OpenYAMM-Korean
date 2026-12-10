using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: AssemblyTitle("OpenYAMM 한국어 패치 설치")]
[assembly: AssemblyDescription("OpenYAMM 3.13용 한국어 대사·폰트 및 선택적 컷신 자막 설치")]
[assembly: AssemblyFileVersion("3.13.1.0")]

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
        if (args.Length < 2 || args[0] != "--install")
            return 2;
        string ffmpeg = null;
        string log = null;
        bool includeSubtitles = true;
        for (int i = 2; i < args.Length; i++)
        {
            if (args[i] == "--no-subtitles")
                includeSubtitles = false;
            else if (args[i] == "--ffmpeg" && i + 1 < args.Length)
                ffmpeg = args[++i];
            else if (args[i] == "--log" && i + 1 < args.Length)
                log = args[++i];
            else
                return 2;
        }
        var progress = new InstallLog(log);
        try
        {
            string shortcut = ReviewInstall.Install(args[1], ffmpeg, includeSubtitles, progress, CancellationToken.None);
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
    private readonly CheckBox includeSubtitles = new CheckBox
    {
        Text = "MM6~MM9 컷신 영상 한국어 자막 자동 합성 포함 (22개 영상)",
        Checked = true,
        AutoSize = true,
        Margin = new Padding(3, 10, 3, 2)
    };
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
        Text = "OpenYAMM 3.13 한국어 패치 설치";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(680, 370);
        ClientSize = new Size(680, 340);
        Font = new Font("맑은 고딕", 10);
        AutoScaleMode = AutoScaleMode.Font;

        var content = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            Padding = new Padding(22),
            ColumnCount = 2,
            RowCount = 9
        };
        content.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        content.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        for (int i = 0; i < 6; i++)
            content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        content.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        content.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        Controls.Add(content);

        AddWide(content, new Label
        {
            Text = "OpenYAMM 3.13 한국어 번역·나눔명조 폰트 및 컷신 자막을 설치합니다.",
            Font = new Font(Font, FontStyle.Bold),
            AutoSize = true,
            Margin = new Padding(3, 0, 3, 12)
        }, 0);
        AddWide(content, new Label { Text = "OpenYAMM 3.13 설치 폴더", AutoSize = true }, 1);
        content.Controls.Add(root, 0, 2);
        content.Controls.Add(browse, 1, 2);
        AddWide(content, includeSubtitles, 3);
        var encoder = new Label
        {
            Text = "로컬 원본 영상에 자막을 입힙니다 (FFmpeg 약 120 MB 자동 다운로드).",
            AutoSize = true,
            Margin = new Padding(22, 2, 3, 6)
        };
        content.Controls.Add(encoder, 0, 4);
        content.Controls.Add(chooseFfmpeg, 1, 4);
        AddWide(content, activity, 5);
        AddWide(content, status, 6);
        var actions = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            AutoSize = true,
            FlowDirection = FlowDirection.RightToLeft,
            WrapContents = false
        };
        actions.Controls.Add(close);
        actions.Controls.Add(install);
        AddWide(content, actions, 8);
        root.Text = FindDefaultRoot();
        status.Text = "기존 세이브와 설정을 유지한 채 languages\\ko에 직접 설치합니다.";

        includeSubtitles.CheckedChanged += delegate
        {
            chooseFfmpeg.Enabled = includeSubtitles.Checked;
            if (!includeSubtitles.Checked)
                encoder.Text = "컷신 자막 합성을 건너뛰고 게임 텍스트·폰트만 빠르게 설치합니다.";
            else
                encoder.Text = String.IsNullOrEmpty(ffmpeg)
                    ? "로컬 원본 영상에 자막을 입힙니다 (FFmpeg 약 120 MB 자동 다운로드)."
                    : "선택한 FFmpeg를 사용합니다.";
        };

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

        root.Enabled = browse.Enabled = includeSubtitles.Enabled = chooseFfmpeg.Enabled = install.Enabled = false;
        close.Text = "취소";
        activity.Style = ProgressBarStyle.Marquee;
        activity.Visible = true;
        cancellation = new CancellationTokenSource();
        bool withSubtitles = includeSubtitles.Checked;
        try
        {
            var progress = new Progress<string>(message => status.Text = message);
            CancellationToken token = cancellation.Token;
            shortcut = await Task.Run(() => ReviewInstall.Install(installRoot, ffmpeg, withSubtitles, progress, token));
            status.Text = "설치가 완료되었습니다. 평소처럼 OpenYAMM.exe를 실행하시면 한국어로 플레이할 수 있습니다.";
            install.Text = "OpenYAMM 실행";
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
            root.Enabled = browse.Enabled = includeSubtitles.Enabled = shortcut == null;
            chooseFfmpeg.Enabled = (shortcut == null) && includeSubtitles.Checked;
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
