-- Procedure orquestradora
IF OBJECT_ID('bazar.usp_ProcessMarketPlaceBatch') IS NOT NULL
    DROP PROCEDURE bazar.usp_ProcessMarketPlaceBatch;
GO

CREATE PROCEDURE bazar.usp_ProcessMarketPlaceBatch
    @BatchId INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @StartTime DATETIME2 = SYSUTCDATETIME();
    BEGIN TRY
        -- marca processando
        UPDATE bazar.BatchLoad
        SET Status = 'PROCESSING'
        WHERE BatchId = @BatchId;

        -- cursor para pedidos distintos (order_id + marketplace)
        DECLARE order_cursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT order_id, Marketplace
        FROM bazar.Stg_MarketplaceOrders
        WHERE BatchId = @BatchId;

        DECLARE @order_id NVARCHAR(200);
        DECLARE @marketplace NVARCHAR(100);

        OPEN order_cursor;
        FETCH NEXT FROM order_cursor INTO @order_id, @marketplace;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            BEGIN TRY
                BEGIN TRANSACTION;

                -- 1) Upsert cliente usando a primeira linha do pedido
                DECLARE @buyer_email NVARCHAR(250), @buyer_name NVARCHAR(250), @cpf NVARCHAR(50), @buyer_phone NVARCHAR(100);
                SELECT TOP 1
                    @buyer_email = buyer_email,
                    @buyer_name = buyer_name,
                    @cpf = cpf,
                    @buyer_phone = buyer_phone
                FROM bazar.Stg_MarketplaceOrders
                WHERE BatchId = @BatchId AND order_id = @order_id AND Marketplace = @marketplace;

                DECLARE @ClienteId INT;
                EXEC bazar.usp_UpsertCliente
                    @CPF = @cpf,
                    @Email = @buyer_email,
                    @Nome = @buyer_name,
                    @Telefone = @buyer_phone,
                    @OutClienteId = @ClienteId OUTPUT;

                -- 2) Criar / obter pedido
                DECLARE @PedidoId INT;
                EXEC bazar.usp_CreateOrGetPedido
                    @Marketplace = @marketplace,
                    @MarketplaceOrderId = @order_id,
                    @ClienteId = @ClienteId,
                    @PurchaseDate = (SELECT TOP 1 purchase_date FROM bazar.Stg_MarketplaceOrders WHERE BatchId = @BatchId AND order_id = @order_id),
                    @PaymentsDate = (SELECT TOP 1 payments_date FROM bazar.Stg_MarketplaceOrders WHERE BatchId = @BatchId AND order_id = @order_id),
                    @OutPedidoId = @PedidoId OUTPUT;

                -- 3) Inserir itens (cada linha de Stg é um item)
                DECLARE items_cursor CURSOR LOCAL FOR
                SELECT order_item_id, sku, product_name, quantity_purchased, item_price, currency
                FROM bazar.Stg_MarketplaceOrders
                WHERE BatchId = @BatchId AND order_id = @order_id AND Marketplace = @marketplace
                ORDER BY order_item_id;

                DECLARE @order_item_id NVARCHAR(200), @sku NVARCHAR(100), @product_name NVARCHAR(500);
                DECLARE @quantity_purchased INT; DECLARE @item_price DECIMAL(18,4); DECLARE @currency NVARCHAR(10);

                OPEN items_cursor;
                FETCH NEXT FROM items_cursor INTO @order_item_id, @sku, @product_name, @quantity_purchased, @item_price, @currency;
                WHILE @@FETCH_STATUS = 0
                BEGIN
                    DECLARE @ProdutoId INT;
                    EXEC bazar.usp_UpsertProduto
                        @SKU = @sku,
                        @Nome = @product_name,
                        @IOSS = (SELECT TOP 1 ioss_number FROM bazar.Stg_MarketplaceOrders WHERE BatchId=@BatchId AND order_id=@order_id AND order_item_id=@order_item_id),
                        @Currency = @currency,
                        @Price = @item_price,
                        @OutProdutoId = @ProdutoId OUTPUT;

                    -- inserir item do pedido
                    EXEC bazar.usp_InsertOrUpdateItemPedido
                        @PedidoId = @PedidoId,
                        @OrderItemMarketplaceId = @order_item_id,
                        @ProdutoId = @ProdutoId,
                        @SKU = @sku,
                        @NomeProduto = @product_name,
                        @Quantidade = @quantity_purchased,
                        @PrecoUnitario = @item_price,
                        @Currency = @currency;

                    FETCH NEXT FROM items_cursor INTO @order_item_id, @sku, @product_name, @quantity_purchased, @item_price, @currency;
                END
                CLOSE items_cursor; DEALLOCATE items_cursor;

                -- 4) Atualiza Total do pedido
                UPDATE p
                SET TotalValor = ip.Total
                FROM bazar.Pedidos p
                INNER JOIN (
                    SELECT PedidoId, SUM(Quantidade * PrecoUnitario) AS Total
                    FROM bazar.ItensPedido
                    WHERE PedidoId = @PedidoId
                    GROUP BY PedidoId
                ) ip ON p.PedidoId = ip.PedidoId
                WHERE p.PedidoId = @PedidoId;

                -- 5) Tenta atender o pedido por completo (verificar estoque)
                DECLARE @CanFulfill BIT = 1;

                -- verifica cada item estoque
                SELECT @CanFulfill = CASE WHEN EXISTS (
                    SELECT 1
                    FROM bazar.ItensPedido it
                    JOIN bazar.Produtos pr ON it.ProdutoId = pr.ProdutoId
                    WHERE it.PedidoId = @PedidoId AND pr.EstoqueAtual < it.Quantidade
                ) THEN 0 ELSE 1 END;

                IF @CanFulfill = 1
                BEGIN
                    -- debitar todo item e registrar movimentação
                    INSERT INTO bazar.StockMovements (ProdutoId, PedidoId, Quantidade, TipoMov, PreviaEstoque, NovoEstoque)
                    SELECT p.ProdutoId, @PedidoId, -it.Quantidade, 'OUT',
                           p.EstoqueAtual,
                           p.EstoqueAtual - it.Quantidade
                    FROM bazar.ItensPedido it
                    JOIN bazar.Produtos p ON it.ProdutoId = p.ProdutoId
                    WHERE it.PedidoId = @PedidoId;

                    -- atualizar estoques
                    UPDATE p
                    SET p.EstoqueAtual = p.EstoqueAtual - it.Quantidade
                    FROM bazar.Produtos p
                    JOIN bazar.ItensPedido it ON p.ProdutoId = it.ProdutoId
                    WHERE it.PedidoId = @PedidoId;
                END
                ELSE
                BEGIN
                    -- registrar itens faltantes em PurchaseRequests
                    INSERT INTO bazar.PurchaseRequests (ProdutoId, SKU, Quantidade, Motivo)
                    SELECT p.ProdutoId, p.SKU,
                           (it.Quantidade - CASE WHEN p.EstoqueAtual IS NULL THEN 0 ELSE p.EstoqueAtual END),
                           CONCAT('Falta estoque para pedido ', @order_id)
                    FROM bazar.ItensPedido it
                    JOIN bazar.Produtos p ON it.ProdutoId = p.ProdutoId
                    WHERE it.PedidoId = @PedidoId
                      AND p.EstoqueAtual < it.Quantidade;
                END;

                COMMIT TRANSACTION;
            END TRY
            BEGIN CATCH
                IF XACT_STATE() <> 0
                    ROLLBACK TRANSACTION;
                -- registra erro no BatchLoad 
                UPDATE bazar.BatchLoad
                SET Status = 'ERROR',
                    ErrorMessage = CONCAT(ISNULL(ErrorMessage,''), CHAR(13), 'Pedido ', @order_id, ' erro: ', ERROR_MESSAGE())
                WHERE BatchId = @BatchId;
            END CATCH;

            FETCH NEXT FROM order_cursor INTO @order_id, @marketplace;
        END

        CLOSE order_cursor; DEALLOCATE order_cursor;

        -- Marca batch como completado e atualiza ProcessedRows
        UPDATE bazar.BatchLoad
        SET Status = 'COMPLETED',
            ProcessedAt = SYSUTCDATETIME(),
            ProcessedRows = (SELECT COUNT(1) FROM bazar.Stg_MarketplaceOrders WHERE BatchId = @BatchId)
        WHERE BatchId = @BatchId;
    END TRY
    BEGIN CATCH
        UPDATE bazar.BatchLoad
        SET Status = 'ERROR',
            ErrorMessage = ERROR_MESSAGE()
        WHERE BatchId = @BatchId;
        THROW;
    END CATCH;
END;
GO
