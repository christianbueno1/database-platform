-- =============================================================================
-- Laboratorio GP simulado: 04 - Simula el día de facturación
-- Ejecuta el "job" que genera los XML pendientes y los envía a EIKON (simulado).
-- Muestra solo un resumen: encontrar el porqué de cada rechazo es el ejercicio.
--
-- Uso: sqlcmd -S localhost,1433 -U sa -C -b --ascii -i 04-emitir.sql
-- =============================================================================
USE ZFPGP;
GO
SET NOCOUNT ON;

EXEC dbo.zfp_FE_EmitirPendientes;

SELECT Estado, COUNT(*) AS documentos
  FROM dbo.ZFP_FE_Documentos
 GROUP BY Estado
 ORDER BY Estado;
GO
