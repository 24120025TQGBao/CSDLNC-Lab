SET NOCOUNT ON;
SELECT t.name AS Bang, i.name AS ClusteredIndex,
       STUFF((SELECT ', ' + c.name FROM sys.index_columns AS ic JOIN sys.columns AS c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
              WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0 ORDER BY ic.key_ordinal
              FOR XML PATH('')), 1, 2, '') AS CotKhoa,
       s.record_count AS SoDong, s.page_count AS SoTrangLa, s.index_depth AS SoTang,
       CAST(s.avg_record_size_in_bytes AS DECIMAL(8,1)) AS ByteMoiDong,
       CAST(s.avg_page_space_used_in_percent AS DECIMAL(5,1)) AS PhanTramDayTrang,
       CAST(s.avg_fragmentation_in_percent AS DECIMAL(5,2)) AS PhanTramPhanManh
FROM sys.tables AS t
JOIN sys.indexes AS i ON i.object_id = t.object_id AND i.index_id = 1
CROSS APPLY sys.dm_db_index_physical_stats(DB_ID(), t.object_id, 1, NULL, 'SAMPLED') AS s
WHERE t.name IN (N'HOI_VIEN', N'HOA_DON', N'CHI_TIET_HOA_DON', N'GOI_DA_MUA', N'LICH_SU_DIEM',
                 N'TH_CHI_TIEU_NGAY', N'TH_DOANH_THU_NGAY', N'TON_KHO', N'SAN_PHAM')
  AND s.index_level = 0
ORDER BY s.page_count DESC;
GO
