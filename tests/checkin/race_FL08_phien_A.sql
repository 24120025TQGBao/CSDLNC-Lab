-- ============================================================================
-- FL-08 Race Test — Session A (CN01)
-- Run concurrently with race_FL08_phien_B.sql AFTER running
-- test_FL08_checkin_edge_cases.sql (and closing HV99990001's open visit).
-- Expected: Exactly ONE session succeeds; the other throws 53007 (or 2601).
-- ============================================================================
DECLARE @GateGymCN01 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'GYM' ORDER BY MaThietBi);
DECLARE @CI CHAR(10);

EXEC dbo.usp_CheckIn_VaoCong
    @MaHV = 'HV99990001',
    @MaCN = 'CN01',
    @MaThietBi = @GateGymCN01,
    @ThoiGianVao = '2026-12-12T10:00:00',
    @MaCheckIn = @CI OUTPUT;
