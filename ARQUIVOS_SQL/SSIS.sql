
-- começo 
INSERT INTO bazar.BatchLoad (LoadSource, FileName, TotalRows, Status)
VALUES ('Amazon','amazon-orders-2025-09-28.csv', 0, 'LOADING');

SELECT SCOPE_IDENTITY() AS NewBatchId; -- pega o BatchId


-- ...


UPDATE bazar.BatchLoad
SET TotalRows = 300, Status = 'LOADED'
WHERE BatchId = 12;

EXEC bazar.usp_ProcessMarketPlaceBatch @BatchId = ?