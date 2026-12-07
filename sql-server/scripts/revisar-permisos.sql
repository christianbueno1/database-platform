/*
  revisar-permisos.sql
  Muestra logins, roles y permisos (servidor y cada base de datos).

  Uso:
    sqlcmd -C -W -s " | " -i sql-server/scripts/revisar-permisos.sql -v Login="soporte_ro"
    sqlcmd -C -W -s " | " -i sql-server/scripts/revisar-permisos.sql -v Login="%"     -- todos

  Login acepta patrones LIKE (p. ej. "soporte%").
*/
SET NOCOUNT ON;
DECLARE @login sysname = N'$(Login)';

PRINT '=== 1. Logins del servidor ===';
SELECT sp.name                  AS login,
       sp.type_desc             AS tipo,
       sp.is_disabled           AS deshabilitado,
       sp.default_database_name AS bd_por_defecto,
       sp.create_date           AS creado
FROM sys.server_principals sp
WHERE sp.type IN ('S','U','G','E','X')     -- SQL, Windows, grupo, Entra
  AND sp.name NOT LIKE '##%'
  AND sp.name LIKE @login
ORDER BY sp.name;

PRINT '=== 2. Roles de servidor (sysadmin, etc.) ===';
SELECT m.name AS login, r.name AS rol_servidor
FROM sys.server_role_members rm
JOIN sys.server_principals r ON r.principal_id = rm.role_principal_id
JOIN sys.server_principals m ON m.principal_id = rm.member_principal_id
WHERE m.name LIKE @login
ORDER BY m.name, r.name;

PRINT '=== 3. Permisos explícitos a nivel servidor ===';
SELECT pr.name AS login, pe.state_desc AS estado, pe.permission_name AS permiso
FROM sys.server_permissions pe
JOIN sys.server_principals pr ON pr.principal_id = pe.grantee_principal_id
WHERE pr.name LIKE @login
  AND pr.name NOT LIKE '##%'
  AND pe.permission_name <> 'CONNECT SQL'
ORDER BY pr.name, pe.permission_name;

PRINT '=== 4. Usuarios, roles y permisos por base de datos ===';
IF OBJECT_ID('tempdb..#r') IS NOT NULL DROP TABLE #r;
CREATE TABLE #r (
    bd       sysname,
    login    sysname NULL,        -- NULL = usuario huérfano (sin login)
    usuario  sysname,
    tipo     nvarchar(60),
    roles    nvarchar(max),
    permisos nvarchar(max)
);

DECLARE @db sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT name FROM sys.databases
    WHERE state_desc = 'ONLINE' AND HAS_DBACCESS(name) = 1;
OPEN c;
FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'USE ' + QUOTENAME(@db) + N';
    INSERT #r
    SELECT DB_NAME(), sp.name, dp.name, dp.type_desc,
      (SELECT STRING_AGG(r.name, '', '')
         FROM sys.database_role_members rm
         JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
        WHERE rm.member_principal_id = dp.principal_id),
      (SELECT STRING_AGG(pe.state_desc + '' '' + pe.permission_name +
                CASE pe.class
                  WHEN 0 THEN ''''
                  WHEN 1 THEN '' ON '' + QUOTENAME(OBJECT_SCHEMA_NAME(pe.major_id)) + ''.'' + QUOTENAME(OBJECT_NAME(pe.major_id))
                  WHEN 3 THEN '' ON SCHEMA::'' + QUOTENAME(SCHEMA_NAME(pe.major_id))
                  ELSE '' ON '' + pe.class_desc
                END, ''; '')
         FROM sys.database_permissions pe
        WHERE pe.grantee_principal_id = dp.principal_id
          AND pe.permission_name <> ''CONNECT'')
    FROM sys.database_principals dp
    LEFT JOIN sys.server_principals sp ON sp.sid = dp.sid
    WHERE dp.type IN (''S'',''U'',''G'',''E'',''X'')
      AND dp.name NOT IN (''guest'',''INFORMATION_SCHEMA'',''sys'')
      AND (sp.name LIKE @login OR dp.name LIKE @login);';
    EXEC sp_executesql @sql, N'@login sysname', @login = @login;
    FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;

SELECT bd, ISNULL(login, '(huérfano)') AS login, usuario, tipo,
       ISNULL(roles, '')    AS roles,
       ISNULL(permisos, '') AS permisos_explicitos
FROM #r
ORDER BY login, bd;

DROP TABLE #r;
