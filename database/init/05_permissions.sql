-- Usuario técnico usado por la aplicación. En Docker las credenciales se toman del compose.
CREATE USER IF NOT EXISTS 'ticketing_app'@'%' IDENTIFIED BY 'ticketing_app_2026';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'ticketing_app'@'%';
GRANT SELECT ON ticketing.* TO 'ticketing_app'@'%';
GRANT EXECUTE ON ticketing.* TO 'ticketing_app'@'%';
GRANT INSERT, UPDATE, DELETE ON ticketing.sesion TO 'ticketing_app'@'%';
FLUSH PRIVILEGES;
