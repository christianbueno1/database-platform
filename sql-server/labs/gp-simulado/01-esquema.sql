-- =============================================================================
-- Laboratorio GP simulado: 01 - Esquema
-- Crea la base ZFPGP con tablas que imitan a Dynamics GP (mismos nombres de
-- tablas y columnas) más dos tablas propias de la integración con EIKON.
--
-- ADVERTENCIA: BORRA Y RECREA ZFPGP. Solo para el entorno de práctica.
-- Uso: sqlcmd -S localhost,1433 -U sa -C -b -i 01-esquema.sql
-- =============================================================================
SET NOCOUNT ON;

-- Protección: solo se ejecuta en Developer Edition (tu Docker), nunca en producción.
-- SET NOEXEC ON hace que el resto del script se compile pero no se ejecute.
IF CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) NOT LIKE N'Developer%'
BEGIN
    RAISERROR('Este laboratorio solo se ejecuta en SQL Server Developer Edition. Abortando.', 16, 1);
    SET NOEXEC ON;
END
GO

IF DB_ID('ZFPGP') IS NOT NULL
BEGIN
    ALTER DATABASE ZFPGP SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE ZFPGP;
END
GO
CREATE DATABASE ZFPGP;
GO
USE ZFPGP;
GO

-- Nota: como en GP real, NO hay foreign keys entre tablas. Nada impide que un
-- número de documento quede distinto en la cabecera y en las líneas.
-- Los campos de texto son char (longitud fija, rellenados con espacios).

-- ---------------------------------------------------------------------------
-- RM00101: maestro de clientes
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.RM00101 (
    CUSTNMBR   char(15)  NOT NULL,                 -- código de cliente
    CUSTNAME   char(65)  NOT NULL DEFAULT '',      -- razón social / nombre
    CUSTCLAS   char(15)  NOT NULL DEFAULT '',      -- clase de cliente
    ADDRESS1   char(61)  NOT NULL DEFAULT '',
    CITY       char(35)  NOT NULL DEFAULT '',
    PHONE1     char(21)  NOT NULL DEFAULT '',
    TXRGNNUM   char(25)  NOT NULL DEFAULT '',      -- RUC / cédula / pasaporte
    USERDEF1   char(21)  NOT NULL DEFAULT '',      -- tipo identificación SRI: 04 RUC, 05 cédula, 06 pasaporte, 07 consumidor final
    INACTIVE   tinyint   NOT NULL DEFAULT 0,
    CREATDDT   datetime  NOT NULL DEFAULT CONVERT(date, GETDATE()),
    DEX_ROW_ID int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKRM00101 PRIMARY KEY CLUSTERED (CUSTNMBR)
);

-- ---------------------------------------------------------------------------
-- SY01200: direcciones de internet (correo) de clientes, proveedores, etc.
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.SY01200 (
    Master_Type char(3)   NOT NULL,                -- 'CUS' = cliente
    Master_ID   char(31)  NOT NULL,                -- CUSTNMBR
    ADRSCODE    char(15)  NOT NULL,                -- código de dirección ('PRIMARY')
    INET1       char(201) NOT NULL DEFAULT '',     -- correo electrónico
    DEX_ROW_ID  int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKSY01200 PRIMARY KEY CLUSTERED (Master_Type, Master_ID, ADRSCODE)
);

-- ---------------------------------------------------------------------------
-- IV00101: maestro de artículos / servicios
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.IV00101 (
    ITEMNMBR   char(31)  NOT NULL,
    ITEMDESC   char(101) NOT NULL DEFAULT '',
    ITMCLSCD   char(11)  NOT NULL DEFAULT '',
    CURRCOST   numeric(19,5) NOT NULL DEFAULT 0,
    DEX_ROW_ID int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKIV00101 PRIMARY KEY CLUSTERED (ITEMNMBR)
);

-- ---------------------------------------------------------------------------
-- SOP10100: cabecera de documentos de venta (en trabajo)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.SOP10100 (
    SOPTYPE    smallint  NOT NULL,                 -- 3 = factura, 4 = devolución
    SOPNUMBE   char(21)  NOT NULL,                 -- número: estab-ptoEmi-secuencial
    DOCID      char(15)  NOT NULL DEFAULT '',
    DOCDATE    datetime  NOT NULL,
    CUSTNMBR   char(15)  NOT NULL,
    CUSTNAME   char(65)  NOT NULL DEFAULT '',
    PRSTADCD   char(15)  NOT NULL DEFAULT 'PRIMARY',
    SUBTOTAL   numeric(19,5) NOT NULL DEFAULT 0,
    TAXAMNT    numeric(19,5) NOT NULL DEFAULT 0,
    DOCAMNT    numeric(19,5) NOT NULL DEFAULT 0,
    VOIDSTTS   smallint  NOT NULL DEFAULT 0,       -- 1 = anulado
    USER2ENT   char(15)  NOT NULL DEFAULT '',      -- usuario que ingresó el documento
    DEX_ROW_ID int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKSOP10100 PRIMARY KEY CLUSTERED (SOPTYPE, SOPNUMBE)
);

-- ---------------------------------------------------------------------------
-- SOP10200: líneas de documentos de venta
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.SOP10200 (
    SOPTYPE    smallint  NOT NULL,
    SOPNUMBE   char(21)  NOT NULL,
    LNITMSEQ   int       NOT NULL,                 -- GP numera de 16384 en 16384
    CMPNTSEQ   int       NOT NULL DEFAULT 0,
    ITEMNMBR   char(31)  NOT NULL,
    ITEMDESC   char(101) NOT NULL DEFAULT '',
    QUANTITY   numeric(19,5) NOT NULL,
    UNITPRCE   numeric(19,5) NOT NULL,
    XTNDPRCE   numeric(19,5) NOT NULL,             -- cantidad * precio
    TAXAMNT    numeric(19,5) NOT NULL DEFAULT 0,
    DEX_ROW_ID int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKSOP10200 PRIMARY KEY CLUSTERED (SOPTYPE, SOPNUMBE, LNITMSEQ, CMPNTSEQ)
);

-- ---------------------------------------------------------------------------
-- SOP10105: detalle de impuestos por documento / línea
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.SOP10105 (
    SOPTYPE    smallint  NOT NULL,
    SOPNUMBE   char(21)  NOT NULL,
    LNITMSEQ   int       NOT NULL,
    TAXDTLID   char(15)  NOT NULL,                 -- 'IVA15'
    STAXAMNT   numeric(19,5) NOT NULL,             -- valor del impuesto
    TAXDTSLS   numeric(19,5) NOT NULL,             -- base imponible
    DEX_ROW_ID int IDENTITY(1,1) NOT NULL,
    CONSTRAINT PKSOP10105 PRIMARY KEY CLUSTERED (SOPTYPE, SOPNUMBE, LNITMSEQ, TAXDTLID)
);

-- ---------------------------------------------------------------------------
-- Tablas PROPIAS (no son de GP): facturación electrónica / integración EIKON
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.ZFP_FE_Config (
    Id          tinyint      NOT NULL CONSTRAINT PK_ZFP_FE_Config PRIMARY KEY CHECK (Id = 1),
    Ambiente    char(1)      NOT NULL,             -- 1 pruebas, 2 producción
    RUC         char(13)     NOT NULL,
    RazonSocial varchar(300) NOT NULL,
    DirMatriz   varchar(300) NOT NULL
);

CREATE TABLE dbo.ZFP_FE_Documentos (
    Id                 int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ZFP_FE_Documentos PRIMARY KEY,
    SOPTYPE            smallint      NOT NULL,
    SOPNUMBE           char(21)      NOT NULL,
    Estado             varchar(15)   NOT NULL,     -- ENVIADO, AUTORIZADO, RECHAZADO
    ClaveAcceso        char(49)      NULL,
    XmlGenerado        xml           NULL,
    MensajeEikon       nvarchar(500) NULL,
    Intentos           int           NOT NULL DEFAULT 0,
    FechaCreacion      datetime2(0)  NOT NULL DEFAULT SYSDATETIME(),
    FechaActualizacion datetime2(0)  NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_ZFP_FE_Documentos UNIQUE (SOPTYPE, SOPNUMBE)
);
GO

PRINT 'Esquema ZFPGP creado.';
GO
