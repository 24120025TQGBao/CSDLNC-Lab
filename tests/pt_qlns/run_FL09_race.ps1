param(
    [string]$Server = ".",
    [string]$Database = "FitLifeHub",
    [string]$Username = "",
    [string]$Password = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Get-SqlCmdArgs {
    param([string]$InputFile, [string[]]$ExtraArgs = @())
    $argsList = @("-S", $Server, "-C", "-b", "-I", "-f", "65001", "-d", $Database)
    if ($Username) {
        $argsList += @("-U", $Username, "-P", $Password)
    } else {
        $argsList += @("-E")
    }
    $argsList += $ExtraArgs
    $argsList += @("-i", $InputFile)
    return $argsList
}

function Run-ParallelRace {
    param(
        [string]$Label,
        [string[]]$Files
    )
    Write-Host "`n=== $Label ===" -ForegroundColor Cyan
    $wd = (Get-Location).Path
    $jobs = @()

    foreach ($file in $Files) {
        $a = Get-SqlCmdArgs -InputFile $file
        $jobs += Start-Job -ScriptBlock {
            param($cmdArgs, $workDir, $f)
            Set-Location $workDir
            $out = & sqlcmd @cmdArgs 2>&1
            [PSCustomObject]@{ File = $f; ExitCode = $LASTEXITCODE; Output = $out }
        } -ArgumentList (,$a), $wd, $file
    }

    Wait-Job -Job $jobs | Out-Null

    $results = @()
    foreach ($j in $jobs) {
        $results += Receive-Job -Job $j
    }
    Remove-Job -Job $jobs -Force

    for ($i = 0; $i -lt $results.Count; $i++) {
        $r = $results[$i]
        Write-Host "--- Output Phiên $($i + 1) ($($r.File)) ---" -ForegroundColor Yellow
        $r.Output | ForEach-Object { Write-Host $_ }
    }

    for ($i = 0; $i -lt $results.Count; $i++) {
        $r = $results[$i]
        if ($r.ExitCode -ne 0) {
            throw "Phiên $($i + 1) ($($r.File)) thất bại với exit code $($r.ExitCode)"
        }
    }
}

Write-Host "=== [FL-09] Reset fixture PT & QLNS ===" -ForegroundColor Cyan
$resetArgs = Get-SqlCmdArgs -InputFile "tests/pt_qlns/fixture_pt_qlns_reset.sql" -ExtraArgs @("-v", "Action=RESET")
& sqlcmd @resetArgs
if ($LASTEXITCODE -ne 0) {
    throw "Reset fixture failed with exit code $LASTEXITCODE"
}

Run-ParallelRace `
    -Label "[FL-09] Case A (qua SP): 2 hội viên tranh cùng HLV (NV89001) lúc 2026-12-18 18:00" `
    -Files @("tests/pt_qlns/race_FL09_caseA_phien1.sql", "tests/pt_qlns/race_FL09_caseA_phien2.sql")

Run-ParallelRace `
    -Label "[FL-09] Case B (qua SP): 1 hội viên (HV89000001) dùng 2 gói đặt 2 HLV cùng lúc 2026-12-18 19:00" `
    -Files @("tests/pt_qlns/race_FL09_caseB_phien1.sql", "tests/pt_qlns/race_FL09_caseB_phien2.sql")

Run-ParallelRace `
    -Label "[FL-09] Case C (3 phiên INSERT đồng thời): Đua song song cả UX_LICH_HEN_PT_CaHLV & UX_LICH_HEN_PT_CaHoiVien -> 2601" `
    -Files @(
        "tests/pt_qlns/race_FL09_caseC_index_phien1.sql",
        "tests/pt_qlns/race_FL09_caseC_index_phien2_PT.sql",
        "tests/pt_qlns/race_FL09_caseC_index_phien3_HV.sql"
    )

Write-Host "`n=== [FL-09] Chạy kiểm chứng tổng hợp & đặt lại sau hủy ===" -ForegroundColor Cyan
$verifyArgs = Get-SqlCmdArgs -InputFile "tests/pt_qlns/race_FL09_verify.sql"
& sqlcmd @verifyArgs

if ($LASTEXITCODE -ne 0) {
    throw "FL-09 verification failed with exit code $LASTEXITCODE"
}
Write-Host "`n[FL-09] TẤT CẢ KIỂM CHỨNG ĐỀU PASS!" -ForegroundColor Green
