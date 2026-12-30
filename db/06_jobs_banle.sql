:r db/constants.sql
SET NOCOUNT ON;
GO
DECLARE @db SYSNAME = DB_NAME();
DECLARE @job SYSNAME = N'FitLife_KB9_XetHang_' + @db;
DECLARE @jobId UNIQUEIDENTIFIER;

IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @job)
    EXEC msdb.dbo.sp_delete_job @job_name = @job, @delete_unused_schedule = 1;

EXEC msdb.dbo.sp_add_job
     @job_name = @job,
     @description = N'KB9 + vòng đời gói: tính lại ChiTieu12Thang từ TH_CHI_TIEU_NGAY và xét hạng (gồm hạ hạng), sau đó chuyển các gói GOI_DA_MUA quá hạn sang Hết hạn.',
     @enabled = 1,
     @job_id = @jobId OUTPUT;

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_id = 1,
     @step_name = N'usp_XetHangHangDem',
     @subsystem = N'TSQL',
     @database_name = @db,
     @command = N'EXEC dbo.usp_XetHangHangDem @TraKetQua = 0;',
     @on_success_action = 3, -- Go to the next step
     @retry_attempts = 3,
     @retry_interval = 5;

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_id = 2,
     @step_name = N'usp_CapNhatGoiHetHan',
     @subsystem = N'TSQL',
     @database_name = @db,
     @command = N'EXEC dbo.usp_CapNhatGoiHetHan @TraKetQua = 0;',
     @on_success_action = 1, -- Quit with success
     @retry_attempts = 3,
     @retry_interval = 5;

EXEC msdb.dbo.sp_add_jobschedule
     @job_id = @jobId,
     @name = N'Hang ngay 02:00',
     @freq_type = 4,
     @freq_interval = 1,
     @active_start_time = 020000;

EXEC msdb.dbo.sp_add_jobserver @job_id = @jobId, @server_name = N'(local)';

SELECT j.name, j.enabled, s.next_run_date, s.next_run_time
FROM msdb.dbo.sysjobs AS j
LEFT JOIN msdb.dbo.sysjobschedules AS s ON s.job_id = j.job_id
WHERE j.job_id = @jobId;
GO
