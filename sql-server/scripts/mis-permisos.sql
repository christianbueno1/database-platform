SET NOCOUNT ON;

-- Quién soy
SELECT SUSER_SNAME() AS login, ORIGINAL_LOGIN() AS login_original, @@SERVERNAME AS servidor;

-- Roles de servidor clave (IS_SRVROLEMEMBER también detecta roles heredados por grupos de Windows)
SELECT IS_SRVROLEMEMBER('sysadmin')      AS sysadmin,
       IS_SRVROLEMEMBER('securityadmin') AS securityadmin,
       IS_SRVROLEMEMBER('serveradmin')   AS serveradmin,
       IS_SRVROLEMEMBER('dbcreator')     AS dbcreator;

-- Permisos a nivel de servidor
SELECT permission_name FROM fn_my_permissions(NULL, 'SERVER');

-- Mis roles en cada base a la que tengo acceso
DECLARE @sql nvarchar(max) = N'';
SELECT @sql += N'
SELECT ''' + name + N''' AS bd, r.name AS rol
FROM ' + QUOTENAME(name) + N'.sys.database_role_members m
JOIN ' + QUOTENAME(name) + N'.sys.database_principals r ON r.principal_id = m.role_principal_id
JOIN ' + QUOTENAME(name) + N'.sys.database_principals u ON u.principal_id = m.member_principal_id
WHERE u.sid = SUSER_SID() UNION ALL'
FROM sys.databases
WHERE state_desc = 'ONLINE' AND HAS_DBACCESS(name) = 1;
SET @sql = LEFT(@sql, LEN(@sql) - 10);   -- quita el último ' UNION ALL'
EXEC (@sql);