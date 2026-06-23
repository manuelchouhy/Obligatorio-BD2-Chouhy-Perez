USE ticketing;

INSERT INTO pais(nombre, es_sede) VALUES
('Uruguay', FALSE),
('Argentina', FALSE),
('Brasil', FALSE),
('Estados Unidos', TRUE),
('Canada', TRUE),
('Mexico', TRUE);

INSERT INTO tipo_documento(nombre) VALUES ('Cedula'), ('Pasaporte'), ('DNI');

INSERT INTO equipo(nombre) VALUES
('Uruguay'), ('Argentina'), ('Brasil'), ('Estados Unidos'), ('Canada'), ('Mexico');

-- Claves de demostracion documentadas en README.md.
INSERT INTO usuario(
    nombre_completo, mail, password_hash, pais_documento_id, tipo_documento_id,
    numero_documento, direccion_pais_id, direccion_localidad, direccion_calle,
    direccion_numero, direccion_codigo_postal
) VALUES
('Administrador Sede USA', 'admin@ucu.edu.uy', 'pbkdf2_sha256$210000$YWRtaW4tdGlja2V0aW5nLQ==$GPuYCfgGPozQAMWit/Ye8Ns0ZQTI69Ju9qYMU1q6Vgk=', 1, 1, '11111111', 1, 'Montevideo', '8 de Octubre', '2738', '11600'),
('Funcionario Puerta', 'funcionario@ucu.edu.uy', 'pbkdf2_sha256$210000$ZnVuYy10aWNrZXRpbmctMg==$FUUyIyaDQ/dcE0h+ycOV3gCGqDYV85uhOYNByfZL+MY=', 1, 1, '22222222', 1, 'Montevideo', 'Av. Italia', '1234', '11600'),
('Pedro Comprador', 'pedro@ucu.edu.uy', 'pbkdf2_sha256$210000$cGVkcm8tdGlja2V0aW5nLQ==$ZL05Dsezp8hKztFt/FLnq7yjQJrioecV2zo2cHP/JO4=', 1, 1, '33333333', 1, 'Montevideo', 'Bulevar Artigas', '500', '11300'),
('Maria Destinataria', 'maria@ucu.edu.uy', 'pbkdf2_sha256$210000$bWFyaWEtdGlja2V0aW5nLQ==$994kcO9R8AiY9ayhSbFaXB1VoDnQ1TTbS1q2eI/CV6A=', 1, 1, '44444444', 1, 'Canelones', 'Calle 12', '99', '15000');

INSERT INTO telefono(usuario_id, numero) VALUES
(1, '+59899111111'), (2, '+59899222222'), (3, '+59899333333'), (3, '+59824000000'), (4, '+59899444444');

INSERT INTO usuario_rol(usuario_id, rol) VALUES
(1, 'ADMINISTRADOR'),
(2, 'FUNCIONARIO'),
(3, 'USUARIO_GENERAL'),
(4, 'USUARIO_GENERAL');

INSERT INTO administrador(usuario_id, pais_id, fecha_asignacion) VALUES (1, 4, '2026-01-15');
INSERT INTO funcionario(usuario_id, numero_legajo) VALUES (2, 'LEG-001');
INSERT INTO usuario_general(usuario_id, fecha_registro, estado_verificacion) VALUES
(3, '2026-02-01', 'verificada'),
(4, '2026-02-10', 'verificada');

INSERT INTO estadio(nombre, pais_id) VALUES ('Miami World Stadium', 4);
INSERT INTO sector(estadio_id, nombre, capacidad_maxima, costo) VALUES
(1, 'A', 100, 1500.00),
(1, 'B', 150, 1000.00),
(1, 'C', 200, 750.00),
(1, 'D', 250, 500.00);

SET @inicio_evento = TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 30 DAY), '16:00:00');
SET @fin_evento = DATE_ADD(@inicio_evento, INTERVAL 3 HOUR);
INSERT INTO evento(estadio_id, equipo_local_id, equipo_visitante_id, fecha_hora_inicio, fecha_hora_fin, administrador_id)
VALUES (1, 1, 2, @inicio_evento, @fin_evento, 1);

INSERT INTO evento_sector(evento_id, sector_id) VALUES (1,1), (1,2), (1,3), (1,4);
INSERT INTO tasa_comision(porcentaje, fecha_desde, fecha_hasta) VALUES (5.00, '2026-01-01', NULL);
INSERT INTO dispositivo(identificador, funcionario_id) VALUES ('DEV-SCAN-001', 2);
INSERT INTO asignacion_funcionario(funcionario_id, evento_sector_id) VALUES (2,1), (2,2), (2,3), (2,4);

-- Venta paga de ejemplo para que los listados y rankings no aparezcan vacios.
CALL sp_realizar_venta(3, JSON_ARRAY(1, 2), @venta_demo);
CALL sp_confirmar_venta(@venta_demo, 3);
CALL sp_pagar_venta(@venta_demo, 3);
