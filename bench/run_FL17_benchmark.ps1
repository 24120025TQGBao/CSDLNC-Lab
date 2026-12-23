param(
    [string]$Server = ".",
    [string]$Database = "FitLifeHub",
    [string]$Username = "",
    [string]$Password = "",
    [string]$OutputLog = "bench/results/FL17_benchmark_results.txt",
    [switch]$KeepTunedIndex
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Get-SqlCmdBaseArgs {
    $argsList = @("-S", $Server, "-C", "-b", "-I", "-f", "65001", "-d", $Database)
    if ($Username) {
        $argsList += @("-U", $Username, "-P", $Password)
    } else {
        $argsList += @("-E")
    }
    return $argsList
}

function Invoke-SqlQuery {
    param([string]$Query)
    $a = (Get-SqlCmdBaseArgs) + @("-Q", $Query)
    $out = & sqlcmd @a 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "SQL query failed ($LASTEXITCODE): $($out -join "`n")"
    }
    return $out
}

function Invoke-BenchFile {
    param([string]$ConfigLabel)
    $a = (Get-SqlCmdBaseArgs) + @("-i", "bench/FL17_pt_qlns_index_benchmark.sql")
    # Lượt 1: warm-up cache; Lượt 2: ghi nhận số đo warm-cache ổn định
    Write-Host "  -> [$ConfigLabel] Warm-up run #1..." -ForegroundColor DarkGray
    $null = & sqlcmd @a 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Warm-up failed for $ConfigLabel" }

    Write-Host "  -> [$ConfigLabel] Measured warm-cache run #2..." -ForegroundColor Yellow
    $out = & sqlcmd @a 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Measured run failed for $ConfigLabel" }
    return $out
}

function Parse-BenchmarkMetrics {
    param([object[]]$Lines, [string]$ConfigLabel)
    $rows = @()
    $currentSection = ""
    $ptLogicalReads = 0
    $totalLogicalReads = 0
    $cpuMs = 0
    $elapsedMs = 0

    $flush = {
        if ($currentSection -ne "") {
            $finalCpu = $cpuMs
            $finalElapsed = $elapsedMs
            # Với các mục chạy EXEC SP ([2b], [3b]), SQL Server in thêm 1 dòng Execution Times tổng của lệnh EXEC
            # ở cuối (bằng tổng các lệnh con bên trong), nên lấy dòng tổng cuối (non-zero) để tránh cộng gấp đôi.
            if ($currentSection -match "\(E2E SP\)" -and $lastNonZeroElapsed -ge 0) {
                $finalCpu = $lastNonZeroCpu
                $finalElapsed = $lastNonZeroElapsed
            }
            $script:parsedRows += [PSCustomObject]@{
                Config            = $ConfigLabel
                Section           = $currentSection
                LichHenPT_Reads   = $ptLogicalReads
                TotalLogicalReads = $totalLogicalReads
                CpuMs             = $finalCpu
                ElapsedMs         = $finalElapsed
            }
        }
    }

    $script:parsedRows = @()
    $lastNonZeroCpu = -1
    $lastNonZeroElapsed = -1
    foreach ($item in $Lines) {
        $line = [string]$item
        if ($line -match "^===\s+\[([^\]]+)\]\s*(.*?)\s*===$" -or $line -match "^---\s+(Step\s+5[a-d]:.+?)\s+---$") {
            & $flush
            $currentSection = $line.Trim("= -")
            $ptLogicalReads = 0
            $totalLogicalReads = 0
            $cpuMs = 0
            $elapsedMs = 0
            $lastNonZeroCpu = -1
            $lastNonZeroElapsed = -1
            continue
        }
        if ($line -match "Table '([^']+)'\. Scan count \d+, logical reads (\d+)") {
            $tbl = $matches[1]
            $lr = [int]$matches[2]
            $totalLogicalReads += $lr
            if ($tbl -eq "LICH_HEN_PT") {
                $ptLogicalReads += $lr
            }
        }
        if ($line -match "CPU time = (\d+) ms,\s*elapsed time = (\d+) ms") {
            $c = [int]$matches[1]
            $e = [int]$matches[2]
            $cpuMs += $c
            $elapsedMs += $e
            if ($c -gt 0 -or $e -gt 0) {
                $lastNonZeroCpu = $c
                $lastNonZeroElapsed = $e
            }
        }
    }
    & $flush
    return $script:parsedRows
}

# Tạo thư mục lưu kết quả nếu chưa có
$outDir = Split-Path -Parent $OutputLog
if ($outDir -and -not (Test-Path $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

# 0. Kiểm tra số dòng LICH_HEN_PT hiện có trên DB
$cntOut = Invoke-SqlQuery "SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.LICH_HEN_PT;"
$ptRowCount = ($cntOut | Where-Object { $_ -match "^\s*\d+\s*$" } | Select-Object -Last 1).Trim()
Write-Host "=== [FL-17 Benchmark] Server=$Server | DB=$Database | LICH_HEN_PT rows=$ptRowCount ===" -ForegroundColor Cyan

# 1. Đo BASELINE (gỡ tạm IX_LICH_HEN_PT_HoanThanh_NgayGioTap nếu đang có)
Write-Host "`n[1/3] Chuẩn bị BASELINE (gỡ IX_LICH_HEN_PT_HoanThanh_NgayGioTap nếu tồn tại)..." -ForegroundColor Cyan
$null = Invoke-SqlQuery @"
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.LICH_HEN_PT') AND name = N'IX_LICH_HEN_PT_HoanThanh_NgayGioTap')
    DROP INDEX IX_LICH_HEN_PT_HoanThanh_NgayGioTap ON dbo.LICH_HEN_PT;
UPDATE STATISTICS dbo.LICH_HEN_PT;
"@
$baseOut = Invoke-BenchFile -ConfigLabel "Baseline"
$baseMetrics = Parse-BenchmarkMetrics -Lines $baseOut -ConfigLabel "Baseline"

# 2. Cài đặt Nonclustered Index I3 (db/04_indexes_pt_qlns.sql) & đo TUNED
Write-Host "`n[2/3] Cài đặt Nonclustered Index I3 (db/04_indexes_pt_qlns.sql) & đo TUNED..." -ForegroundColor Cyan
$idxArgs = (Get-SqlCmdBaseArgs) + @("-i", "db/04_indexes_pt_qlns.sql")
& sqlcmd @idxArgs | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { throw "Applying db/04_indexes_pt_qlns.sql failed ($LASTEXITCODE)" }

$tunedOut = Invoke-BenchFile -ConfigLabel "Tuned_I3"
$tunedMetrics = Parse-BenchmarkMetrics -Lines $tunedOut -ConfigLabel "Tuned_I3"

# 3. Ghép bảng so sánh Baseline vs Tuned_I3
Write-Host "`n[3/3] Tổng hợp kết quả so sánh Baseline vs Tuned (I3):" -ForegroundColor Cyan
$summary = @()
for ($i = 0; $i -lt $baseMetrics.Count; $i++) {
    $b = $baseMetrics[$i]
    if ($b.Section.StartsWith("[0]")) { continue }
    $t = $tunedMetrics | Where-Object { $_.Section -eq $b.Section } | Select-Object -First 1
    if ($null -eq $t) { continue }
    $ptDelta = if ($b.LichHenPT_Reads -gt 0) {
        [math]::Round((($b.LichHenPT_Reads - $t.LichHenPT_Reads) * 100.0) / $b.LichHenPT_Reads, 1)
    } else { 0.0 }
    $shortName = if ($b.Section.Length -gt 44) { $b.Section.Substring(0, 41) + "..." } else { $b.Section }
    $summary += [PSCustomObject]@{
        Query         = $shortName
        Base_PT       = $b.LichHenPT_Reads
        Tuned_PT      = $t.LichHenPT_Reads
        PT_Diff       = "$ptDelta%"
        Base_Tot      = $b.TotalLogicalReads
        Tuned_Tot     = $t.TotalLogicalReads
        Base_CPU      = $b.CpuMs
        Tuned_CPU     = $t.CpuMs
        Base_ms       = $b.ElapsedMs
        Tuned_ms      = $t.ElapsedMs
    }
}

$tableText = ($summary | Format-Table -AutoSize | Out-String -Width 200)
Write-Host $tableText

$reportLines = @()
$reportLines += "FL-17 PT & HR Index Benchmark Report"
$reportLines += "Timestamp : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$reportLines += "Server    : $Server | Database: $Database | LICH_HEN_PT rows: $ptRowCount"
$reportLines += ""
$reportLines += "=== COMPARISON SUMMARY (WARM CACHE, RUN #2) ==="
$reportLines += $tableText
$reportLines += "=== RAW BASELINE OUTPUT ==="
$reportLines += ($baseOut | Out-String)
$reportLines += "=== RAW TUNED (I3) OUTPUT ==="
$reportLines += ($tunedOut | Out-String)

$reportLines -join "`r`n" | Out-File -FilePath $OutputLog -Encoding utf8
Write-Host "[OK] Đã lưu log đầy đủ tại: $OutputLog" -ForegroundColor Green

if (-not $KeepTunedIndex) {
    Write-Host "Lưu ý: IX_LICH_HEN_PT_HoanThanh_NgayGioTap đang được GIỮ trên [$Database] để bạn mở SSMS chụp Actual Execution Plan ngay." -ForegroundColor DarkYellow
}
