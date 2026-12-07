-- Crea (o amplía) un usuario de SOLO LECTURA en una base de datos.
-- Normalmente se ejecuta desde crear-lector.sh, que pide y valida los datos.
--
-- Uso directo:
--   sqlcmd -S servidor,1433 -U sa -C -b -i sql-server/scripts/crear-lector.sql \
--          -v Login="ia_lectura" Pwd="..." Db="ZofraHub" ViewDef="1"
--
-- Es idempotente: si el login o el usuario ya existen, los reutiliza.
-- Ejecutarlo otra vez con otra Db solo añade acceso a esa base.

SET NOCOUNT ON;

-- 1) LOGIN (nivel servidor): quién puede entrar
IF SUSER_ID(N'$(Login)') IS NULL
BEGIN
    CREATE LOGIN [$(Login)]
        WITH PASSWORD = N'$(Pwd)',
             CHECK_POLICY = ON,
             DEFAULT_DATABASE = [master];
    PRINT 'Login $(Login) creado.';
END
ELSE
    PRINT 'Login $(Login) ya existe: se reutiliza (la contrasena no se cambia).';
GO

-- 2) USER (nivel base de datos): qué puede hacer dentro de $(Db)
USE [$(Db)];

IF USER_ID(N'$(Login)') IS NULL
    CREATE USER [$(Login)] FOR LOGIN [$(Login)];

ALTER ROLE db_datareader ADD MEMBER [$(Login)];        -- SELECT en todas las tablas y vistas

IF '$(ViewDef)' = '1'
    GRANT VIEW DEFINITION TO [$(Login)];                -- ver código de SP y vistas

DENY INSERT, UPDATE, DELETE, EXECUTE, ALTER TO [$(Login)];  -- refuerzo: DENY gana sobre GRANT

PRINT 'Solo lectura en $(Db) configurado para $(Login).';
GO