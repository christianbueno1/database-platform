-- =============================================================================
-- Laboratorio GP simulado: 03 - Procedimientos almacenados
--
--   zfp_FE_GenerarXml        Arma el XML de la factura (estructura SRI simplificada)
--                            y lo deja ENVIADO en ZFP_FE_Documentos.
--   zfp_EIKON_Procesar       SIMULA a EIKON: revisa los XML ENVIADOS y los marca
--                            AUTORIZADO (con clave de acceso) o RECHAZADO (con mensaje).
--   zfp_FE_EmitirPendientes  "Job" diario: genera el XML de las facturas que aún no
--                            se han enviado y llama a EIKON.
--
-- Como un SP heredado típico, zfp_FE_GenerarXml NO valida nada: toma los datos
-- tal como están en GP. Los errores los descubre "EIKON".
--
-- Uso: sqlcmd -S localhost,1433 -U sa -C -b -i 03-procedimientos.sql
-- =============================================================================
USE ZFPGP;
GO

CREATE OR ALTER PROCEDURE dbo.zfp_FE_GenerarXml
    @SOPNUMBE   char(21),
    @MostrarXml bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @num    varchar(21) = RTRIM(@SOPNUMBE),
            @estado varchar(15),
            @xml    xml;

    IF NOT EXISTS (SELECT 1 FROM dbo.SOP10100 WHERE SOPTYPE = 3 AND SOPNUMBE = @SOPNUMBE)
    BEGIN
        RAISERROR('La factura [%s] no existe en SOP10100.', 16, 1, @num);
        RETURN;
    END

    SELECT @estado = Estado
      FROM dbo.ZFP_FE_Documentos
     WHERE SOPTYPE = 3 AND SOPNUMBE = @SOPNUMBE;

    IF @estado = 'AUTORIZADO'
    BEGIN
        RAISERROR('La factura [%s] ya esta AUTORIZADA; no se puede reenviar.', 16, 1, @num);
        RETURN;
    END

    SELECT @xml = (
        SELECT
            'comprobante' AS [@id],
            '1.1.0'       AS [@version],
            (SELECT cfg.Ambiente                          AS ambiente,
                    '1'                                   AS tipoEmision,
                    cfg.RazonSocial                       AS razonSocial,
                    cfg.RUC                               AS ruc,
                    '01'                                  AS codDoc,
                    LEFT(RTRIM(h.SOPNUMBE), 3)            AS estab,
                    SUBSTRING(RTRIM(h.SOPNUMBE), 5, 3)    AS ptoEmi,
                    SUBSTRING(RTRIM(h.SOPNUMBE), 9, 20)   AS secuencial,
                    cfg.DirMatriz                         AS dirMatriz
             FOR XML PATH('infoTributaria'), TYPE),
            (SELECT CONVERT(char(10), h.DOCDATE, 103)     AS fechaEmision,       -- dd/mm/yyyy
                    RTRIM(c.USERDEF1)                     AS tipoIdentificacionComprador,
                    RTRIM(c.CUSTNAME)                     AS razonSocialComprador,
                    RTRIM(c.TXRGNNUM)                     AS identificacionComprador,
                    RTRIM(c.ADDRESS1)                     AS direccionComprador,
                    CAST(h.SUBTOTAL AS decimal(14,2))     AS totalSinImpuestos,
                    CAST(h.TAXAMNT  AS decimal(14,2))     AS totalIva,
                    CAST(h.DOCAMNT  AS decimal(14,2))     AS importeTotal,
                    'DOLAR'                               AS moneda
             FOR XML PATH('infoFactura'), TYPE),
            (SELECT (SELECT RTRIM(l.ITEMNMBR)                  AS codigoPrincipal,
                            RTRIM(l.ITEMDESC)                  AS descripcion,
                            CAST(l.QUANTITY AS decimal(14,2))  AS cantidad,
                            CAST(l.UNITPRCE AS decimal(14,2))  AS precioUnitario,
                            CAST(l.XTNDPRCE AS decimal(14,2))  AS precioTotalSinImpuesto
                       FROM dbo.SOP10200 l
                      WHERE l.SOPTYPE = h.SOPTYPE AND l.SOPNUMBE = h.SOPNUMBE
                      ORDER BY l.LNITMSEQ
                        FOR XML PATH('detalle'), TYPE)
             FOR XML PATH('detalles'), TYPE),
            (SELECT 'Email'         AS [campoAdicional/@nombre],
                    RTRIM(e.INET1)  AS [campoAdicional]
             FOR XML PATH('infoAdicional'), TYPE)
          FROM dbo.SOP10100 h
          JOIN dbo.RM00101 c       ON c.CUSTNMBR = h.CUSTNMBR
         CROSS JOIN dbo.ZFP_FE_Config cfg
          LEFT JOIN dbo.SY01200 e  ON e.Master_Type = 'CUS'
                                  AND e.Master_ID   = h.CUSTNMBR
                                  AND e.ADRSCODE    = h.PRSTADCD
         WHERE h.SOPTYPE = 3 AND h.SOPNUMBE = @SOPNUMBE
           FOR XML PATH('factura'), TYPE
    );

    IF @estado IS NULL
        INSERT dbo.ZFP_FE_Documentos (SOPTYPE, SOPNUMBE, Estado, XmlGenerado, Intentos)
        VALUES (3, @SOPNUMBE, 'ENVIADO', @xml, 1);
    ELSE
        UPDATE dbo.ZFP_FE_Documentos
           SET Estado             = 'ENVIADO',
               XmlGenerado        = @xml,
               MensajeEikon       = NULL,
               Intentos           = Intentos + 1,
               FechaActualizacion = SYSDATETIME()
         WHERE SOPTYPE = 3 AND SOPNUMBE = @SOPNUMBE;

    IF @MostrarXml = 1
        SELECT @xml AS XmlGenerado;

    PRINT 'Factura [' + @num + '] enviada a EIKON (simulado).';
END
GO

CREATE OR ALTER PROCEDURE dbo.zfp_EIKON_Procesar
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE d
       SET Estado       = CASE WHEN v.Error IS NULL THEN 'AUTORIZADO' ELSE 'RECHAZADO' END,
           MensajeEikon = ISNULL(v.Error, N'AUTORIZADO (simulado)'),
           -- Clave de acceso de 49 dígitos con la estructura del SRI (el dígito
           -- verificador final es ficticio: no calcula el módulo 11)
           ClaveAcceso  = CASE WHEN v.Error IS NULL THEN
                              REPLACE(x.fecha, '/', '') + '01' + x.ruc + x.amb + x.estab + x.pto + x.sec
                              + RIGHT('00000000' + CAST(ABS(CHECKSUM(NEWID())) % 100000000 AS varchar(8)), 8)
                              + '1' + '0'
                          END,
           FechaActualizacion = SYSDATETIME()
      FROM dbo.ZFP_FE_Documentos d
     CROSS APPLY (SELECT
            fecha = ISNULL(d.XmlGenerado.value('(/factura/infoFactura/fechaEmision)[1]',                'varchar(10)'),  ''),
            ruc   = ISNULL(d.XmlGenerado.value('(/factura/infoTributaria/ruc)[1]',                      'varchar(13)'),  ''),
            amb   = ISNULL(d.XmlGenerado.value('(/factura/infoTributaria/ambiente)[1]',                 'varchar(1)'),   ''),
            estab = ISNULL(d.XmlGenerado.value('(/factura/infoTributaria/estab)[1]',                    'varchar(3)'),   ''),
            pto   = ISNULL(d.XmlGenerado.value('(/factura/infoTributaria/ptoEmi)[1]',                   'varchar(3)'),   ''),
            sec   = ISNULL(d.XmlGenerado.value('(/factura/infoTributaria/secuencial)[1]',               'varchar(30)'),  ''),
            tipo  = ISNULL(d.XmlGenerado.value('(/factura/infoFactura/tipoIdentificacionComprador)[1]', 'varchar(10)'),  ''),
            ident = ISNULL(d.XmlGenerado.value('(/factura/infoFactura/identificacionComprador)[1]',     'varchar(30)'),  ''),
            dir   = ISNULL(d.XmlGenerado.value('(/factura/infoFactura/direccionComprador)[1]',          'varchar(300)'), ''),
            email = ISNULL(d.XmlGenerado.value('(/factura/infoAdicional/campoAdicional[@nombre="Email"])[1]', 'varchar(300)'), '')
     ) x
     CROSS APPLY (SELECT Error = CASE
            WHEN d.XmlGenerado IS NULL
                THEN N'[EIKON-SIM] XML vacio: no se pudo generar el comprobante.'
            WHEN LEN(x.sec) <> 9 OR x.sec LIKE '%[^0-9]%'
                THEN N'[EIKON-SIM] Secuencial invalido "' + x.sec + N'": debe tener 9 digitos.'
            WHEN x.tipo NOT IN ('04', '05', '06', '07', '08')
                THEN N'[EIKON-SIM] tipoIdentificacionComprador vacio o invalido "' + x.tipo + N'".'
            WHEN x.tipo = '04' AND (DATALENGTH(x.ident) <> 13 OR x.ident LIKE '%[^0-9]%' OR RIGHT(x.ident, 3) <> '001')
                THEN N'[EIKON-SIM] identificacionComprador "' + x.ident + N'" no es un RUC valido (tipo 04: 13 digitos terminados en 001).'
            WHEN x.tipo = '05' AND (DATALENGTH(x.ident) <> 10 OR x.ident LIKE '%[^0-9]%')
                THEN N'[EIKON-SIM] identificacionComprador "' + x.ident + N'" no es una cedula valida (tipo 05: 10 digitos).'
            WHEN LTRIM(x.dir) = ''
                THEN N'[EIKON-SIM] direccionComprador es obligatoria.'
            WHEN x.email NOT LIKE '%_@_%._%' OR x.email LIKE '% %'
                THEN N'[EIKON-SIM] Correo del comprador invalido "' + x.email + N'".'
          END) v
     WHERE d.Estado = 'ENVIADO';

    PRINT 'EIKON (simulado): ' + CAST(@@ROWCOUNT AS varchar(10)) + ' documento(s) procesado(s).';
END
GO

CREATE OR ALTER PROCEDURE dbo.zfp_FE_EmitirPendientes
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @n char(21);

    DECLARE pend CURSOR LOCAL FAST_FORWARD FOR
        SELECT h.SOPNUMBE
          FROM dbo.SOP10100 h
         WHERE h.SOPTYPE = 3
           AND h.VOIDSTTS = 0
           AND NOT EXISTS (SELECT 1 FROM dbo.ZFP_FE_Documentos d
                            WHERE d.SOPTYPE = h.SOPTYPE AND d.SOPNUMBE = h.SOPNUMBE)
         ORDER BY h.SOPNUMBE;

    OPEN pend;
    FETCH NEXT FROM pend INTO @n;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.zfp_FE_GenerarXml @SOPNUMBE = @n, @MostrarXml = 0;
        FETCH NEXT FROM pend INTO @n;
    END
    CLOSE pend;
    DEALLOCATE pend;

    EXEC dbo.zfp_EIKON_Procesar;
END
GO

PRINT 'Procedimientos de ZFPGP creados.';
GO
