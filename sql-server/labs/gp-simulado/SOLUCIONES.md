# Soluciones del laboratorio GP simulado

Intenta primero resolver los tickets por tu cuenta.

---

## Ticket 1: factura con punto al final

### Diagnóstico (con `soporte_ro`)

```sql
USE ZFPGP;

-- Con = no aparece: el número real tiene un punto al final
SELECT * FROM dbo.SOP10100 WHERE SOPNUMBE = '001-001-000000125';        -- 0 filas

SELECT '[' + RTRIM(SOPNUMBE) + ']' AS visible,
       LEN(SOPNUMBE)               AS len,      -- ignora los espacios finales
       DATALENGTH(SOPNUMBE)        AS bytes,    -- char(21): siempre 21
       USER2ENT, DOCDATE
FROM dbo.SOP10100
WHERE SOPNUMBE LIKE '%125%';                                             -- [001-001-000000125.]

-- El rechazo de EIKON
SELECT Estado, MensajeEikon FROM dbo.ZFP_FE_Documentos WHERE SOPNUMBE LIKE '%125%';
```

**¿En qué tablas vive ese número?** Busca todas las tablas que tengan la columna `SOPNUMBE`.
Este script es reutilizable y vale la pena guardarlo en `scripts/`:

```sql
DECLARE @valor char(21) = '001-001-000000125.';
DECLARE @sql nvarchar(max) = N'';

SELECT @sql += N'SELECT ''' + t.name + N''' AS tabla, COUNT(*) AS filas FROM dbo.'
             + QUOTENAME(t.name) + N' WHERE SOPNUMBE = @v UNION ALL '
FROM sys.tables t
JOIN sys.columns c ON c.object_id = t.object_id
WHERE c.name = 'SOPNUMBE';

SET @sql = LEFT(@sql, LEN(@sql) - 10);   -- quita el último ' UNION ALL'
EXEC sp_executesql @sql, N'@v char(21)', @v = @valor;
```

Resultado esperado: aparece en `SOP10100`, `SOP10200`, `SOP10105` y `ZFP_FE_Documentos`.

Comprueba también que el número **correcto** no exista ya. Ejecuta el mismo script con
`@valor = '001-001-000000125'`: todas las tablas deben devolver 0.

### Corrección (con `sa`)

```sql
USE ZFPGP;

-- Respaldo
SELECT * INTO dbo.bk_SOP10100_125 FROM dbo.SOP10100 WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';
SELECT * INTO dbo.bk_SOP10200_125 FROM dbo.SOP10200 WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';
SELECT * INTO dbo.bk_SOP10105_125 FROM dbo.SOP10105 WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';

BEGIN TRAN;

UPDATE dbo.SOP10100          SET SOPNUMBE = '001-001-000000125' WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';  -- 1 fila
UPDATE dbo.SOP10200          SET SOPNUMBE = '001-001-000000125' WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';  -- 1 fila
UPDATE dbo.SOP10105          SET SOPNUMBE = '001-001-000000125' WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';  -- 1 fila
UPDATE dbo.ZFP_FE_Documentos SET SOPNUMBE = '001-001-000000125' WHERE SOPTYPE = 3 AND SOPNUMBE = '001-001-000000125.';  -- 1 fila
-- Se actualiza (no se borra) la fila de integración para conservar el historial de intentos.

-- Verificar: ya no debe quedar ningún número con punto
SELECT 'SOP10100' t, COUNT(*) FROM dbo.SOP10100 WHERE SOPNUMBE LIKE '%.' UNION ALL
SELECT 'SOP10200',   COUNT(*) FROM dbo.SOP10200 WHERE SOPNUMBE LIKE '%.' UNION ALL
SELECT 'SOP10105',   COUNT(*) FROM dbo.SOP10105 WHERE SOPNUMBE LIKE '%.' UNION ALL
SELECT 'ZFP_FE',     COUNT(*) FROM dbo.ZFP_FE_Documentos WHERE SOPNUMBE LIKE '%.';

-- COMMIT;   -- si todo está bien
-- ROLLBACK; -- si algo no cuadra
```

Reenvío:

```sql
EXEC dbo.zfp_FE_GenerarXml @SOPNUMBE = '001-001-000000125';
EXEC dbo.zfp_EIKON_Procesar;
SELECT Estado, Intentos, ClaveAcceso FROM dbo.ZFP_FE_Documentos WHERE SOPNUMBE = '001-001-000000125';
```

**Lección:** en GP no hay foreign keys. Si cambias el número solo en la cabecera, las líneas y los
impuestos quedan "huérfanos" sin que nada lo avise. En GP real, además, hay que revisar
`SOP30200`/`SOP30300` y `RM20101` si el documento ya se contabilizó. Y conviene revisar con
Facturación cómo pudo ingresarse ese número, para que no vuelva a pasar.

---

## Ticket 2: clientes nuevos

### Diagnóstico

```sql
USE ZFPGP;

SELECT RTRIM(d.SOPNUMBE) AS factura, RTRIM(c.CUSTNMBR) AS cliente, RTRIM(c.CUSTNAME) AS nombre,
       d.MensajeEikon
FROM dbo.ZFP_FE_Documentos d
JOIN dbo.SOP10100 h ON h.SOPTYPE = d.SOPTYPE AND h.SOPNUMBE = d.SOPNUMBE
JOIN dbo.RM00101  c ON c.CUSTNMBR = h.CUSTNMBR
WHERE d.Estado = 'RECHAZADO'
ORDER BY d.SOPNUMBE;

-- Los datos de esos clientes, con corchetes para ver espacios
SELECT RTRIM(c.CUSTNMBR) AS cliente,
       '[' + RTRIM(c.TXRGNNUM) + ']' AS ident, DATALENGTH(RTRIM(c.TXRGNNUM)) AS largo,
       '[' + RTRIM(c.USERDEF1) + ']' AS tipo,
       '[' + RTRIM(c.ADDRESS1) + ']' AS direccion,
       '[' + ISNULL(RTRIM(e.INET1), '<SIN FILA EN SY01200>') + ']' AS correo
FROM dbo.RM00101 c
LEFT JOIN dbo.SY01200 e ON e.Master_Type = 'CUS' AND e.Master_ID = c.CUSTNMBR AND e.ADRSCODE = 'PRIMARY'
WHERE c.CUSTNMBR BETWEEN 'C0003' AND 'C0008';
```

### Causa y corrección por cliente

| Cliente | Causa | Corrección |
|---|---|---|
| C0003 Importadora del Pacífico | RUC con 12 dígitos | **No adivines el dígito que falta.** Pide el RUC correcto (al cliente, a Comercial, o en la consulta de RUC del SRI) y actualiza `TXRGNNUM` |
| C0004 Logística Rápida | `USERDEF1` vacío | `USERDEF1 = '04'` |
| C0005 Transportes El Cóndor | No tiene fila en `SY01200` | `INSERT` en `SY01200` con el correo que dé el cliente |
| C0006 Agroexport Sur | Espacio al inicio del RUC | `TXRGNNUM = LTRIM(TXRGNNUM)` |
| C0007 Carlos Mendoza | Cédula registrada con tipo 04 (RUC) | `USERDEF1 = '05'` |
| C0008 Naviera Costa Azul | Dirección vacía **y** correo sin dominio | Primero aparece el error de dirección. Al corregirla, EIKON muestra el del correo. Pide ambos datos |

Ejemplo de corrección con la rutina completa (C0006):

```sql
SELECT * INTO dbo.bk_RM00101_C0006 FROM dbo.RM00101 WHERE CUSTNMBR = 'C0006';

BEGIN TRAN;
UPDATE dbo.RM00101 SET TXRGNNUM = LTRIM(TXRGNNUM) WHERE CUSTNMBR = 'C0006';   -- 1 fila
SELECT '[' + RTRIM(TXRGNNUM) + ']' FROM dbo.RM00101 WHERE CUSTNMBR = 'C0006';  -- [0995566778001]
-- COMMIT;

EXEC dbo.zfp_FE_GenerarXml @SOPNUMBE = '001-001-000000129';
EXEC dbo.zfp_EIKON_Procesar;
```

Para C0005:

```sql
INSERT dbo.SY01200 (Master_Type, Master_ID, ADRSCODE, INET1)
VALUES ('CUS', 'C0005', 'PRIMARY', 'facturacion@condor.example');
```

**Lección:** el SP que genera el XML no valida nada, así que el error solo aparece cuando EIKON lo
rechaza. Leer el SP (`sp_helptext`) para saber de qué columna sale cada etiqueta es la habilidad
clave de este ticket.

---

## Ticket 3: validación preventiva

```sql
-- scripts/gp/validar-clientes.sql
-- Clientes activos con datos que harán fallar la factura electrónica.
SET NOCOUNT ON;

WITH cli AS (
    SELECT RTRIM(c.CUSTNMBR) AS cliente,
           RTRIM(c.CUSTNAME) AS nombre,
           RTRIM(c.TXRGNNUM) AS ident,
           RTRIM(c.USERDEF1) AS tipo,
           RTRIM(c.ADDRESS1) AS direccion,
           ISNULL(RTRIM(e.INET1), '') AS correo
    FROM dbo.RM00101 c
    LEFT JOIN dbo.SY01200 e ON e.Master_Type = 'CUS' AND e.Master_ID = c.CUSTNMBR AND e.ADRSCODE = 'PRIMARY'
    WHERE c.INACTIVE = 0
)
SELECT cliente, nombre, problema
FROM cli
CROSS APPLY (VALUES
    (CASE WHEN tipo NOT IN ('04','05','06','07','08')                     THEN 'Tipo de identificacion vacio o invalido' END),
    (CASE WHEN ident <> LTRIM(ident)                                       THEN 'Identificacion con espacios al inicio' END),
    (CASE WHEN tipo = '04' AND (LEN(ident) <> 13 OR ident LIKE '%[^0-9]%' OR RIGHT(ident,3) <> '001')
                                                                            THEN 'RUC invalido para tipo 04' END),
    (CASE WHEN tipo = '05' AND (LEN(ident) <> 10 OR ident LIKE '%[^0-9]%') THEN 'Cedula invalida para tipo 05' END),
    (CASE WHEN LTRIM(direccion) = ''                                       THEN 'Sin direccion' END),
    (CASE WHEN correo NOT LIKE '%_@_%._%' OR correo LIKE '% %'             THEN 'Correo vacio o invalido' END)
) p(problema)
WHERE p.problema IS NOT NULL
ORDER BY cliente, problema;
```

A diferencia de EIKON, que solo devuelve el primer error, esta consulta muestra **todos** los
problemas de cada cliente a la vez. Ejecútala antes y después de tus correcciones: al final no debe
devolver filas.
