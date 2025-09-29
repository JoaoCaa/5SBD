IF OBJECT_ID('bazar.usp_InsertOrUpdateItemPedido') IS NOT NULL
    DROP PROCEDURE bazar.usp_InsertOrUpdateItemPedido;
GO
CREATE PROCEDURE bazar.usp_InsertOrUpdateItemPedido
    @PedidoId INT,
    @OrderItemMarketplaceId NVARCHAR(200),
    @ProdutoId INT,
    @SKU NVARCHAR(100),
    @NomeProduto NVARCHAR(500),
    @Quantidade INT,
    @PrecoUnitario DECIMAL(18,4),
    @Currency NVARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM bazar.ItensPedido WHERE OrderItemMarketplaceId = @OrderItemMarketplaceId AND PedidoId = @PedidoId)
    BEGIN
        UPDATE bazar.ItensPedido
        SET ProdutoId = @ProdutoId,
            SKU = @SKU,
            NomeProduto = @NomeProduto,
            Quantidade = @Quantidade,
            PrecoUnitario = @PrecoUnitario,
            Currency = @Currency
        WHERE OrderItemMarketplaceId = @OrderItemMarketplaceId AND PedidoId = @PedidoId;
    END
    ELSE
    BEGIN
        INSERT INTO bazar.ItensPedido (PedidoId, OrderItemMarketplaceId, ProdutoId, SKU, NomeProduto, Quantidade, PrecoUnitario, Currency)
        VALUES (@PedidoId, @OrderItemMarketplaceId, @ProdutoId, @SKU, @NomeProduto, @Quantidade, @PrecoUnitario, @Currency);
    END
END;
GO
