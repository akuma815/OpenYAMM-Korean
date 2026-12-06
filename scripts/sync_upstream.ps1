<#
.SYNOPSIS
    Downloads latest OpenYAMM .pot templates from pjasicek/openyamm (branch or tag)
    and incrementally merges them into languages/ko/text/*.po without losing existing translations.
#>
[CmdletBinding()]
param(
    [string]$Ref = "main",
    [string]$WorkspaceRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"

$domains = @("engine", "mm6", "mm7", "mm8", "mm9", "xeen", "hesper")
$potDir = Join-Path $WorkspaceRoot "sources\upstream\templates"
New-Item -ItemType Directory -Force -Path $potDir | Out-Null

Write-Host "Downloading .pot templates from pjasicek/openyamm @ $Ref ..."
foreach ($dom in $domains) {
    $url = "https://raw.githubusercontent.com/pjasicek/openyamm/$Ref/assets_dev/languages/templates/$dom.pot"
    $dest = Join-Path $potDir "$dom.pot"
    & curl.exe -sSLf "$url" -o "$dest"
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Failed to download $dom.pot from $url (skipping)"
    }
}

$cs = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace OpenYammSync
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

    public static class SyncEngine
    {
        private static string Unquote(string line)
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
                        case '\\': sb.Append('\\'); break;
                        case '"': sb.Append('"'); break;
                        default: sb.Append('\\'); sb.Append(n); break;
                    }
                }
                else sb.Append(c);
            }
            return sb.ToString();
        }

        private static string Quote(string text)
        {
            if (text == null) text = "";
            var escaped = text.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\t", "\\t").Replace("\r", "\\r").Replace("\f", "\\f");
            var lines = escaped.Split('\n');
            var pieces = new List<string>();
            for (int i = 0; i < lines.Length - 1; i++) pieces.Add(lines[i] + "\\n");
            if (lines.Length > 0 && lines[lines.Length - 1].Length > 0) pieces.Add(lines[lines.Length - 1]);
            if (pieces.Count <= 1 && escaped.Length < 70)
                return "\"" + (pieces.Count == 1 ? pieces[0] : "") + "\"";
            var sb = new StringBuilder();
            sb.Append("\"\"\n");
            for (int i = 0; i < pieces.Count; i++) { if (i > 0) sb.Append('\n'); sb.Append('"').Append(pieces[i]).Append('"'); }
            return sb.ToString();
        }

        public static List<PoEntry> Parse(string path)
        {
            var entries = new List<PoEntry>();
            if (!File.Exists(path)) return entries;
            var lines = File.ReadAllLines(path, new UTF8Encoding(false));
            PoEntry cur = null; string field = null; int pIdx = 0; bool has = false;
            Action flush = () => { if (cur != null && has) entries.Add(cur); cur = null; field = null; pIdx = 0; has = false; };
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
                    else if (line.StartsWith("#,")) { foreach (var f in (line.Length > 2 ? line.Substring(2) : "").Split(',')) { var ft = f.Trim(); if (ft.Length > 0 && !cur.Flags.Contains(ft)) cur.Flags.Add(ft); } }
                    else if (!line.StartsWith("#|")) cur.TranslatorComments.Add(line.Length > 1 ? line.Substring(1).TrimStart() : "");
                    continue;
                }
                if (cur == null) cur = new PoEntry();
                if (line.StartsWith("msgctxt ")) { field = "msgctxt"; cur.Context = Unquote(line.Substring(8)); has = true; }
                else if (line.StartsWith("msgid_plural ")) { field = "msgid_plural"; cur.MsgIdPlural = Unquote(line.Substring(13)); has = true; }
                else if (line.StartsWith("msgid ")) { field = "msgid"; cur.MsgId = Unquote(line.Substring(6)); has = true; }
                else if (line.StartsWith("msgstr["))
                {
                    int close = line.IndexOf(']');
                    if (close > 7 && int.TryParse(line.Substring(7, close - 7), out pIdx))
                    {
                        field = "msgstr_plural";
                        while (cur.MsgStr.Count <= pIdx) cur.MsgStr.Add("");
                        cur.MsgStr[pIdx] = Unquote(line.Substring(close + 1));
                        has = true;
                    }
                }
                else if (line.StartsWith("msgstr ")) { field = "msgstr"; cur.MsgStr = new List<string> { Unquote(line.Substring(7)) }; has = true; }
                else if (line.StartsWith("\"") && field != null)
                {
                    var part = Unquote(line);
                    if (field == "msgctxt") cur.Context += part;
                    else if (field == "msgid") cur.MsgId += part;
                    else if (field == "msgid_plural") cur.MsgIdPlural += part;
                    else if (field == "msgstr") cur.MsgStr[0] += part;
                    else if (field == "msgstr_plural") cur.MsgStr[pIdx] += part;
                }
            }
            flush();
            return entries;
        }

        public static string Merge(string potPath, string poPath)
        {
            var pot = Parse(potPath);
            var existing = Parse(poPath);

            var byKey = new Dictionary<string, PoEntry>(StringComparer.Ordinal);
            var byMsgId = new Dictionary<string, PoEntry>(StringComparer.Ordinal);
            foreach (var e in existing)
            {
                if (e.IsHeader || e.IsObsolete || !e.IsTranslated) continue;
                string k = e.Context + "\u0004" + e.MsgId;
                if (!byKey.ContainsKey(k)) byKey[k] = e;
                if (!byMsgId.ContainsKey(e.MsgId)) byMsgId[e.MsgId] = e;
            }

            string header =
                "Project-Id-Version: OpenYAMM\n" +
                "Language: ko\n" +
                "MIME-Version: 1.0\n" +
                "Content-Type: text/plain; charset=UTF-8\n" +
                "Content-Transfer-Encoding: 8bit\n" +
                "Plural-Forms: nplurals=1; plural=0;\n";

            var sb = new StringBuilder(1024 * 64);
            sb.Append("msgid \"\"\nmsgstr ").Append(Quote(header)).Append("\n");

            int total = 0, kept = 0, added = 0;
            foreach (var e in pot)
            {
                if (e.IsHeader || e.IsObsolete) continue;
                total++;
                string k = e.Context + "\u0004" + e.MsgId;
                PoEntry old = null;
                if (byKey.TryGetValue(k, out old) || (string.IsNullOrEmpty(e.Context) && byMsgId.TryGetValue(e.MsgId, out old)))
                {
                    e.MsgStr = new List<string> { old.MsgStr[0] };
                    e.TranslatorComments = new List<string>(old.TranslatorComments);
                    kept++;
                }
                else
                {
                    e.MsgStr = new List<string> { "" };
                    added++;
                }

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
                    sb.Append("msgstr[0] ").Append(Quote(e.MsgStr[0])).Append('\n');
                }
                else
                {
                    sb.Append("msgstr ").Append(Quote(e.MsgStr[0])).Append('\n');
                }
            }

            File.WriteAllText(poPath, sb.ToString(), new UTF8Encoding(false));
            int removed = Math.Max(0, byKey.Count - kept);
            return string.Format("total={0,5} kept={1,5} new_untranslated={2,4} dropped={3,4}", total, kept, added, removed);
        }
    }
}
'@

Add-Type -TypeDefinition $cs -Language CSharp

foreach ($dom in $domains) {
    $potPath = Join-Path $potDir "$dom.pot"
    $poPath = Join-Path $WorkspaceRoot "languages\ko\text\$dom.po"
    if (-not (Test-Path $potPath)) { continue }
    $summary = [OpenYammSync.SyncEngine]::Merge($potPath, $poPath)
    Write-Host ("{0,-8} {1}" -f $dom, $summary)
}

& (Join-Path $PSScriptRoot "po_tools.ps1") -Action charset -WorkspaceRoot $WorkspaceRoot
& (Join-Path $PSScriptRoot "po_tools.ps1") -Action stats -WorkspaceRoot $WorkspaceRoot
