param(
    [string]$Server = ".",
    [string]$Database = "FitLifeHub",
    [string]$Username = "",
    [string]$Password = ""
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

function Run-TwoSessionRace {
    param(
        [string]$Label,
        [string]$File1,
        [string]$File2
    )
    Write-Host "`n=== $Label ===" -ForegroundColor Cyan
    $args1 = (Get-SqlCmdBaseArgs) + @("-i", $File1)
    $args2 = (Get-SqlCmdBaseArgs) + @("-i", $File2)

    # Khởi chạy đồng thời 2 phiên; Phiên 2 tự đồng bộ bằng APPLOCK_TEST chờ Phiên 1 giữ khóa xong
    $job1 = Start-Job -ScriptBlock {
        param($a, $wd)
        Set-Location $wd
        $out = & sqlcmd @a 2>&1
        [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = $out }
    } -ArgumentList (,$args1), (Get-Location).Path

    $job2 = Start-Job -ScriptBlock {
        param($a, $wd)
        Set-Location $wd
        $out = & sqlcmd @a 2>&1
        [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = $out }
    } -ArgumentList (,$args2), (Get-Location).Path

    Wait-Job -Job @($job1, $job2) | Out-Null

    $res1 = Receive-Job -Job $job1
    $res2 = Receive-Job -Job $job2
    Remove-Job -Job @($job1, $job2) -Force

    Write-Host "--- Output Phiên 1 ($File1) ---" -ForegroundColor Yellow
    $res1.Output | ForEach-Object { Write-Host $_ }
    Write-Host "--- Output Phiên 2 ($File2) ---" -ForegroundColor Yellow
    $res2.Output | ForEach-Object { Write-Host $_ }

    $joined = ($res1.Output + $res2.Output) -join "`n"
    if ($joined -match "Deadlock=YES|Error 1205|Msg 1205") {
        throw "PHÁT HIỆN DEADLOCK (1205) trong $Label!"
    }
    if ($res1.ExitCode -ne 0) {
        throw "Phiên 1 ($File1) thất bại với exit code $($res1.ExitCode)"
    }
    if ($res2.ExitCode -ne 0) {
        throw "Phiên 2 ($File2) thất bại với exit code $($res2.ExitCode)"
    }
}

# 1. Kiểm tra cả 2 thủ tục KB3.2 (FL-02) và KB8 (FL-04) đã được nạp trên DB
Write-Host "=== [FL-10] Kiểm tra điều kiện tiên quyết (FL-02 & FL-04) ===" -ForegroundColor Cyan
$checkArgs = (Get-SqlCmdBaseArgs) + @("-h", "-1", "-W", "-Q", "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.procedures WHERE name IN (N'usp_LichHenPT_ChuyenTrangThai', N'usp_HuyHoaDonDaThanhToan');")
$procCount = (& sqlcmd @checkArgs | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $procCount -ne "2") {
    throw "Thiếu thủ tục trên [$Database] (hiện có $procCount/2). Hãy nạp cả db/02_procs_pt_qlns.sql (FL-02) và db/02_procs_banle.sql (FL-04) trước khi chạy FL-10."
}

# 2. Dọn fixture cũ -> đồng bộ seq_MaGD/seq_MaGoiDaMua theo dữ liệu seed thật -> nạp lại fixture
#    (tránh trùng PK 2627 trên DB đã có seed, đồng thời không đẩy seq_MaGD lên dải 89xxxxxx)
Write-Host "=== [FL-10] Dọn fixture cũ & đồng bộ sequence bán lẻ (usp_DongBoMaBanLe) ===" -ForegroundColor Cyan
$cleanArgs = (Get-SqlCmdBaseArgs) + @("-v", "Action=CLEANUP", "-i", "tests/pt_qlns/fixture_pt_qlns_reset.sql")
& sqlcmd @cleanArgs
if ($LASTEXITCODE -ne 0) {
    throw "Cleanup fixture failed with exit code $LASTEXITCODE"
}

$syncArgs = (Get-SqlCmdBaseArgs) + @("-Q", "IF OBJECT_ID(N'dbo.usp_DongBoMaBanLe', N'P') IS NOT NULL EXEC dbo.usp_DongBoMaBanLe;")
& sqlcmd @syncArgs
if ($LASTEXITCODE -ne 0) {
    throw "usp_DongBoMaBanLe failed with exit code $LASTEXITCODE"
}

Write-Host "=== [FL-10] Nạp lại fixture PT & QLNS ===" -ForegroundColor Cyan
$resetArgs = (Get-SqlCmdBaseArgs) + @("-v", "Action=RESET", "-i", "tests/pt_qlns/fixture_pt_qlns_reset.sql")
& sqlcmd @resetArgs
if ($LASTEXITCODE -ne 0) {
    throw "Reset fixture failed with exit code $LASTEXITCODE"
}

# 3. Order 1: KB3.2 hoàn thành lịch trước -> KB8 hủy hóa đơn bị chặn (51026)
Run-TwoSessionRace `
    -Label "[FL-10] Order 1: KB3.2 (hoàn thành LH89000004) chạy trước vs KB8 (hủy HD89000004)" `
    -File1 "tests/pt_qlns/race_FL10_order1_phien1_KB32.sql" `
    -File2 "tests/pt_qlns/race_FL10_order1_phien2_KB8.sql"

# 4. Order 2: KB8 hủy hóa đơn trước -> KB3.2 hủy lịch/hoàn buổi bị chặn (52035)
Run-TwoSessionRace `
    -Label "[FL-10] Order 2: KB8 (hủy HD89000005) chạy trước vs KB3.2 (hủy LH89000005)" `
    -File1 "tests/pt_qlns/race_FL10_order2_phien1_KB8.sql" `
    -File2 "tests/pt_qlns/race_FL10_order2_phien2_KB32.sql"

# 5. Kiểm tra trạng thái cuối & đối soát tổng hợp
Write-Host "`n=== [FL-10] Kiểm tra trạng thái cuối & chạy đối soát ===" -ForegroundColor Cyan
$verifyArgs = (Get-SqlCmdBaseArgs) + @("-i", "tests/pt_qlns/race_FL10_verify.sql")
& sqlcmd @verifyArgs

if ($LASTEXITCODE -ne 0) {
    throw "FL-10 verification/reconciliation failed with exit code $LASTEXITCODE"
}
Write-Host "`n[FL-10] TẤT CẢ KIỂM CHỨNG ĐUA KHÓA & ĐỐI SOÁT ĐỀU PASS (0 DEADLOCK)!" -ForegroundColor Green
