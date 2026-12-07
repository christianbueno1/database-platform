-- =============================================================================
-- Laboratorio GP simulado: 02 - Datos de ejemplo
-- Clientes, servicios y facturas. Algunos datos traen errores A PROPÓSITO
-- (son los casos de soporte del README). Todos los RUC/cédulas son ficticios.
--
-- Uso: sqlcmd -S localhost,1433 -U sa -C -b -i 02-datos.sql
-- =============================================================================
USE ZFPGP;
GO
SET NOCOUNT ON;

-- Empresa emisora (ficticia)
INSERT dbo.ZFP_FE_Config (Id, Ambiente, RUC, RazonSocial, DirMatriz)
VALUES (1, '1', '0990000000001', 'ZONA FRANCA DE PRACTICA S.A.', 'Km 1 Via a la Costa, Guayaquil');

-- ---------------------------------------------------------------------------
-- Clientes (fechas en formato yyyymmdd: no depende del idioma del servidor)
-- ---------------------------------------------------------------------------
INSERT dbo.RM00101 (CUSTNMBR, CUSTNAME, CUSTCLAS, ADDRESS1, CITY, PHONE1, TXRGNNUM, USERDEF1, CREATDDT) VALUES
('C0001', 'COMERCIAL ANDINA S.A.',         'EMPRESA', 'Av. 9 de Octubre 100',          'GUAYAQUIL', '042000001',  '0990011223001',  '04', '20250310'),
('C0002', 'MARIA FERNANDA LOPEZ',          'PERSONA', 'Cdla. Kennedy Mz 5 V 3',        'GUAYAQUIL', '0991000002', '0912345678',     '05', '20250621'),
('C0003', 'IMPORTADORA DEL PACIFICO S.A.', 'EMPRESA', 'Av. Juan Tanca Marengo km 2',   'GUAYAQUIL', '042000003',  '099876543001',   '04', '20261201'),
('C0004', 'LOGISTICA RAPIDA CIA. LTDA.',   'EMPRESA', 'Parque Industrial Inmaconsa',   'GUAYAQUIL', '042000004',  '0992233445001',  '',   '20261202'),
('C0005', 'TRANSPORTES EL CONDOR S.A.',    'EMPRESA', 'Via Daule km 10',               'GUAYAQUIL', '042000005',  '0991122334001',  '04', '20261202'),
('C0006', 'AGROEXPORT SUR S.A.',           'EMPRESA', 'Av. Las Americas 500',          'GUAYAQUIL', '042000006',  ' 0995566778001', '04', '20261203'),
('C0007', 'CARLOS MENDOZA RUIZ',           'PERSONA', 'Urb. La Joya Etapa Esmeralda',  'DAULE',     '0991000007', '0923456789',     '04', '20261203'),
('C0008', 'NAVIERA COSTA AZUL S.A.',       'EMPRESA', '',                              'GUAYAQUIL', '042000008',  '0997788990001',  '04', '20261204');

-- Correos (C0005 no tiene correo registrado)
INSERT dbo.SY01200 (Master_Type, Master_ID, ADRSCODE, INET1) VALUES
('CUS', 'C0001', 'PRIMARY', 'compras@andina.example'),
('CUS', 'C0002', 'PRIMARY', 'mflopez@correo.example'),
('CUS', 'C0003', 'PRIMARY', 'contabilidad@pacifico.example'),
('CUS', 'C0004', 'PRIMARY', 'facturas@lograpida.example'),
('CUS', 'C0006', 'PRIMARY', 'admin@agroexportsur.example'),
('CUS', 'C0007', 'PRIMARY', 'cmendoza@correo.example'),
('CUS', 'C0008', 'PRIMARY', 'facturacion@costaazul');

-- ---------------------------------------------------------------------------
-- Servicios
-- ---------------------------------------------------------------------------
INSERT dbo.IV00101 (ITEMNMBR, ITEMDESC, ITMCLSCD) VALUES
('SRV-ALMACENAJE', 'Servicio de almacenaje por dia',   'SERVICIOS'),
('SRV-MANIPULEO',  'Manipuleo de carga',               'SERVICIOS'),
('SRV-BASCULA',    'Servicio de pesaje en bascula',    'SERVICIOS'),
('SRV-CREDENCIAL', 'Emision de credencial de ingreso', 'SERVICIOS');

-- ---------------------------------------------------------------------------
-- Facturas: cabeceras
-- ---------------------------------------------------------------------------
INSERT dbo.SOP10100 (SOPTYPE, SOPNUMBE, DOCID, DOCDATE, CUSTNMBR, CUSTNAME, USER2ENT)
SELECT 3, v.num, 'FACT', v.fecha, c.CUSTNMBR, c.CUSTNAME, v.usuario
FROM (VALUES
    ('001-001-000000120',  '20261128', 'C0001', 'mrodriguez'),
    ('001-001-000000121',  '20261128', 'C0002', 'mrodriguez'),
    ('001-001-000000122',  '20261129', 'C0001', 'jperez'),
    ('001-001-000000123',  '20261130', 'C0002', 'jperez'),
    ('001-001-000000124',  '20261202', 'C0001', 'jperez'),
    ('001-001-000000125.', '20261202', 'C0002', 'jperez'),
    ('001-001-000000126',  '20261203', 'C0003', 'mrodriguez'),
    ('001-001-000000127',  '20261203', 'C0004', 'mrodriguez'),
    ('001-001-000000128',  '20261203', 'C0005', 'jperez'),
    ('001-001-000000129',  '20261204', 'C0006', 'jperez'),
    ('001-001-000000130',  '20261204', 'C0007', 'mrodriguez'),
    ('001-001-000000131',  '20261205', 'C0008', 'mrodriguez')
) v(num, fecha, cliente, usuario)
JOIN dbo.RM00101 c ON c.CUSTNMBR = v.cliente;

-- ---------------------------------------------------------------------------
-- Facturas: líneas
-- ---------------------------------------------------------------------------
INSERT dbo.SOP10200 (SOPTYPE, SOPNUMBE, LNITMSEQ, ITEMNMBR, ITEMDESC, QUANTITY, UNITPRCE, XTNDPRCE)
SELECT 3, v.num, v.seq, i.ITEMNMBR, i.ITEMDESC, v.cant, v.precio, v.cant * v.precio
FROM (VALUES
    ('001-001-000000120',  16384, 'SRV-ALMACENAJE', 10, 25.00),
    ('001-001-000000120',  32768, 'SRV-MANIPULEO',   2, 80.00),
    ('001-001-000000121',  16384, 'SRV-CREDENCIAL',  1, 15.00),
    ('001-001-000000122',  16384, 'SRV-BASCULA',     4, 12.50),
    ('001-001-000000123',  16384, 'SRV-CREDENCIAL',  2, 15.00),
    ('001-001-000000124',  16384, 'SRV-ALMACENAJE',  5, 25.00),
    ('001-001-000000124',  32768, 'SRV-BASCULA',     2, 12.50),
    ('001-001-000000125.', 16384, 'SRV-CREDENCIAL',  1, 15.00),
    ('001-001-000000126',  16384, 'SRV-ALMACENAJE', 20, 25.00),
    ('001-001-000000126',  32768, 'SRV-MANIPULEO',   3, 80.00),
    ('001-001-000000127',  16384, 'SRV-BASCULA',     6, 12.50),
    ('001-001-000000128',  16384, 'SRV-MANIPULEO',   1, 80.00),
    ('001-001-000000129',  16384, 'SRV-ALMACENAJE', 15, 25.00),
    ('001-001-000000130',  16384, 'SRV-CREDENCIAL',  1, 15.00),
    ('001-001-000000131',  16384, 'SRV-ALMACENAJE',  8, 25.00),
    ('001-001-000000131',  32768, 'SRV-BASCULA',     3, 12.50)
) v(num, seq, item, cant, precio)
JOIN dbo.IV00101 i ON i.ITEMNMBR = v.item;

-- IVA 15 % por línea
UPDATE dbo.SOP10200 SET TAXAMNT = ROUND(XTNDPRCE * 0.15, 2);

INSERT dbo.SOP10105 (SOPTYPE, SOPNUMBE, LNITMSEQ, TAXDTLID, STAXAMNT, TAXDTSLS)
SELECT SOPTYPE, SOPNUMBE, LNITMSEQ, 'IVA15', TAXAMNT, XTNDPRCE
FROM dbo.SOP10200;

-- Totales de cabecera
UPDATE h
   SET SUBTOTAL = t.sub,
       TAXAMNT  = t.iva,
       DOCAMNT  = t.sub + t.iva
  FROM dbo.SOP10100 h
  JOIN (SELECT SOPTYPE, SOPNUMBE, SUM(XTNDPRCE) AS sub, SUM(TAXAMNT) AS iva
          FROM dbo.SOP10200
         GROUP BY SOPTYPE, SOPNUMBE) t
    ON t.SOPTYPE = h.SOPTYPE AND t.SOPNUMBE = h.SOPNUMBE;
GO

PRINT 'Datos de ejemplo cargados en ZFPGP.';
GO
