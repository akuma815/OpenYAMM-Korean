<#
.SYNOPSIS
    Migrates legacy MightAndMagic678-OpenYAMM-KR translations into OpenYAMM's official
    assets_dev/languages/ko/ gettext (.po) structure and generates coverage/conflict reports.
#>
[CmdletBinding()]
param(
    [string]$WorkspaceRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"

$csharpCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace OpenYammKrMigrator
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

        public bool IsHeader
        {
            get { return string.IsNullOrEmpty(Context) && string.IsNullOrEmpty(MsgId) && MsgIdPlural == null; }
        }

        public bool IsTranslated
        {
            get { return !Flags.Contains("fuzzy") && MsgStr.Any(s => !string.IsNullOrEmpty(s)); }
        }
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
            if (line.Length < 2 || line[0] != '"' || line[line.Length - 1] != '"')
                return "";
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
                else
                {
                    sb.Append(c);
                }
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
            for (int i = 0; i < lines.Length - 1; i++)
                pieces.Add(lines[i] + "\\n");
            if (lines.Length > 0 && lines[lines.Length - 1].Length > 0)
                pieces.Add(lines[lines.Length - 1]);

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
                if (cur != null && hasContent)
                {
                    entries.Add(cur);
                }
                cur = null;
                field = null;
                pluralIdx = 0;
                hasContent = false;
            };

            foreach (var raw in lines)
            {
                var line = raw.TrimEnd('\r');
                if (string.IsNullOrWhiteSpace(line))
                {
                    flush();
                    continue;
                }
                if (line.StartsWith("#~"))
                {
                    if (cur == null) cur = new PoEntry();
                    cur.IsObsolete = true;
                    continue;
                }
                if (line.StartsWith("#"))
                {
                    if (cur == null) cur = new PoEntry();
                    if (line.StartsWith("#.")) cur.ExtractedComments.Add(line.Length > 2 ? line.Substring(2).TrimStart() : "");
                    else if (line.StartsWith("#:")) cur.References.Add(line.Length > 2 ? line.Substring(2).TrimStart() : "");
                    else if (line.StartsWith("#,"))
                    {
                        var fstr = line.Length > 2 ? line.Substring(2) : "";
                        foreach (var f in fstr.Split(','))
                        {
                            var ft = f.Trim();
                            if (ft.Length > 0 && !cur.Flags.Contains(ft)) cur.Flags.Add(ft);
                        }
                    }
                    else if (line.StartsWith("#|")) { /* previous msgid */ }
                    else cur.TranslatorComments.Add(line.Length > 1 ? line.Substring(1).TrimStart() : "");
                    continue;
                }

                if (cur == null) cur = new PoEntry();

                if (line.StartsWith("msgctxt "))
                {
                    field = "msgctxt";
                    cur.Context = Unquote(line.Substring(8));
                    hasContent = true;
                }
                else if (line.StartsWith("msgid_plural "))
                {
                    field = "msgid_plural";
                    cur.MsgIdPlural = Unquote(line.Substring(13));
                    hasContent = true;
                }
                else if (line.StartsWith("msgid "))
                {
                    field = "msgid";
                    cur.MsgId = Unquote(line.Substring(6));
                    hasContent = true;
                }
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
                else if (line.StartsWith("msgstr "))
                {
                    field = "msgstr";
                    cur.MsgStr = new List<string> { Unquote(line.Substring(7)) };
                    hasContent = true;
                }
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

        public static void WritePoFile(string path, string headerStr, List<PoEntry> entries)
        {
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
                if (!string.IsNullOrEmpty(e.Context))
                    sb.Append("msgctxt ").Append(Quote(e.Context)).Append('\n');
                sb.Append("msgid ").Append(Quote(e.MsgId)).Append('\n');
                if (e.MsgIdPlural != null)
                {
                    sb.Append("msgid_plural ").Append(Quote(e.MsgIdPlural)).Append('\n');
                    // Korean: nplurals=1; plural=0;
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
            ph.Sort(StringComparer.Ordinal);
            st.Sort(StringComparer.Ordinal);
            co.Sort(StringComparer.Ordinal);
        }
    }

    public class DomainStats
    {
        public string Domain;
        public int Total;
        public int MatchedExact;
        public int MatchedTrimmed;
        public int Untranslated;
        public int RejectedToken;
        public int ConflictCount;
        public Dictionary<string, int> UntranslatedByArea = new Dictionary<string, int>(StringComparer.Ordinal);
    }

    public static class Migrator
    {
        private static string GetLegacyWorld(string ctx)
        {
            if (string.IsNullOrEmpty(ctx)) return "";
            if (ctx.StartsWith("mm6:", StringComparison.OrdinalIgnoreCase) || ctx.Contains("/mm6/")) return "mm6";
            if (ctx.StartsWith("mm7:", StringComparison.OrdinalIgnoreCase) || ctx.Contains("/mm7/")) return "mm7";
            if (ctx.StartsWith("mm8:", StringComparison.OrdinalIgnoreCase) || ctx.Contains("/mm8/")) return "mm8";
            if (ctx.StartsWith("mmmerge:", StringComparison.OrdinalIgnoreCase)) return "mmmerge";
            return "";
        }

        private static string ClassifyArea(List<string> refs)
        {
            if (refs == null || refs.Count == 0) return "other";
            var r = refs[0].Split(' ')[0].Replace('\\', '/');
            if (r.StartsWith("game/") || r.StartsWith("engine/")) return "C++ (game/engine)";
            if (r.Contains("/ui/") || r.Contains("settings")) return "UI & Settings YAML";
            if (r.Contains("rulesets/") || r.Contains("_maw") || r.Contains("maw/")) return "Rulesets (MAW/MMMerge)";
            if (r.Contains("data_tables/")) return "Data Tables";
            if (r.Contains("/events/") || r.EndsWith(".lua") || r.Contains(".lua:")) return "Lua Events";
            if (r.Contains("/dialogue/") || r.Contains(".rude")) return "MM9 RUDE Dialogue";
            if (r.Contains("/journal/")) return "Journal";
            if (r.Contains("world.yml") || r.Contains("cinematic") || r.Contains("web_of_worlds")) return "World Presentation";
            return "Other (" + (r.Length > 30 ? r.Substring(0, 30) : r) + ")";
        }

        private static string PickBest(Dictionary<string, int> counts, string english, out string rejectReason, out List<string> allCandidates)
        {
            rejectReason = null;
            allCandidates = new List<string>();
            var valid = new List<KeyValuePair<string, int>>();
            foreach (var kv in counts.OrderByDescending(x => x.Value).ThenBy(x => x.Key, StringComparer.Ordinal))
            {
                allCandidates.Add(kv.Key + " (" + kv.Value + ")");
                var mm = PoCodec.TokenMismatch(english, kv.Key);
                if (string.IsNullOrEmpty(mm))
                    valid.Add(kv);
                else if (rejectReason == null)
                    rejectReason = mm;
            }
            if (valid.Count > 0)
            {
                rejectReason = null;
                return valid[0].Key;
            }
            return null;
        }

        public static List<DomainStats> Run(string workspaceRoot)
        {
            string legacyPoPath = Path.Combine(workspaceRoot, "sources", "kr-legacy", "translations", "ko.po");
            string templatesDir = Path.Combine(workspaceRoot, "sources", "upstream", "templates");
            string outTextDir = Path.Combine(workspaceRoot, "languages", "ko", "text");
            string reportsDir = Path.Combine(workspaceRoot, "reports");
            string charsetPath = Path.Combine(workspaceRoot, "languages", "ko", "engine", "fonts", "truetype", "korean.charset.txt");

            Directory.CreateDirectory(outTextDir);
            Directory.CreateDirectory(reportsDir);
            Directory.CreateDirectory(Path.GetDirectoryName(charsetPath));

            // 1. Load legacy ko.po
            var legacyEntries = PoCodec.ParseFile(legacyPoPath);
            var byWorld = new Dictionary<string, Dictionary<string, Dictionary<string, int>>>(StringComparer.Ordinal);
            var byGlobal = new Dictionary<string, Dictionary<string, int>>(StringComparer.Ordinal);
            var byTrimmed = new Dictionary<string, Dictionary<string, int>>(StringComparer.Ordinal);

            Action<Dictionary<string, Dictionary<string, int>>, string, string> addMap = (dict, k, v) =>
            {
                Dictionary<string, int> inner;
                if (!dict.TryGetValue(k, out inner)) { inner = new Dictionary<string, int>(StringComparer.Ordinal); dict[k] = inner; }
                int c;
                inner.TryGetValue(v, out c);
                inner[v] = c + 1;
            };

            foreach (var e in legacyEntries)
            {
                if (e.IsHeader || e.IsObsolete || !e.IsTranslated) continue;
                string tr = e.MsgStr[0];
                if (string.IsNullOrEmpty(tr)) continue;
                addMap(byGlobal, e.MsgId, tr);
                string trimmed = e.MsgId.Trim();
                if (trimmed.Length > 0) addMap(byTrimmed, trimmed, tr.Trim());

                string w = GetLegacyWorld(e.Context);
                if (!string.IsNullOrEmpty(w))
                {
                    Dictionary<string, Dictionary<string, int>> wm;
                    if (!byWorld.TryGetValue(w, out wm)) { wm = new Dictionary<string, Dictionary<string, int>>(StringComparer.Ordinal); byWorld[w] = wm; }
                    addMap(wm, e.MsgId, tr);
                }
            }

            // 2. Process all 7 upstream .pot templates
            string[] domains = new[] { "engine", "mm6", "mm7", "mm8", "mm9", "xeen", "hesper" };
            var allStats = new List<DomainStats>();
            var conflicts = new List<string> { "domain\tcontext\tmsgid\tchosen\tcandidates" };
            var rejected = new List<string> { "domain\tcontext\tmsgid\tlegacy_candidate\treason" };
            var usedChars = new HashSet<char>();

            // Seed printable ASCII + Latin-1 (matches l10n.py --charset baseline)
            for (int cp = 0x20; cp < 0x7f; cp++) usedChars.Add((char)cp);

            string poHeader =
                "Project-Id-Version: OpenYAMM\n" +
                "Language: ko\n" +
                "MIME-Version: 1.0\n" +
                "Content-Type: text/plain; charset=UTF-8\n" +
                "Content-Transfer-Encoding: 8bit\n" +
                "Plural-Forms: nplurals=1; plural=0;\n";

            foreach (var dom in domains)
            {
                string potPath = Path.Combine(templatesDir, dom + ".pot");
                if (!File.Exists(potPath)) continue;

                var potEntries = PoCodec.ParseFile(potPath);
                var stats = new DomainStats { Domain = dom };
                var outEntries = new List<PoEntry>();

                foreach (var e in potEntries)
                {
                    if (e.IsHeader || e.IsObsolete) continue;
                    stats.Total++;

                    string checkEnglish = e.MsgIdPlural ?? e.MsgId;
                    string matched = null;
                    bool isTrimmedMatch = false;
                    string rejReason = null;
                    List<string> cands = null;

                    // Priority 1: same-world exact match
                    Dictionary<string, Dictionary<string, int>> wm;
                    Dictionary<string, int> counts;
                    if (byWorld.TryGetValue(dom, out wm) && wm.TryGetValue(e.MsgId, out counts))
                    {
                        matched = PickBest(counts, checkEnglish, out rejReason, out cands);
                    }
                    // Priority 2: global exact match (msgid, or msgid_plural for plurals)
                    if (matched == null && byGlobal.TryGetValue(e.MsgId, out counts))
                    {
                        matched = PickBest(counts, checkEnglish, out rejReason, out cands);
                    }
                    if (matched == null && e.MsgIdPlural != null && byGlobal.TryGetValue(e.MsgIdPlural, out counts))
                    {
                        matched = PickBest(counts, checkEnglish, out rejReason, out cands);
                    }
                    // Priority 3: trimmed exact match
                    if (matched == null && rejReason == null)
                    {
                        string tKey = e.MsgId.Trim();
                        if (tKey.Length > 0 && byTrimmed.TryGetValue(tKey, out counts))
                        {
                            string cand = PickBest(counts, checkEnglish, out rejReason, out cands);
                            if (cand != null)
                            {
                                matched = cand;
                                isTrimmedMatch = true;
                            }
                        }
                    }

                    var outE = new PoEntry
                    {
                        Context = e.Context,
                        MsgId = e.MsgId,
                        MsgIdPlural = e.MsgIdPlural,
                        ExtractedComments = new List<string>(e.ExtractedComments),
                        References = new List<string>(e.References),
                        Flags = new List<string>(e.Flags),
                        MsgStr = new List<string> { matched ?? "" }
                    };

                    if (matched != null)
                    {
                        if (isTrimmedMatch) stats.MatchedTrimmed++;
                        else stats.MatchedExact++;

                        foreach (char ch in matched)
                        {
                            if (!char.IsControl(ch)) usedChars.Add(ch);
                        }

                        if (cands != null && cands.Count > 1)
                        {
                            stats.ConflictCount++;
                            conflicts.Add(string.Format("{0}\t{1}\t{2}\t{3}\t{4}",
                                dom,
                                e.Context.Replace("\t", " "),
                                e.MsgId.Replace("\r", "").Replace("\n", "\\n").Replace("\t", " "),
                                matched.Replace("\r", "").Replace("\n", "\\n").Replace("\t", " "),
                                string.Join(" | ", cands).Replace("\r", "").Replace("\n", "\\n").Replace("\t", " ")));
                        }
                    }
                    else
                    {
                        stats.Untranslated++;
                        if (rejReason != null)
                        {
                            stats.RejectedToken++;
                            rejected.Add(string.Format("{0}\t{1}\t{2}\t{3}\t{4}",
                                dom,
                                e.Context.Replace("\t", " "),
                                e.MsgId.Replace("\r", "").Replace("\n", "\\n").Replace("\t", " "),
                                (cands != null && cands.Count > 0 ? cands[0] : "").Replace("\r", "").Replace("\n", "\\n").Replace("\t", " "),
                                rejReason));
                        }
                        string area = ClassifyArea(e.References);
                        int ac;
                        stats.UntranslatedByArea.TryGetValue(area, out ac);
                        stats.UntranslatedByArea[area] = ac + 1;
                    }

                    outEntries.Add(outE);
                }

                PoCodec.WritePoFile(Path.Combine(outTextDir, dom + ".po"), poHeader, outEntries);
                allStats.Add(stats);
            }

            // Write reports
            File.WriteAllLines(Path.Combine(reportsDir, "conflicts.tsv"), conflicts, new UTF8Encoding(false));
            File.WriteAllLines(Path.Combine(reportsDir, "rejected_token_mismatches.tsv"), rejected, new UTF8Encoding(false));

            // Write charset
            var sortedChars = usedChars.OrderBy(c => (int)c).ToArray();
            File.WriteAllText(charsetPath, new string(sortedChars), new UTF8Encoding(false));

            // Write Markdown coverage report
            var md = new StringBuilder();
            md.AppendLine("# OpenYAMM 한국어 이식 및 커버리지 분석 보고서");
            md.AppendLine();
            md.AppendLine("- **업스트림 템플릿 기준**: `pjasicek/openyamm` `main` (`assets_dev/languages/templates/*.pot`)");
            md.AppendLine("- **기존 번역 소스**: `munument1/MightAndMagic678-OpenYAMM-KR` (`korean-localization` 브랜치 `korean/translations/ko.po`)");
            md.AppendLine(string.Format("- **생성된 한글 문자셋 크기**: {0}자 (`languages/ko/engine/fonts/truetype/korean.charset.txt`)", sortedChars.Length));
            md.AppendLine();
            md.AppendLine("## 1. 도메인별 매칭률 요약");
            md.AppendLine();
            md.AppendLine("| 도메인 | 전체 항목 | 이식 완료 (정확) | 이식 완료 (공백정규화) | 미번역 | 번역률 | 토큰 불일치 제외 | 다중 번역 충돌 |");
            md.AppendLine("|---|---:|---:|---:|---:|---:|---:|---:|");

            int sumTotal = 0, sumExact = 0, sumTrim = 0, sumUntr = 0, sumRej = 0, sumConf = 0;
            foreach (var s in allStats)
            {
                int matched = s.MatchedExact + s.MatchedTrimmed;
                double pct = s.Total > 0 ? (100.0 * matched / s.Total) : 0.0;
                md.AppendLine(string.Format("| `{0}.po` | {1:N0} | {2:N0} | {3:N0} | {4:N0} | {5:F1}% | {6:N0} | {7:N0} |",
                    s.Domain, s.Total, s.MatchedExact, s.MatchedTrimmed, s.Untranslated, pct, s.RejectedToken, s.ConflictCount));
                sumTotal += s.Total; sumExact += s.MatchedExact; sumTrim += s.MatchedTrimmed;
                sumUntr += s.Untranslated; sumRej += s.RejectedToken; sumConf += s.ConflictCount;
            }
            double totalPct = sumTotal > 0 ? (100.0 * (sumExact + sumTrim) / sumTotal) : 0.0;
            md.AppendLine(string.Format("| **합계** | **{0:N0}** | **{1:N0}** | **{2:N0}** | **{3:N0}** | **{4:F1}%** | **{5:N0}** | **{6:N0}** |",
                sumTotal, sumExact, sumTrim, sumUntr, totalPct, sumRej, sumConf));

            md.AppendLine();
            md.AppendLine("## 2. `engine.po` 미번역 영역별 분포");
            md.AppendLine();
            var eng = allStats.FirstOrDefault(x => x.Domain == "engine");
            if (eng != null)
            {
                md.AppendLine("| 영역 | 미번역 항목 수 |");
                md.AppendLine("|---|---:|");
                foreach (var kv in eng.UntranslatedByArea.OrderByDescending(x => x.Value))
                {
                    md.AppendLine(string.Format("| {0} | {1:N0} |", kv.Key, kv.Value));
                }
            }

            md.AppendLine();
            md.AppendLine("## 3. 생성된 검토 파일");
            md.AppendLine();
            md.AppendLine("- `reports/conflicts.tsv`: 기존 번역에서 동일 영어 원문에 서로 다른 번역이 2개 이상 존재했던 항목 (최빈값 자동 선택됨)");
            md.AppendLine("- `reports/rejected_token_mismatches.tsv`: 플레이스홀더(`{...}`), printf(`%s`/`%d`), 스토리 코드(`%01`), 색상 코드(`\f00000`) 불일치로 안전하게 제외된 항목");

            File.WriteAllText(Path.Combine(reportsDir, "coverage_report.md"), md.ToString(), new UTF8Encoding(false));

            return allStats;
        }
    }
}
'@

Add-Type -TypeDefinition $csharpCode -Language CSharp

Write-Host "Running OpenYAMM Korean migration from $WorkspaceRoot ..."
$stats = [OpenYammKrMigrator.Migrator]::Run($WorkspaceRoot)
foreach ($s in $stats) {
    $m = $s.MatchedExact + $s.MatchedTrimmed
    $pct = if ($s.Total -gt 0) { [math]::Round(100.0 * $m / $s.Total, 1) } else { 0 }
    Write-Host ("{0,-8} total={1,6} matched={2,6} ({3,5}%) untranslated={4,6} rejected={5,3} conflicts={6,3}" -f $s.Domain, $s.Total, $m, $pct, $s.Untranslated, $s.RejectedToken, $s.ConflictCount)
}
Write-Host "Done. See reports/coverage_report.md"
