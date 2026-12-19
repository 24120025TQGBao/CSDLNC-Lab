:r db/constants.sql
-- =====================================================================
-- Tác vụ SQL Server Agent cho KB9 (FL-12): xét hạng hằng đêm lúc 02:00.
-- Chạy file này trong CSDL cần lập lịch (FitLifeHub hoặc FitLifeHubPartitioned);
-- mỗi CSDL có một job riêng tên 'FitLife_KB9_XetHang_<tên DB>'.
-- docker-compose đã bật MSSQL_AGENT_ENABLED=true.
-- @Ngay để NULL: lúc 02:00 ngày D, cửa sổ là (D - 12 tháng, D] (BR30), ngày D chưa có bán hàng,
-- nên cache đúng kỳ trước khi quầy mở cửa và KB7 xét nâng hạng trong ngày.
-- =====================================================================
SET NOCOUNT ON;
GO
DECLARE @db SYSNAME = DB_NAME();
DECLARE @job SYSNAME = N'FitLife_KB9_XetHang_' + @db;
DECLARE @jobId UNIQUEIDENTIFIER;

IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @job)
    EXEC msdb.dbo.sp_delete_job @job_name = @job, @delete_unused_schedule = 1;

EXEC msdb.dbo.sp_add_job
     @job_name = @job,
     @description = N'KB9: tính lại ChiTieu12Thang từ TH_CHI_TIEU_NGAY và xét hạng (gồm hạ hạng). Bán lẻ tạm ngưng qua applock trong lúc chạy.',
     @enabled = 1,
     @job_id = @jobId OUTPUT;

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_name = N'usp_XetHangHangDem',
     @subsystem = N'TSQL',
     @database_name = @db,
     @command = N'EXEC dbo.usp_XetHangHangDem @TraKetQua = 0;',
     @retry_attempts = 3,
     @retry_interval = 5;   -- phút; ví dụ lỗi 51031 khi còn giao dịch bán lẻ chạy quá lâu

EXEC msdb.dbo.sp_add_jobschedule
     @job_id = @jobId,
     @name = N'Hang ngay 02:00',
     @freq_type = 4,          -- hằng ngày
     @freq_interval = 1,
     @active_start_time = 020000;

EXEC msdb.dbo.sp_add_jobserver @job_id = @jobId, @server_name = N'(local)';

SELECT j.name, j.enabled, s.next_run_date, s.next_run_time
FROM msdb.dbo.sysjobs AS j
LEFT JOIN msdb.dbo.sysjobschedules AS s ON s.job_id = j.job_id
WHERE j.job_id = @jobId;
GO
