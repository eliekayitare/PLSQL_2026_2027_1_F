# Draws the 3 finding charts as SVG files from the v_ai_* views.
# Run AFTER 11_analysis_views.sql. The charts follow the data in the database.
#
# Usage (from PowerShell):
#   .\docs\charts\make_charts.ps1 -User arms
#   .\docs\charts\make_charts.ps1 -User arms -Connect "localhost:1521/XEPDB1"
# Writes finding1_first_assessment.svg, finding2_workload.svg and
# finding3_deprivation.svg next to this script.

param(
    [Parameter(Mandatory = $true)][string]$User,
    [string]$Connect = "localhost:1521/XEPDB1",
    [string]$Password
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$inv  = [Globalization.CultureInfo]::InvariantCulture

if (-not $Password) {
    $secure   = Read-Host "Password for $User" -AsSecureString
    $Password = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
                    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}

# ---------------------------------------------------------------------
# Read a query result as objects (SQL*Plus CSV output)
# ---------------------------------------------------------------------
function Get-Rows([string]$query) {
    $script = @"
SET MARKUP CSV ON QUOTE OFF
SET FEEDBACK OFF
SET PAGESIZE 50000
SET HEADING ON
$query;
EXIT
"@
    # A file without a byte-order mark: SQL*Plus cannot read one
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "arms_chart_query.sql"
    [IO.File]::WriteAllText($tmp, $script, [Text.Encoding]::ASCII)
    try {
        $out = & sqlplus -S -L "$User/`"$Password`"@$Connect" "@$tmp"
    } finally {
        Remove-Item $tmp -ErrorAction SilentlyContinue
    }
    if ($LASTEXITCODE -ne 0 -or ($out -match '^(ORA|SP2)-')) {
        throw "Query failed: $($out -join ' ')"
    }
    $lines = $out | Where-Object { $_.Trim() -ne '' }
    return $lines | ConvertFrom-Csv
}

function N([double]$v, [string]$fmt = "0.#") { $v.ToString($fmt, $inv) }
function Esc([string]$s) { [Security.SecurityElement]::Escape($s) }

# ---------------------------------------------------------------------
# Shared look: reference palette, light and dark modes
# ---------------------------------------------------------------------
$style = @"
<style>
  .surface { fill: #ffffff; }
  .t1 { fill: #191919; font: 600 16px system-ui, -apple-system, 'Segoe UI', sans-serif; }
  .t2 { fill: #666666; font: 400 12.5px system-ui, -apple-system, 'Segoe UI', sans-serif; }
  .lb { fill: #191919; font: 400 12.5px system-ui, -apple-system, 'Segoe UI', sans-serif; }
  .vl { fill: #191919; font: 600 12.5px system-ui, -apple-system, 'Segoe UI', sans-serif; }
  .ft { fill: #666666; font: 400 11px system-ui, -apple-system, 'Segoe UI', sans-serif; }
  .grid { stroke: #e6e6e6; stroke-width: 1; }
  .axis { stroke: #bdbdbd; stroke-width: 1; }
  .s1 { fill: #257de0; } .s2 { fill: #f47230; } .s3 { fill: #00b894; }
  .gap { stroke: #ffffff; stroke-width: 2; }
  @media (prefers-color-scheme: dark) {
    .surface { fill: #191919; }
    .t1, .lb, .vl { fill: #efefef; }
    .t2, .ft { fill: #9c9c9c; }
    .grid { stroke: #2e2e2e; } .axis { stroke: #555555; }
    .s1 { fill: #338ced; } .s2 { fill: #e76624; } .s3 { fill: #00a888; }
    .gap { stroke: #191919; }
  }
</style>
"@

# A bar whose far end (away from the baseline) is rounded 4px
function Bar-H([double]$x, [double]$y, [double]$w, [double]$h, [string]$cls, [bool]$roundEnd) {
    if ($w -le 0) { return "" }
    if (-not $roundEnd -or $w -lt 5) {
        return "<rect class='$cls' x='$(N $x '0.##')' y='$(N $y '0.##')' width='$(N $w '0.##')' height='$(N $h '0.##')'/>"
    }
    $r = 4; $x2 = $x + $w
    $d = "M$(N $x '0.##') $(N $y '0.##') H$(N ($x2-$r) '0.##') Q$(N $x2 '0.##') $(N $y '0.##') $(N $x2 '0.##') $(N ($y+$r) '0.##') " +
         "V$(N ($y+$h-$r) '0.##') Q$(N $x2 '0.##') $(N ($y+$h) '0.##') $(N ($x2-$r) '0.##') $(N ($y+$h) '0.##') H$(N $x '0.##') Z"
    return "<path class='$cls' d='$d'/>"
}

function Bar-V([double]$x, [double]$base, [double]$w, [double]$h, [string]$cls) {
    $r = [Math]::Min(4, $h); $y = $base - $h; $x2 = $x + $w
    $d = "M$(N $x '0.##') $(N $base '0.##') V$(N ($y+$r) '0.##') Q$(N $x '0.##') $(N $y '0.##') $(N ($x+$r) '0.##') $(N $y '0.##') " +
         "H$(N ($x2-$r) '0.##') Q$(N $x2 '0.##') $(N $y '0.##') $(N $x2 '0.##') $(N ($y+$r) '0.##') V$(N $base '0.##') Z"
    return "<path class='$cls' d='$d'/>"
}

# ---------------------------------------------------------------------
# 100% stacked bars: passed / failed / withdrawn per group
# ---------------------------------------------------------------------
function Write-StackedChart($rows, [string]$labelCol, [string]$title, [string]$subtitle,
                            [string]$source, [string]$file, [string]$desc) {
    $W = 780; $left = 150; $barW = 430; $rowH = 40; $barH = 22; $top = 104
    $H = $top + $rows.Count * $rowH + 56
    $svg = New-Object System.Collections.Generic.List[string]
    $svg.Add("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 $W $H' width='$W' height='$H' role='img' aria-labelledby='t d'>")
    $svg.Add("<title id='t'>$(Esc $title)</title><desc id='d'>$(Esc $desc)</desc>")
    $svg.Add($style)
    $svg.Add("<rect class='surface' width='$W' height='$H' rx='8'/>")
    $svg.Add("<text class='t1' x='24' y='34'>$(Esc $title)</text>")
    $svg.Add("<text class='t2' x='24' y='55'>$(Esc $subtitle)</text>")

    # Legend: one row, above the plot
    $lx = $left
    foreach ($item in @(@('s1', 'Passed'), @('s2', 'Failed'), @('s3', 'Withdrew'))) {
        $svg.Add("<rect class='$($item[0])' x='$lx' y='72' width='12' height='12' rx='2'/>")
        $svg.Add("<text class='lb' x='$($lx + 18)' y='82.5'>$($item[1])</text>")
        $lx += 96
    }
    $svg.Add("<text class='t2' x='$($left + $barW + 18)' y='82.5'>Students</text>")
    $svg.Add("<text class='t2' x='$($left + $barW + 92)' y='82.5'>Passed</text>")

    $y = $top
    foreach ($r in $rows) {
        $p = [double]::Parse($r.PASS_RATE_PCT, $inv)
        $f = [double]::Parse($r.FAIL_RATE_PCT, $inv)
        $wd = [double]::Parse($r.WITHDRAW_RATE_PCT, $inv)
        $cy = $y + ($rowH - $barH) / 2
        $svg.Add("<g><title>$(Esc $r.$labelCol): passed $(N $p '0.0')%, failed $(N $f '0.0')%, withdrew $(N $wd '0.0')% of $($r.STUDENTS) students</title>")
        $svg.Add("<text class='lb' x='$($left - 12)' y='$(N ($cy + 15.5) '0.#')' text-anchor='end'>$(Esc $r.$labelCol)</text>")
        $x = $left
        $segs = @(@($p, 's1'), @($f, 's2'), @($wd, 's3'))
        $total = $p + $f + $wd
        for ($i = 0; $i -lt 3; $i++) {
            $sw = $barW * $segs[$i][0] / $total
            $svg.Add((Bar-H $x $cy $sw $barH $segs[$i][1] ($i -eq 2)))
            if ($i -lt 2 -and $sw -gt 0) {
                # 2px surface gap between segments
                $gx = $x + $sw
                $svg.Add("<line class='gap' x1='$(N $gx '0.##')' x2='$(N $gx '0.##')' y1='$(N $cy '0.##')' y2='$(N ($cy + $barH) '0.##')'/>")
            }
            $x += $sw
        }
        $svg.Add("<text class='lb' x='$($left + $barW + 18)' y='$(N ($cy + 15.5) '0.#')'>$([int]$r.STUDENTS | ForEach-Object { $_.ToString('N0', $inv) })</text>")
        $svg.Add("<text class='vl' x='$($left + $barW + 92)' y='$(N ($cy + 15.5) '0.#')'>$(N $p '0.0')%</text>")
        $svg.Add("</g>")
        $y += $rowH
    }
    $svg.Add("<text class='ft' x='24' y='$($H - 20)'>$(Esc $source)</text>")
    $svg.Add("</svg>")
    Set-Content -Path (Join-Path $here $file) -Value ($svg -join "`n") -Encoding UTF8
    Write-Host "Wrote docs\charts\$file"
}

$src = "Data: Open University Learning Analytics Dataset (Kuzilek et al., 2017), CC BY 4.0. "

# Finding 1
$rows = Get-Rows "SELECT first_assessment, students, pass_rate_pct, fail_rate_pct, withdraw_rate_pct FROM v_ai_first_assessment ORDER BY sort_order"
$ns = $rows | Where-Object { $_.FIRST_ASSESSMENT -eq 'Not submitted' }
Write-StackedChart $rows 'FIRST_ASSESSMENT' `
    'Students who skip the first assessment almost never pass' `
    "Final result by score on the first assessment of the course; $($ns.PASS_RATE_PCT)% of non-submitters passed, $($ns.WITHDRAW_RATE_PCT)% withdrew" `
    ($src + "View: v_ai_first_assessment.") 'finding1_first_assessment.svg' `
    'Stacked bars of passed, failed and withdrew shares for each first-assessment score band.'

# Finding 2
$rows = Get-Rows "SELECT credits_band, students, pass_rate_pct, fail_rate_pct, withdraw_rate_pct FROM v_ai_workload ORDER BY sort_order"
$lo = $rows | Where-Object { $_.CREDITS_BAND -eq 'Up to 60' }
$hi = $rows | Where-Object { $_.CREDITS_BAND -eq 'Over 120' }
Write-StackedChart $rows 'CREDITS_BAND' `
    'The more credits a student takes, the more often they withdraw' `
    "Final result by credits taken in the same term; withdrawals rise from $($lo.WITHDRAW_RATE_PCT)% (up to 60) to $($hi.WITHDRAW_RATE_PCT)% (over 120)" `
    ($src + "View: v_ai_workload.") 'finding2_workload.svg' `
    'Stacked bars of passed, failed and withdrew shares for each band of credits studied in the term.'

# Finding 3: pass rate by deprivation band (single series)
$rows = Get-Rows "SELECT category, students, pass_rate_pct FROM v_ai_outcome_by_group WHERE dimension = 'Deprivation (IMD band)' AND category <> 'Unknown' ORDER BY sort_order"
$W = 780; $H = 416; $left = 64; $right = 40; $top = 96; $base = 330
$plotW = $W - $left - $right; $plotH = $base - $top; $max = 70
$slot = $plotW / $rows.Count; $bw = $slot * 0.56
$first = [double]::Parse($rows[0].PASS_RATE_PCT, $inv)
$last  = [double]::Parse($rows[$rows.Count - 1].PASS_RATE_PCT, $inv)
$title = 'Pass rates climb steadily as deprivation falls'
$svg = New-Object System.Collections.Generic.List[string]
$svg.Add("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 $W $H' width='$W' height='$H' role='img' aria-labelledby='t d'>")
$svg.Add("<title id='t'>$title</title><desc id='d'>Bar chart of pass rate for each deprivation (IMD) band, from most deprived to least deprived.</desc>")
$svg.Add($style)
$svg.Add("<rect class='surface' width='$W' height='$H' rx='8'/>")
$svg.Add("<text class='t1' x='24' y='34'>$title</text>")
$svg.Add("<text class='t2' x='24' y='55'>Pass rate (pass or distinction) by deprivation band of the student's home area; a gap of $(N ($last - $first) '0.0') points</text>")
foreach ($g in 0, 20, 40, 60) {
    $gy = $base - $plotH * $g / $max
    $cls = if ($g -eq 0) { 'axis' } else { 'grid' }
    $svg.Add("<line class='$cls' x1='$left' x2='$($W - $right)' y1='$(N $gy '0.#')' y2='$(N $gy '0.#')'/>")
    $svg.Add("<text class='t2' x='$($left - 10)' y='$(N ($gy + 4) '0.#')' text-anchor='end'>$g%</text>")
}
$i = 0
foreach ($r in $rows) {
    $v = [double]::Parse($r.PASS_RATE_PCT, $inv)
    $x = $left + $i * $slot + ($slot - $bw) / 2
    $bh = $plotH * $v / $max
    $cat = $r.CATEGORY.TrimEnd('%') + '%'
    $svg.Add("<g><title>IMD $cat`: $(N $v '0.0')% passed ($($r.STUDENTS) students)</title>")
    $svg.Add((Bar-V $x $base $bw $bh 's1'))
    $svg.Add("<text class='t2' x='$(N ($x + $bw / 2) '0.#')' y='$($base + 18)' text-anchor='middle'>$cat</text>")
    if ($i -eq 0 -or $i -eq $rows.Count - 1) {
        $svg.Add("<text class='vl' x='$(N ($x + $bw / 2) '0.#')' y='$(N ($base - $bh - 8) '0.#')' text-anchor='middle'>$(N $v '0.0')%</text>")
    }
    $svg.Add("</g>")
    $i++
}
$svg.Add("<text class='t2' x='$left' y='$($base + 38)'>Most deprived</text>")
$svg.Add("<text class='t2' x='$($W - $right)' y='$($base + 38)' text-anchor='end'>Least deprived</text>")
$svg.Add("<text class='ft' x='24' y='$($H - 14)'>$(Esc ($src + "View: v_ai_outcome_by_group. Students with an unknown band are left out."))</text>")
$svg.Add("</svg>")
Set-Content -Path (Join-Path $here 'finding3_deprivation.svg') -Value ($svg -join "`n") -Encoding UTF8
Write-Host "Wrote docs\charts\finding3_deprivation.svg"
