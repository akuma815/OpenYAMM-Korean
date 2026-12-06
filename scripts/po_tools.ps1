<#
.SYNOPSIS
    Helper tool to export untranslated entries from languages/ko/text/<domain>.po,
    apply translated JSON batches with strict token validation, rebuild korean.charset.txt,
    and optionally sync to E:\OpenYAMM\languages\ko.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet("export", "export-review", "apply", "charset", "deploy", "stats")]
    [string]$Action,

    [string]$Domain = "engine",
    [string]$AreaRegex = "",
    [string]$File = "",
    [int]$BatchSize = 250,
    [string]$WorkspaceRoot = (Split-Path -Parent $PSScriptRoot),
    [string]$DeployTarget = "E:\OpenYAMM\languages\ko"
)

$ErrorActionPreference = "Stop"

$cs = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace OpenYammPoTools
{
    public class PoEntry
    {
        public string Context = "";
        public string MsgId = "";
        public string MsgIdPlural = null;
        public List<string> MsgStr = new List<string> { "" };
        public List<string> TranslatorComments = new List<string>();
        public List<string> ExtractedComments = new List<string>();
        public List<string> References = new List<string>();
        public List<string> Flags = new List<string>();
        public bool IsObsolete = false;

        public bool IsHeader { get { return string.IsNullOrEmpty(Context) && string.IsNullOrEmpty(MsgId) && MsgIdPlural == null; } }
        public bool IsTranslated { get { return !Flags.Contains("fuzzy") && MsgStr.Any(s => !string.IsNullOrEmpty(s)); } }
    }

    public static class PoCodec
    {
        private static readonly Regex TokenRegex = new Regex(
            @"\{[A-Za-z_][^{}\n]{0,62}\}|%%|%[-+#0]*\d*(?:\.\d+)?(?:hh|h|ll|l|z)?[diouxXfFeEgGsc]|%\d\d|\f\d{5}",
            RegexOptions.Compiled);
        private static readonly Regex StoryRegex = new Regex(@"^%\d\d$", RegexOptions.Compiled);

        public static string Unquote(string line)
        {
            line = line.Trim();
            if (line.Length < 2 || line[0] != '"' || line[line.Length - 1] != '"') return "";
            var sb = new StringBuilder(line.Length);
            for (int i = 1; i < line.Length - 1; i++)
            {
                char c = line[i];
                if (c == '\\' && i + 1 < line.Length - 1)
                {
                    char n = line[++i];
                    switch (n)
                    {
                        case 'n': sb.Append('\n'); break;
                        case 't': sb.Append('\t'); break;
                        case 'r': sb.Append('\r'); break;
                        case 'f': sb.Append('\f'); break;
                        case 'v': sb.Append('\v'); break;
                        case 'a': sb.Append('\a'); break;
                        case 'b': sb.Append('\b'); break;
                        case '\\': sb.Append('\\'); break;
                        case '"': sb.Append('"'); break;
                        case '\'': sb.Append('\''); break;
                        default: sb.Append('\\'); sb.Append(n); break;
                    }
                }
                else sb.Append(c);
            }
            return sb.ToString();
        }

        public static string Quote(string text)
        {
            if (text == null) text = "";
            var escaped = text
                .Replace("\\", "\\\\")
                .Replace("\"", "\\\"")
                .Replace("\t", "\\t")
                .Replace("\r", "\\r")
                .Replace("\f", "\\f");
            var lines = escaped.Split('\n');
            var pieces = new List<string>();
            for (int i = 0; i < lines.Length - 1; i++) pieces.Add(lines[i] + "\\n");
            if (lines.Length > 0 && lines[lines.Length - 1].Length > 0) pieces.Add(lines[lines.Length - 1]);

            if (pieces.Count <= 1 && escaped.Length < 70)
                return "\"" + (pieces.Count == 1 ? pieces[0] : "") + "\"";

            var sb = new StringBuilder();
            sb.Append("\"\"\n");
            for (int i = 0; i < pieces.Count; i++)
            {
                if (i > 0) sb.Append('\n');
                sb.Append('"').Append(pieces[i]).Append('"');
            }
            return sb.ToString();
        }

        public static List<PoEntry> ParseFile(string path)
        {
            var entries = new List<PoEntry>();
            var lines = File.ReadAllLines(path, new UTF8Encoding(false));
            PoEntry cur = null;
            string field = null;
            int pluralIdx = 0;
            bool hasContent = false;

            Action flush = () =>
            {
                if (cur != null && hasContent) entries.Add(cur);
                cur = null; field = null; pluralIdx = 0; hasContent = false;
            };

            foreach (var raw in lines)
            {
                var line = raw.TrimEnd('\r');
                if (string.IsNullOrWhiteSpace(line)) { flush(); continue; }
                if (line.StartsWith("#~")) { if (cur == null) cur = new PoEntry(); cur.IsObsolete = true; continue; }
                if (line.StartsWith("#"))
                {
                    if (cur == null) cur = new PoEntry();
                    if (line.StartsWith("#.")) cur.ExtractedComments.Add(line.Length > 2 ? line.Substring(2).TrimStart() : "");
                    else if (line.StartsWith("#:")) cur.References.Add(line.Length > 2 ? line.Substring(2).TrimStart() : "");
                    else if (line.StartsWith("#,"))
                    {
                        var fstr = line.Length > 2 ? line.Substring(2) : "";
                        foreach (var f in fstr.Split(',')) { var ft = f.Trim(); if (ft.Length > 0 && !cur.Flags.Contains(ft)) cur.Flags.Add(ft); }
                    }
                    else if (line.StartsWith("#|")) { }
                    else cur.TranslatorComments.Add(line.Length > 1 ? line.Substring(1).TrimStart() : "");
                    continue;
                }
                if (cur == null) cur = new PoEntry();

                if (line.StartsWith("msgctxt ")) { field = "msgctxt"; cur.Context = Unquote(line.Substring(8)); hasContent = true; }
                else if (line.StartsWith("msgid_plural ")) { field = "msgid_plural"; cur.MsgIdPlural = Unquote(line.Substring(13)); hasContent = true; }
                else if (line.StartsWith("msgid ")) { field = "msgid"; cur.MsgId = Unquote(line.Substring(6)); hasContent = true; }
                else if (line.StartsWith("msgstr["))
                {
                    int close = line.IndexOf(']');
                    if (close > 7 && int.TryParse(line.Substring(7, close - 7), out pluralIdx))
                    {
                        field = "msgstr_plural";
                        while (cur.MsgStr.Count <= pluralIdx) cur.MsgStr.Add("");
                        cur.MsgStr[pluralIdx] = Unquote(line.Substring(close + 1));
                        hasContent = true;
                    }
                }
                else if (line.StartsWith("msgstr ")) { field = "msgstr"; cur.MsgStr = new List<string> { Unquote(line.Substring(7)) }; hasContent = true; }
                else if (line.StartsWith("\"") && field != null)
                {
                    var part = Unquote(line);
                    switch (field)
                    {
                        case "msgctxt": cur.Context += part; break;
                        case "msgid": cur.MsgId += part; break;
                        case "msgid_plural": cur.MsgIdPlural += part; break;
                        case "msgstr": cur.MsgStr[0] += part; break;
                        case "msgstr_plural": cur.MsgStr[pluralIdx] += part; break;
                    }
                }
            }
            flush();
            return entries;
        }

        public static void WritePoFile(string path, List<PoEntry> entries)
        {
            var header = entries.FirstOrDefault(e => e.IsHeader);
            string headerStr = header != null && header.MsgStr.Count > 0 ? header.MsgStr[0] :
                "Project-Id-Version: OpenYAMM\nLanguage: ko\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nContent-Transfer-Encoding: 8bit\nPlural-Forms: nplurals=1; plural=0;\n";

            var sb = new StringBuilder(1024 * 64);
            sb.Append("msgid \"\"\n");
            sb.Append("msgstr ").Append(Quote(headerStr)).Append("\n");

            foreach (var e in entries)
            {
                if (e.IsHeader || e.IsObsolete) continue;
                sb.Append('\n');
                foreach (var c in e.TranslatorComments) sb.Append("# ").Append(c).Append('\n');
                foreach (var c in e.ExtractedComments) sb.Append("#. ").Append(c).Append('\n');
                foreach (var r in e.References) sb.Append("#: ").Append(r).Append('\n');
                if (e.Flags.Count > 0) sb.Append("#, ").Append(string.Join(", ", e.Flags)).Append('\n');
                if (!string.IsNullOrEmpty(e.Context)) sb.Append("msgctxt ").Append(Quote(e.Context)).Append('\n');
                sb.Append("msgid ").Append(Quote(e.MsgId)).Append('\n');
                if (e.MsgIdPlural != null)
                {
                    sb.Append("msgid_plural ").Append(Quote(e.MsgIdPlural)).Append('\n');
                    string s0 = (e.MsgStr != null && e.MsgStr.Count > 0) ? e.MsgStr[0] : "";
                    sb.Append("msgstr[0] ").Append(Quote(s0)).Append('\n');
                }
                else
                {
                    string s0 = (e.MsgStr != null && e.MsgStr.Count > 0) ? e.MsgStr[0] : "";
                    sb.Append("msgstr ").Append(Quote(s0)).Append('\n');
                }
            }
            File.WriteAllText(path, sb.ToString(), new UTF8Encoding(false));
        }

        public static string TokenMismatch(string english, string translation)
        {
            var wPh = new List<string>(); var wPf = new List<string>(); var wSt = new List<string>(); var wCo = new List<string>();
            var hPh = new List<string>(); var hPf = new List<string>(); var hSt = new List<string>(); var hCo = new List<string>();
            ExtractTokens(english, wPh, wPf, wSt, wCo);
            ExtractTokens(translation, hPh, hPf, hSt, hCo);
            var probs = new List<string>();
            if (!wPh.SequenceEqual(hPh)) probs.Add("placeholders [" + string.Join(" ", wPh) + "] != [" + string.Join(" ", hPh) + "]");
            if (!wPf.SequenceEqual(hPf)) probs.Add("printf [" + string.Join(" ", wPf) + "] != [" + string.Join(" ", hPf) + "]");
            if (!wSt.SequenceEqual(hSt)) probs.Add("story [" + string.Join(" ", wSt) + "] != [" + string.Join(" ", hSt) + "]");
            if (!wCo.SequenceEqual(hCo)) probs.Add("color [" + string.Join(" ", wCo) + "] != [" + string.Join(" ", hCo) + "]");
            return string.Join("; ", probs);
        }

        private static void ExtractTokens(string text, List<string> ph, List<string> pf, List<string> st, List<string> co)
        {
            foreach (Match m in TokenRegex.Matches(text))
            {
                string t = m.Value;
                if (t.StartsWith("{")) ph.Add(t);
                else if (t.StartsWith("\f")) co.Add(t);
                else if (StoryRegex.IsMatch(t)) st.Add(t);
                else pf.Add(t);
            }
            ph.Sort(StringComparer.Ordinal); st.Sort(StringComparer.Ordinal); co.Sort(StringComparer.Ordinal);
        }
    }

    public static class Operations
    {
        public static int ExportForReview(string poPath, string areaRegex, string outPrefix, int batchSize)
        {
            var entries = PoCodec.ParseFile(poPath);
            Regex rx = string.IsNullOrEmpty(areaRegex) ? null : new Regex(areaRegex, RegexOptions.IgnoreCase);
            var items = new List<Dictionary<string, object>>();

            for (int idx = 0; idx < entries.Count; idx++)
            {
                var e = entries[idx];
                if (e.IsHeader || e.IsObsolete) continue;
                string allRefs = string.Join(" ", e.References);
                if (rx != null && !rx.IsMatch(allRefs)) continue;

                var d = new Dictionary<string, object>();
                d["idx"] = idx;
                if (!string.IsNullOrEmpty(e.Context)) d["ctx"] = e.Context;
                d["en"] = e.MsgId;
                if (e.MsgIdPlural != null) d["en_plural"] = e.MsgIdPlural;
                d["ko_old"] = (e.MsgStr != null && e.MsgStr.Count > 0) ? e.MsgStr[0] : "";
                if (e.References.Count > 0) d["ref"] = e.References[0].Split(' ')[0];
                items.Add(d);
            }

            var jss = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            int batchNum = 0;
            for (int i = 0; i < items.Count; i += batchSize)
            {
                batchNum++;
                var slice = items.GetRange(i, Math.Min(batchSize, items.Count - i));
                string outPath = string.Format("{0}_batch{1:D2}.json", outPrefix, batchNum);
                Directory.CreateDirectory(Path.GetDirectoryName(outPath));
                File.WriteAllText(outPath, jss.Serialize(slice), new UTF8Encoding(false));
            }
            return items.Count;
        }

        public static int ExportUntranslated(string poPath, string areaRegex, string outPrefix, int batchSize)
        {
            var entries = PoCodec.ParseFile(poPath);
            Regex rx = string.IsNullOrEmpty(areaRegex) ? null : new Regex(areaRegex, RegexOptions.IgnoreCase);
            var items = new List<Dictionary<string, object>>();

            for (int idx = 0; idx < entries.Count; idx++)
            {
                var e = entries[idx];
                if (e.IsHeader || e.IsObsolete || e.IsTranslated) continue;
                string firstRef = e.References.Count > 0 ? e.References[0] : "";
                if (rx != null && !rx.IsMatch(firstRef)) continue;

                var d = new Dictionary<string, object>();
                d["idx"] = idx;
                if (!string.IsNullOrEmpty(e.Context)) d["ctx"] = e.Context;
                d["en"] = e.MsgId;
                if (e.MsgIdPlural != null) d["en_plural"] = e.MsgIdPlural;
                if (firstRef.Length > 0) d["ref"] = firstRef.Split(' ')[0];
                items.Add(d);
            }

            var jss = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            int batchNum = 0;
            for (int i = 0; i < items.Count; i += batchSize)
            {
                batchNum++;
                var slice = items.GetRange(i, Math.Min(batchSize, items.Count - i));
                string outPath = string.Format("{0}_batch{1:D2}.json", outPrefix, batchNum);
                Directory.CreateDirectory(Path.GetDirectoryName(outPath));
                File.WriteAllText(outPath, jss.Serialize(slice), new UTF8Encoding(false));
            }
            return items.Count;
        }

        public static string ApplyTranslations(string poPath, string jsonPath)
        {
            var entries = PoCodec.ParseFile(poPath);
            var jss = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            var raw = File.ReadAllText(jsonPath, new UTF8Encoding(false));
            var list = jss.Deserialize<List<Dictionary<string, object>>>(raw);

            int applied = 0, skipped = 0, errors = 0;
            var errMsgs = new List<string>();

            foreach (var item in list)
            {
                int idx = Convert.ToInt32(item["idx"]);
                string ko = item.ContainsKey("ko") && item["ko"] != null ? item["ko"].ToString() : "";
                if (string.IsNullOrEmpty(ko)) { skipped++; continue; }
                if (idx < 0 || idx >= entries.Count) { errors++; errMsgs.Add("Invalid idx " + idx); continue; }

                var e = entries[idx];
                string checkEn = e.MsgIdPlural ?? e.MsgId;
                string mm = PoCodec.TokenMismatch(checkEn, ko);
                if (!string.IsNullOrEmpty(mm))
                {
                    errors++;
                    errMsgs.Add(string.Format("idx={0} ({1}): {2}", idx, checkEn.Replace("\n", "\\n"), mm));
                    continue;
                }
                e.MsgStr = new List<string> { ko };
                e.Flags.Remove("fuzzy");
                applied++;
            }

            PoCodec.WritePoFile(poPath, entries);
            var sb = new StringBuilder();
            sb.AppendFormat("Applied={0}, Skipped={1}, Errors={2}", applied, skipped, errors);
            if (errMsgs.Count > 0)
            {
                sb.AppendLine();
                foreach (var m in errMsgs.Take(20)) sb.AppendLine("  ERR: " + m);
            }
            return sb.ToString();
        }

        public static int RebuildCharset(string textDir, string charsetPath)
        {
            var used = new HashSet<char>();
            for (int cp = 0x20; cp < 0x7f; cp++) used.Add((char)cp);
            for (int cp = 0xa0; cp < 0x180; cp++) used.Add((char)cp); // Latin-1 & Latin Extended-A
            for (int cp = 0x400; cp < 0x460; cp++) used.Add((char)cp); // Basic Cyrillic
            foreach (char ch in "\uD55C\uAD6D\uC5B4\u7B80\u4F53\u4E2D\u6587") used.Add(ch);
            foreach (var f in Directory.GetFiles(textDir, "*.po"))
            {
                foreach (var e in PoCodec.ParseFile(f))
                {
                    if (e.IsHeader || e.IsObsolete || !e.IsTranslated) continue;
                    foreach (var s in e.MsgStr)
                        foreach (char ch in s)
                            if (!char.IsControl(ch)) used.Add(ch);
                }
            }
            var sorted = used.OrderBy(c => (int)c).ToArray();
            File.WriteAllText(charsetPath, new string(sorted), new UTF8Encoding(false));
            return sorted.Length;
        }
    }
}
'@

Add-Type -TypeDefinition $cs -Language CSharp -ReferencedAssemblies System.Web.Extensions

$textDir = Join-Path $WorkspaceRoot "languages\ko\text"
$poPath = Join-Path $textDir "$Domain.po"
$charsetPath = Join-Path $WorkspaceRoot "languages\ko\engine\fonts\truetype\korean.charset.txt"

switch ($Action) {
    "export" {
        $count = [OpenYammPoTools.Operations]::ExportUntranslated($poPath, $AreaRegex, $File, $BatchSize)
        Write-Host "Exported $count untranslated entries from $Domain.po (filter='$AreaRegex') to ${File}_batch*.json"
    }
    "export-review" {
        $count = [OpenYammPoTools.Operations]::ExportForReview($poPath, $AreaRegex, $File, $BatchSize)
        Write-Host "Exported $count entries for review from $Domain.po (filter='$AreaRegex') to ${File}_batch*.json"
    }
    "apply" {
        $files = Get-ChildItem $File | Sort-Object Name
        foreach ($f in $files) {
            $res = [OpenYammPoTools.Operations]::ApplyTranslations($poPath, $f.FullName)
            Write-Host "$($f.Name): $res"
        }
    }
    "charset" {
        $n = [OpenYammPoTools.Operations]::RebuildCharset($textDir, $charsetPath)
        Write-Host "Rebuilt korean.charset.txt: $n characters"
    }
    "deploy" {
        $src = Join-Path $WorkspaceRoot "languages\ko"
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DeployTarget) | Out-Null
        if (Test-Path $DeployTarget) { Remove-Item $DeployTarget -Recurse -Force }
        Copy-Item -Path $src -Destination $DeployTarget -Recurse -Force
        Write-Host "Deployed languages/ko -> $DeployTarget"
    }
    "stats" {
        foreach ($dom in @("engine","mm6","mm7","mm8","mm9","xeen","hesper")) {
            $p = Join-Path $textDir "$dom.po"
            if (-not (Test-Path $p)) { continue }
            $entries = [OpenYammPoTools.PoCodec]::ParseFile($p) | Where-Object { -not $_.IsHeader -and -not $_.IsObsolete }
            $tot = @($entries).Count
            $tr = @($entries | Where-Object { $_.IsTranslated }).Count
            $pct = if ($tot -gt 0) { [math]::Round(100.0 * $tr / $tot, 1) } else { 0 }
            Write-Host ("{0,-8} {1,6} / {2,6} ({3,5}%)  remaining={4,5}" -f $dom, $tr, $tot, $pct, ($tot - $tr))
        }
    }
}
