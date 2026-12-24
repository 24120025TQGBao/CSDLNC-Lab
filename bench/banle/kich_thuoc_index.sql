SET NOCOUNT ON;
SELECT t.name AS Bang, i.name AS IndexName, i.type_desc AS Loai,
       CASE WHEN i.has_filter = 1 THEN i.filter_definition ELSE '' END AS BoLoc,
       SUM(ps.row_count) AS SoDong,
       CAST(SUM(ps.used_page_count) * 8 / 1024.0 AS DECIMAL(10, 2)) AS MB,
       MAX(ix.index_depth) AS DoSau
FROM sys.indexes AS i
JOIN sys.tables AS t ON t.object_id = i.object_id
JOIN sys.dm_db_partition_stats AS ps ON ps.object_id = i.object_id AND ps.index_id = i.index_id
CROSS APPLY (SELECT MAX(index_depth) AS index_depth
             FROM sys.dm_db_index_physical_stats(DB_ID(), i.object_id, i.index_id, NULL, 'LIMITED')) AS ix
WHERE t.name IN (N'HOA_DON', N'CHI_TIET_HOA_DON', N'LICH_SU_DIEM', N'HOI_VIEN', N'TH_CHI_TIEU_NGAY',
                 N'TH_DOANH_THU_NGAY', N'GOI_DA_MUA', N'TON_KHO', N'SAN_PHAM', N'GOI_DICH_VU',
                 N'CHECK_IN', N'LICH_HEN_PT')
GROUP BY t.name, i.name, i.type_desc, i.has_filter, i.filter_definition
ORDER BY t.name, i.type_desc, i.name;
GO
