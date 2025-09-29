IF OBJECT_ID('bazar.usp_UpsertProduto') IS NOT NULL
    DROP PROCEDURE bazar.usp_UpsertProduto;
GO
CREATE PROCEDURE bazar.usp_UpsertProduto
    @SKU NVARCHAR(100),
    @Nome NVARCHAR(500),
    @IOSS NVARCHAR(200) = NULL,
    @Currency NVARCHAR(10) = NULL,
    @Price DECIMAL(18,4) = NULL,
    @OutProdutoId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 @OutProdutoId = ProdutoId FROM bazar.Produtos WHERE SKU = @SKU;

    IF @OutProdutoId IS NULL
    BEGIN
        INSERT INTO bazar.Produtos (SKU, Nome, IOSS_Number, Currency, Price, EstoqueAtual)
        VALUES (@SKU, @Nome, @IOSS, @Currency, @Price, 0);
        SET @OutProdutoId = SCOPE_IDENTITY();
    END
    ELSE
    BEGIN
        -- opcional: atualiza nome/preço/ioss quando fornecidos
        UPDATE bazar.Produtos
        SET Nome = CASE WHEN ISNULL(@Nome,'') <> '' THEN @Nome ELSE Nome END,
            IOSS_Number = COALESCE(NULLIF(@IOSS,''), IOSS_Number),
            Currency = COALESCE(NULLIF(@Currency,''), Currency),
            Price = COALESCE(@Price, Price)
        WHERE ProdutoId = @OutProdutoId;
    END
END;
GO
