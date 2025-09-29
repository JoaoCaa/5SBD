IF OBJECT_ID('bazar.usp_CreateOrGetPedido') IS NOT NULL
    DROP PROCEDURE bazar.usp_CreateOrGetPedido;
GO
CREATE PROCEDURE bazar.usp_CreateOrGetPedido
    @Marketplace NVARCHAR(100),
    @MarketplaceOrderId NVARCHAR(200),
    @ClienteId INT,
    @PurchaseDate DATETIME2 = NULL,
    @PaymentsDate DATETIME2 = NULL,
    @OutPedidoId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 @OutPedidoId = PedidoId
    FROM bazar.Pedidos
    WHERE Marketplace = @Marketplace AND MarketplaceOrderId = @MarketplaceOrderId;

    IF @OutPedidoId IS NULL
    BEGIN
        INSERT INTO bazar.Pedidos (MarketplaceOrderId, Marketplace, ClienteId, PurchaseDate, PaymentsDate, Currency, TotalValor)
        VALUES (@MarketplaceOrderId, @Marketplace, @ClienteId, @PurchaseDate, @PaymentsDate, NULL, 0);
        SET @OutPedidoId = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        -- update de datas se for nulo
        UPDATE bazar.Pedidos
        SET PurchaseDate = COALESCE(PurchaseDate, @PurchaseDate),
            PaymentsDate = COALESCE(PaymentsDate, @PaymentsDate),
            ClienteId = COALESCE(ClienteId, @ClienteId)
        WHERE PedidoId = @OutPedidoId;
    END
END;
GO
