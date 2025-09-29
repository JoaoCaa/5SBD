-- criando esquema
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'bazar')
    EXEC('CREATE SCHEMA bazar');

-- Criando as tabelas
-- Clientes
IF OBJECT_ID('bazar.Clientes') IS NULL
BEGIN
CREATE TABLE bazar.Clientes (
    ClienteId INT IDENTITY(1,1) PRIMARY KEY,
    Nome NVARCHAR(250),
    Email NVARCHAR(250),
    CPF VARCHAR(20),
    Telefone NVARCHAR(50),
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Clientes_CPF UNIQUE (CPF) WHERE (CPF IS NOT NULL AND CPF <> ''),
    CONSTRAINT UQ_Clientes_Email UNIQUE (Email) WHERE (Email IS NOT NULL AND Email <> '')
);
END

-- Produtos
IF OBJECT_ID('bazar.Produtos') IS NULL
BEGIN
CREATE TABLE bazar.Produtos (
    ProdutoId INT IDENTITY(1,1) PRIMARY KEY,
    SKU NVARCHAR(100) NOT NULL,
    Nome NVARCHAR(500),
    IOSS_Number NVARCHAR(100),
    Currency NVARCHAR(10),
    Price DECIMAL(18,4),
    EstoqueAtual INT DEFAULT 0,
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Produtos_SKU UNIQUE (SKU)
);
END

-- Pedidos
IF OBJECT_ID('bazar.Pedidos') IS NULL
BEGIN
CREATE TABLE bazar.Pedidos (
    PedidoId INT IDENTITY(1,1) PRIMARY KEY,
    MarketplaceOrderId NVARCHAR(200) NOT NULL,
    Marketplace NVARCHAR(100) NOT NULL,
    ClienteId INT NOT NULL,
    PurchaseDate DATETIME2,
    PaymentsDate DATETIME2,
    TotalValor DECIMAL(18,4) DEFAULT 0,
    Currency NVARCHAR(10),
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Pedidos_MarketplaceOrder UNIQUE (Marketplace, MarketplaceOrderId),
    CONSTRAINT FK_Pedidos_Clientes FOREIGN KEY (ClienteId) REFERENCES bazar.Clientes(ClienteId)
);
END

-- Itens de Pedido
IF OBJECT_ID('bazar.ItensPedido') IS NULL
BEGIN
CREATE TABLE bazar.ItensPedido (
    ItemPedidoId INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId INT NOT NULL,
    OrderItemMarketplaceId NVARCHAR(200) NOT NULL, -- a ideia é usar order-item-id do marketplace para facilitar a identificação da origem
    ProdutoId INT NOT NULL,
    SKU NVARCHAR(100),
    NomeProduto NVARCHAR(500),
    Quantidade INT,
    PrecoUnitario DECIMAL(18,4),
    Currency NVARCHAR(10),
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_ItensPedido_MarketplaceItem UNIQUE (OrderItemMarketplaceId, PedidoId),
    CONSTRAINT FK_ItensPedido_Pedido FOREIGN KEY (PedidoId) REFERENCES bazar.Pedidos(PedidoId),
    CONSTRAINT FK_ItensPedido_Produto FOREIGN KEY (ProdutoId) REFERENCES bazar.Produtos(ProdutoId)
);
END

-- Movimentações de Estoque (registro das saídas/entradas) ou (log)
IF OBJECT_ID('bazar.StockMovements') IS NULL
BEGIN
CREATE TABLE bazar.StockMovements (
    MovementId INT IDENTITY(1,1) PRIMARY KEY,
    ProdutoId INT NOT NULL,
    PedidoId INT NULL,
    Quantidade INT NOT NULL,
    TipoMov NVARCHAR(20) NOT NULL, -- 'OUT' | 'IN' | 'ADJUST' (saida entrada ou ajuste) 
    PreviaEstoque INT,
    NovoEstoque INT,
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_StockMovements_Produto FOREIGN KEY (ProdutoId) REFERENCES bazar.Produtos(ProdutoId),
    CONSTRAINT FK_StockMovements_Pedido FOREIGN KEY (PedidoId) REFERENCES bazar.Pedidos(PedidoId)
);
END

-- Pedidos de Reposição (quando falta estoque)
IF OBJECT_ID('bazar.PurchaseRequests') IS NULL
BEGIN
CREATE TABLE bazar.PurchaseRequests (
    PurchaseRequestId INT IDENTITY(1,1) PRIMARY KEY,
    ProdutoId INT NOT NULL,
    SKU NVARCHAR(100),
    Quantidade INT NOT NULL,
    Motivo NVARCHAR(500),
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    Processed BIT DEFAULT 0,
    CONSTRAINT FK_PurchaseRequests_Produto FOREIGN KEY (ProdutoId) REFERENCES bazar.Produtos(ProdutoId)
);
END

-- Log de processamento (controle de processos, garantia que não houve erros)
IF OBJECT_ID('bazar.BatchLoad') IS NULL
BEGIN
CREATE TABLE bazar.BatchLoad (
    BatchId INT IDENTITY(1,1) PRIMARY KEY,
    LoadSource NVARCHAR(100), -- Marketplace
    FileName NVARCHAR(500),
    TotalRows INT,
    ProcessedRows INT DEFAULT 0,
    Status NVARCHAR(50) DEFAULT 'LOADED', -- LOADED | PROCESSING | COMPLETED | ERROR
    CreatedAt DATETIME2 DEFAULT SYSUTCDATETIME(),
    ProcessedAt DATETIME2 NULL,
    ErrorMessage NVARCHAR(MAX) NULL
);
END
