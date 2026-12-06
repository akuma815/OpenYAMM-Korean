using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

internal static class ReviewInstall
{
    internal const string Version = "3.10";
    internal const string ProfileName = "Korean-3.10";
    internal const string ShortcutName = "OpenYAMM 한국어판.lnk";
    internal const int SubtitleCount = 22;
    private const string PayloadName = "OpenYAMM.KoreanReview.Payload.zip";
    private const string LauncherName = "OpenYAMM-Korean-Review-Launcher.exe";
    private const string FfmpegUrl =
        "https://www.gyan.dev/ffmpeg/builds/packages/ffmpeg-9.1-essentials_build.zip";
    private const string FfmpegSha256 = "b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd";

    private sealed class ContentIndex
    {
        public string release { get; set; }
        public string store { get; set; }
        public Pack[] packs { get; set; }
    }

    private sealed class Pack
    {
        public string mount { get; set; }
        public string file { get; set; }
    }

    private sealed class Cutscene
    {
        public string World;
        public string Stem;
        public string Subtitle;
        public string Original;
    }

    internal static string ValidateRoot(string path)
    {
        if (String.IsNullOrWhiteSpace(path))
            throw new InvalidOperationException("OpenYAMM 설치 폴더를 선택하세요.");

        string root = new DirectoryInfo(path.Trim()).FullName;
        string versionFile = Path.Combine(root, "app", "current");
        if (!File.Exists(versionFile))
            throw new InvalidOperationException("OpenYAMM.exe와 app 폴더가 있는 설치 폴더를 선택하세요.");
        string version = File.ReadAllText(versionFile).Trim();
        if (version != Version)
            throw new InvalidOperationException("이 검토판은 OpenYAMM " + Version + "용입니다. 설치된 버전은 " + version + "입니다.");
        string app = Path.Combine(root, "app", Version);
        if (!File.Exists(Path.Combine(app, "openyamm.exe")) || !File.Exists(Path.Combine(app, "index.json")))
            throw new InvalidOperationException("OpenYAMM " + Version + " 실행 파일과 콘텐츠 인덱스가 필요합니다.");
        return root;
    }

    internal static string Install(string path, string ffmpegPath, bool includeSubtitles, IProgress<string> progress, CancellationToken cancel)
    {
        string root = ValidateRoot(path);
        string app = Path.Combine(root, "app", Version);
        string profile = Path.Combine(root, ProfileName);
        string temp = Path.Combine(Path.GetTempPath(), "OpenYammKoSetup-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(temp);
        try
        {
            progress.Report("한국어 번역과 폰트 파일을 준비하고 있습니다.");
            using (Stream resource = Assembly.GetExecutingAssembly().GetManifestResourceStream(PayloadName))
            using (var archive = new ZipArchive(resource, ZipArchiveMode.Read))
                archive.ExtractToDirectory(temp);
            string language = Path.Combine(temp, "ko");
            if (includeSubtitles)
            {
                var cutscenes = Directory.GetFiles(Path.Combine(temp, "subtitles"), "*.srt", SearchOption.AllDirectories)
                    .Select(subtitle => new Cutscene
                    {
                        World = new FileInfo(subtitle).Directory.Name,
                        Stem = Path.GetFileNameWithoutExtension(subtitle),
                        Subtitle = subtitle
                    })
                    .OrderBy(scene => scene.World, StringComparer.Ordinal)
                    .ThenBy(scene => scene.Stem, StringComparer.OrdinalIgnoreCase)
                    .ToArray();
                if (cutscenes.Length != SubtitleCount)
                    throw new InvalidDataException("설치 프로그램의 자막 파일 수가 올바르지 않습니다.");

                progress.Report("설치된 게임에서 컷신 원본 22개를 확인하고 있습니다.");
                ExtractOriginals(app, temp, cutscenes, cancel);
                cancel.ThrowIfCancellationRequested();
                string ffmpeg = String.IsNullOrWhiteSpace(ffmpegPath) ? DownloadFfmpeg(temp, progress, cancel) : Path.GetFullPath(ffmpegPath);
                if (!File.Exists(ffmpeg))
                    throw new FileNotFoundException("선택한 FFmpeg 실행 파일을 찾을 수 없습니다.", ffmpeg);

                string render = Directory.CreateDirectory(Path.Combine(temp, "render")).FullName;
                string fontDir = Directory.CreateDirectory(Path.Combine(render, "fonts")).FullName;
                File.Copy(Path.Combine(language, "engine", "fonts", "truetype", "korean.ttf"), Path.Combine(fontDir, "korean.ttf"));
                for (int i = 0; i < cutscenes.Length; i++)
                {
                    cancel.ThrowIfCancellationRequested();
                    Cutscene scene = cutscenes[i];
                    progress.Report(String.Format("컷신 자막 처리 {0}/{1}  ·  {2}  {3}", i + 1, cutscenes.Length, scene.World.ToUpperInvariant(), scene.Stem));
                    string outputDir = Directory.CreateDirectory(Path.Combine(language, "worlds", scene.World, "videos", "Cutscenes")).FullName;
                    string output = Path.Combine(outputDir, scene.Stem + ".ogv");
                    File.Copy(scene.Subtitle, Path.Combine(render, "subtitle.srt"), true);
                    Render(ffmpeg, render, scene, output, cancel);
                }
            }
            else
            {
                // Preserve previously rendered cutscenes in the profile when updating text/font only
                string existingWorlds = Path.Combine(profile, "languages", "ko", "worlds");
                if (Directory.Exists(existingWorlds))
                    CopyDirectory(existingWorlds, Path.Combine(language, "worlds"));
            }
            cancel.ThrowIfCancellationRequested();
            progress.Report("한국어 패치와 바로가기를 설치하고 있습니다.");
            Commit(root, app, profile, language);
            return Path.Combine(root, ShortcutName);
        }
        finally
        {
            DeleteTemporaryDirectory(temp);
        }
    }

    private static void ExtractOriginals(string app, string temp, Cutscene[] scenes, CancellationToken cancel)
    {
        string indexPath = Path.Combine(app, "index.json");
        var serializer = new JavaScriptSerializer { MaxJsonLength = Int32.MaxValue };
        var index = serializer.Deserialize<ContentIndex>(File.ReadAllText(indexPath));
        if (index == null || index.release != Version || String.IsNullOrWhiteSpace(index.store) || index.packs == null)
            throw new InvalidDataException("OpenYAMM 3.10 콘텐츠 인덱스를 읽을 수 없습니다.");
        string store = Path.GetFullPath(Path.Combine(app, index.store));
        string originals = Directory.CreateDirectory(Path.Combine(temp, "originals")).FullName;

        foreach (var world in scenes.GroupBy(scene => scene.World))
        {
            string mount = "/worlds/" + world.Key + "/videos";
            var wanted = world.ToDictionary(scene => "Cutscenes/" + scene.Stem + ".ogv", StringComparer.OrdinalIgnoreCase);
            foreach (Pack pack in index.packs.Where(pack => pack.mount == mount))
            {
                cancel.ThrowIfCancellationRequested();
                if (String.IsNullOrWhiteSpace(pack.file) || Path.GetFileName(pack.file) != pack.file)
                    throw new InvalidDataException("콘텐츠 인덱스에 올바르지 않은 팩 경로가 있습니다.");
                string zip = Path.Combine(store, pack.file);
                if (!File.Exists(zip))
                    throw new FileNotFoundException("원본 컷신 팩이 없습니다. OpenYAMM에서 게임 콘텐츠를 먼저 설치하세요.", zip);

                using (ZipArchive archive = ZipFile.OpenRead(zip))
                {
                    foreach (ZipArchiveEntry entry in archive.Entries)
                    {
                        Cutscene scene;
                        if (!wanted.TryGetValue(entry.FullName, out scene))
                            continue;
                        cancel.ThrowIfCancellationRequested();
                        scene.Original = Path.Combine(originals, scene.World + "-" + scene.Stem + ".ogv");
                        entry.ExtractToFile(scene.Original);
                        wanted.Remove(entry.FullName);
                    }
                }
            }
            if (wanted.Count > 0)
                throw new InvalidDataException("다음 원본 컷신을 찾을 수 없습니다. " + world.Key + " " + String.Join(", ", wanted.Keys));
        }
    }

    private static string DownloadFfmpeg(string temp, IProgress<string> progress, CancellationToken cancel)
    {
        progress.Report("Gyan.dev에서 FFmpeg 9.1을 내려받고 있습니다. 약 120 MB입니다.");
        string zip = Path.Combine(temp, "ffmpeg.zip");
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        var request = (HttpWebRequest)WebRequest.Create(FfmpegUrl);
        request.Timeout = 30000;
        request.ReadWriteTimeout = 30000;
        using (cancel.Register(request.Abort))
        {
            try
            {
                using (var response = (HttpWebResponse)request.GetResponse())
                using (Stream input = response.GetResponseStream())
                using (FileStream output = File.Create(zip))
                {
                    var buffer = new byte[128 * 1024];
                    long nextReport = 8 * 1024 * 1024;
                    int length;
                    while ((length = input.Read(buffer, 0, buffer.Length)) > 0)
                    {
                        cancel.ThrowIfCancellationRequested();
                        output.Write(buffer, 0, length);
                        if (output.Position >= nextReport)
                        {
                            progress.Report(String.Format("FFmpeg 다운로드 중  ·  {0} MB", output.Position / 1024 / 1024));
                            nextReport = output.Position + 8 * 1024 * 1024;
                        }
                    }
                }
            }
            catch (WebException ex)
            {
                cancel.ThrowIfCancellationRequested();
                throw new IOException("FFmpeg 다운로드에 실패했습니다. 다시 시도하거나 FFmpeg 실행 파일을 선택하세요.", ex);
            }
        }
        using (var sha = SHA256.Create())
        using (FileStream file = File.OpenRead(zip))
        {
            string actual = BitConverter.ToString(sha.ComputeHash(file)).Replace("-", "").ToLowerInvariant();
            if (actual != FfmpegSha256)
                throw new InvalidDataException("다운로드한 FFmpeg가 배포본과 일치하지 않습니다. 다시 시도하거나 FFmpeg 실행 파일을 선택하세요.");
        }
        cancel.ThrowIfCancellationRequested();
        string ffmpeg = Path.Combine(temp, "ffmpeg.exe");
        using (ZipArchive archive = ZipFile.OpenRead(zip))
        {
            var entry = archive.Entries.Single(file => file.FullName.EndsWith("/bin/ffmpeg.exe", StringComparison.OrdinalIgnoreCase));
            entry.ExtractToFile(ffmpeg);
        }
        return ffmpeg;
    }

    private static void Render(string ffmpeg, string work, Cutscene scene, string output, CancellationToken cancel)
    {
        const string style = "FontName=NanumMyeongjo,FontSize=17,PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000," +
            "BackColour=&H80000000,BorderStyle=1,Outline=1.6,Shadow=0.8,Alignment=2,MarginV=14";
        string filter = (scene.World == "mm9" ? "" : "scale=640:480:flags=lanczos,") +
            "subtitles=subtitle.srt:fontsdir=fonts:charenc=UTF-8:force_style='" + style + "'";
        var start = new ProcessStartInfo(ffmpeg,
            "-nostdin -hide_banner -loglevel error -i " + Quote(scene.Original) + " -map 0:v:0 -map 0:a:0? -vf " + Quote(filter) +
            " -filter_threads 2 -c:v libtheora -q:v 7 -c:a copy " + Quote(output))
        {
            WorkingDirectory = work,
            CreateNoWindow = true,
            UseShellExecute = false,
            RedirectStandardError = true
        };
        using (Process process = Process.Start(start))
        using (cancel.Register(() =>
        {
            try { if (!process.HasExited) process.Kill(); }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
        }))
        {
            string error = process.StandardError.ReadToEnd();
            process.WaitForExit();
            cancel.ThrowIfCancellationRequested();
            if (process.ExitCode != 0 || !File.Exists(output) || new FileInfo(output).Length == 0)
                throw new IOException(scene.World + " " + scene.Stem +
                    " 컷신을 처리할 수 없습니다. libass와 libtheora가 포함된 FFmpeg가 필요합니다.\r\n" + error.Trim());
        }
    }

    private static void Commit(string root, string app, string profile, string language)
    {
        Directory.CreateDirectory(profile);
        string token = Guid.NewGuid().ToString("N");
        string staging = Path.Combine(profile, ".install-" + token);
        string target = Path.Combine(profile, "languages", "ko");
        string settings = Path.Combine(profile, "settings.ini");
        string shortcut = Path.Combine(root, ShortcutName);
        string newShortcut = Path.Combine(root, ".openyamm-ko-" + token + ".lnk");
        string backupDir = Path.Combine(profile, "patch-backups", token);
        string lockFile = Path.Combine(profile, ".install.lock");
        using (var installLock = new FileStream(lockFile, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None))
        {
            string backup = null;
            string installedLauncher = null;
            string launcherBackup = Path.Combine(backupDir, LauncherName);
            bool committed = false;
            bool createdSettings = false;
            try
            {
                CopyDirectory(language, staging);
                dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell", true));
                dynamic link = shell.CreateShortcut(newShortcut);
                if (root.Any(character => character > 127))
                {
                    string launcher = Path.Combine(profile, LauncherName);
                    if (InstallLauncher(launcher, launcherBackup))
                        installedLauncher = launcher;
                    link.TargetPath = launcher;
                }
                else
                {
                    link.TargetPath = Path.Combine(app, "openyamm.exe");
                    link.Arguments = "--asset-root " + Quote(app) + " --user-data " + Quote(profile);
                }
                link.WorkingDirectory = profile;
                link.Description = "OpenYAMM " + Version + " 한국어 검토판";
                link.Save();

                Directory.CreateDirectory(Path.GetDirectoryName(target));
                if (Directory.Exists(target))
                {
                    Directory.CreateDirectory(backupDir);
                    string previous = Path.Combine(backupDir, "ko");
                    Directory.Move(target, previous);
                    backup = previous;
                }
                Directory.Move(staging, target);
                committed = true;
                if (!File.Exists(settings))
                {
                    using (var file = new FileStream(settings, FileMode.CreateNew))
                    {
                        createdSettings = true;
                        byte[] initial = Encoding.UTF8.GetBytes("[gameplay]\r\nlanguage=ko\r\n\r\n[updates]\r\ncheck_for_updates=off\r\n");
                        file.Write(initial, 0, initial.Length);
                    }
                }
                if (File.Exists(shortcut))
                    File.Replace(newShortcut, shortcut, null);
                else
                    File.Move(newShortcut, shortcut);
            }
            catch
            {
                if (createdSettings)
                    File.Delete(settings);
                if (installedLauncher != null)
                {
                    if (File.Exists(launcherBackup))
                        File.Replace(launcherBackup, installedLauncher, null);
                    else
                        File.Delete(installedLauncher);
                }
                if (committed)
                    Directory.Move(target, staging);
                if (backup != null)
                    Directory.Move(backup, target);
                throw;
            }
            finally
            {
                if (File.Exists(newShortcut))
                    File.Delete(newShortcut);
                DeleteTemporaryDirectory(staging);
            }
        }
    }

    private static bool InstallLauncher(string path, string backup)
    {
        byte[] bytes;
        using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(LauncherName))
        using (var content = new MemoryStream())
        {
            stream.CopyTo(content);
            bytes = content.ToArray();
        }
        bool existing = File.Exists(path);
        if (existing && bytes.SequenceEqual(File.ReadAllBytes(path)))
            return false;
        string staged = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllBytes(staged, bytes);
            if (existing)
            {
                Directory.CreateDirectory(Path.GetDirectoryName(backup));
                File.Replace(staged, path, backup);
            }
            else
                File.Move(staged, path);
            return true;
        }
        finally
        {
            if (File.Exists(staged))
                File.Delete(staged);
        }
    }

    private static void CopyDirectory(string source, string target)
    {
        Directory.CreateDirectory(target);
        foreach (string file in Directory.GetFiles(source))
            File.Copy(file, Path.Combine(target, Path.GetFileName(file)));
        foreach (string subdirectory in Directory.GetDirectories(source))
            CopyDirectory(subdirectory, Path.Combine(target, Path.GetFileName(subdirectory)));
    }

    private static void DeleteTemporaryDirectory(string directory)
    {
        try { if (Directory.Exists(directory)) Directory.Delete(directory, true); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    private static string Quote(string argument)
    {
        return "\"" + argument + "\"";
    }
}
