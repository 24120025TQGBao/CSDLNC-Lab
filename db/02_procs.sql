-- Master stored-procedure entrypoint for FitLife Hub.
-- Run with sqlcmd -b -I -f 65001 from the repository root after db/01_schema.sql.
:r db/02_procs_checkin.sql
:r db/02_procs_pt_qlns.sql
:r db/02_procs_banle.sql
:r db/proc_FL-05-06-07.sql
GO
