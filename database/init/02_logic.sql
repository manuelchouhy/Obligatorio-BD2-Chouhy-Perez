USE ticketing;

DELIMITER $$

CREATE TRIGGER trg_evento_bi
BEFORE INSERT ON evento
FOR EACH ROW
BEGIN
    DECLARE v_pais_admin INT DEFAULT NULL;
    DECLARE v_pais_estadio INT DEFAULT NULL;
    DECLARE v_superpuestos INT DEFAULT 0;

    SELECT pais_id INTO v_pais_admin FROM administrador WHERE usuario_id = NEW.administrador_id;
    SELECT pais_id INTO v_pais_estadio FROM estadio WHERE id = NEW.estadio_id AND activo = TRUE;

    IF v_pais_admin IS NULL OR v_pais_estadio IS NULL OR v_pais_admin <> v_pais_estadio THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El administrador solo puede crear eventos en estadios de su pais';
    END IF;

    SELECT COUNT(*) INTO v_superpuestos
    FROM evento
    WHERE estadio_id = NEW.estadio_id
      AND estado <> 'cancelado'
      AND NEW.fecha_hora_inicio < fecha_hora_fin
      AND NEW.fecha_hora_fin > fecha_hora_inicio;

    IF v_superpuestos > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El evento se superpone con otro evento del mismo estadio';
    END IF;
END$$

CREATE TRIGGER trg_evento_bu
BEFORE UPDATE ON evento
FOR EACH ROW
BEGIN
    DECLARE v_pais_admin INT DEFAULT NULL;
    DECLARE v_pais_estadio INT DEFAULT NULL;
    DECLARE v_superpuestos INT DEFAULT 0;

    SELECT pais_id INTO v_pais_admin FROM administrador WHERE usuario_id = NEW.administrador_id;
    SELECT pais_id INTO v_pais_estadio FROM estadio WHERE id = NEW.estadio_id AND activo = TRUE;

    IF v_pais_admin IS NULL OR v_pais_estadio IS NULL OR v_pais_admin <> v_pais_estadio THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El administrador solo puede gestionar eventos en estadios de su pais';
    END IF;

    SELECT COUNT(*) INTO v_superpuestos
    FROM evento
    WHERE estadio_id = NEW.estadio_id
      AND id <> NEW.id
      AND estado <> 'cancelado'
      AND NEW.estado <> 'cancelado'
      AND NEW.fecha_hora_inicio < fecha_hora_fin
      AND NEW.fecha_hora_fin > fecha_hora_inicio;

    IF v_superpuestos > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El evento se superpone con otro evento del mismo estadio';
    END IF;
END$$

CREATE TRIGGER trg_evento_sector_bi
BEFORE INSERT ON evento_sector
FOR EACH ROW
BEGIN
    DECLARE v_estadio_evento INT DEFAULT NULL;
    DECLARE v_estadio_sector INT DEFAULT NULL;

    SELECT estadio_id INTO v_estadio_evento FROM evento WHERE id = NEW.evento_id;
    SELECT estadio_id INTO v_estadio_sector FROM sector WHERE id = NEW.sector_id AND activo = TRUE;

    IF v_estadio_evento IS NULL OR v_estadio_sector IS NULL OR v_estadio_evento <> v_estadio_sector THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El sector habilitado debe pertenecer al estadio del evento';
    END IF;
END$$

CREATE TRIGGER trg_evento_sector_bu
BEFORE UPDATE ON evento_sector
FOR EACH ROW
BEGIN
    DECLARE v_estadio_evento INT DEFAULT NULL;
    DECLARE v_estadio_sector INT DEFAULT NULL;

    SELECT estadio_id INTO v_estadio_evento FROM evento WHERE id = NEW.evento_id;
    SELECT estadio_id INTO v_estadio_sector FROM sector WHERE id = NEW.sector_id AND activo = TRUE;

    IF v_estadio_evento IS NULL OR v_estadio_sector IS NULL OR v_estadio_evento <> v_estadio_sector THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El sector habilitado debe pertenecer al estadio del evento';
    END IF;
END$$

CREATE TRIGGER trg_tasa_comision_bi
BEFORE INSERT ON tasa_comision
FOR EACH ROW
BEGIN
    DECLARE v_solapadas INT DEFAULT 0;
    SELECT COUNT(*) INTO v_solapadas
    FROM tasa_comision
    WHERE NEW.fecha_desde <= COALESCE(fecha_hasta, '9999-12-31')
      AND COALESCE(NEW.fecha_hasta, '9999-12-31') >= fecha_desde;
    IF v_solapadas > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El periodo de la tasa de comision se superpone con otro vigente';
    END IF;
END$$

CREATE TRIGGER trg_tasa_comision_bu
BEFORE UPDATE ON tasa_comision
FOR EACH ROW
BEGIN
    DECLARE v_solapadas INT DEFAULT 0;
    SELECT COUNT(*) INTO v_solapadas
    FROM tasa_comision
    WHERE id <> NEW.id
      AND NEW.fecha_desde <= COALESCE(fecha_hasta, '9999-12-31')
      AND COALESCE(NEW.fecha_hasta, '9999-12-31') >= fecha_desde;
    IF v_solapadas > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El periodo de la tasa de comision se superpone con otro vigente';
    END IF;
END$$

CREATE TRIGGER trg_entrada_bu
BEFORE UPDATE ON entrada
FOR EACH ROW
BEGIN
    IF OLD.estado = 'consumida' AND NEW.estado <> 'consumida' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Una entrada consumida no puede reactivarse';
    END IF;
    IF OLD.estado = 'consumida' AND NEW.propietario_actual_id <> OLD.propietario_actual_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Una entrada consumida no puede cambiar de propietario';
    END IF;
END$$

CREATE PROCEDURE sp_registrar_usuario_general(
    IN p_nombre VARCHAR(150),
    IN p_mail VARCHAR(150),
    IN p_password_hash VARCHAR(255),
    IN p_pais_documento_id INT,
    IN p_tipo_documento_id INT,
    IN p_numero_documento VARCHAR(50),
    IN p_direccion_pais_id INT,
    IN p_localidad VARCHAR(100),
    IN p_calle VARCHAR(150),
    IN p_numero VARCHAR(20),
    IN p_codigo_postal VARCHAR(20),
    IN p_telefonos JSON,
    OUT p_usuario_id INT
)
BEGIN
    DECLARE v_i INT DEFAULT 0;
    DECLARE v_total INT DEFAULT 0;
    DECLARE v_telefono VARCHAR(30);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_nombre IS NULL OR TRIM(p_nombre) = '' OR p_mail IS NULL OR TRIM(p_mail) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Nombre y mail son obligatorios';
    END IF;
    IF p_telefonos IS NULL OR JSON_TYPE(p_telefonos) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Telefonos debe ser un arreglo JSON';
    END IF;

    START TRANSACTION;
    INSERT INTO usuario(
        nombre_completo, mail, password_hash, pais_documento_id, tipo_documento_id,
        numero_documento, direccion_pais_id, direccion_localidad, direccion_calle,
        direccion_numero, direccion_codigo_postal
    ) VALUES (
        TRIM(p_nombre), LOWER(TRIM(p_mail)), p_password_hash, p_pais_documento_id, p_tipo_documento_id,
        TRIM(p_numero_documento), p_direccion_pais_id, TRIM(p_localidad), TRIM(p_calle),
        TRIM(p_numero), TRIM(p_codigo_postal)
    );
    SET p_usuario_id = LAST_INSERT_ID();

    INSERT INTO usuario_rol(usuario_id, rol) VALUES (p_usuario_id, 'USUARIO_GENERAL');
    INSERT INTO usuario_general(usuario_id, fecha_registro, estado_verificacion)
    VALUES (p_usuario_id, CURDATE(), 'pendiente');

    SET v_total = JSON_LENGTH(p_telefonos);
    WHILE v_i < v_total DO
        SET v_telefono = TRIM(JSON_UNQUOTE(JSON_EXTRACT(p_telefonos, CONCAT('$[', v_i, ']'))));
        IF v_telefono <> '' THEN
            INSERT INTO telefono(usuario_id, numero) VALUES (p_usuario_id, v_telefono);
        END IF;
        SET v_i = v_i + 1;
    END WHILE;

    INSERT INTO auditoria(usuario_id, accion, entidad, entidad_id)
    VALUES (p_usuario_id, 'REGISTRO', 'usuario', CAST(p_usuario_id AS CHAR));
    COMMIT;
END$$

CREATE PROCEDURE sp_crear_estadio(
    IN p_admin_id INT,
    IN p_nombre VARCHAR(150),
    IN p_pais_id INT,
    OUT p_estadio_id INT
)
BEGIN
    DECLARE v_pais_admin INT DEFAULT NULL;
    SELECT pais_id INTO v_pais_admin FROM administrador WHERE usuario_id = p_admin_id;
    IF v_pais_admin IS NULL OR v_pais_admin <> p_pais_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El administrador no tiene jurisdiccion sobre ese pais';
    END IF;
    INSERT INTO estadio(nombre, pais_id) VALUES (TRIM(p_nombre), p_pais_id);
    SET p_estadio_id = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_crear_sector(
    IN p_admin_id INT,
    IN p_estadio_id INT,
    IN p_nombre VARCHAR(30),
    IN p_capacidad INT,
    IN p_costo DECIMAL(12,2),
    OUT p_sector_id INT
)
BEGIN
    DECLARE v_pais_admin INT DEFAULT NULL;
    DECLARE v_pais_estadio INT DEFAULT NULL;
    SELECT pais_id INTO v_pais_admin FROM administrador WHERE usuario_id = p_admin_id;
    SELECT pais_id INTO v_pais_estadio FROM estadio WHERE id = p_estadio_id AND activo = TRUE;
    IF v_pais_admin IS NULL OR v_pais_estadio IS NULL OR v_pais_admin <> v_pais_estadio THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El administrador no puede gestionar ese estadio';
    END IF;
    INSERT INTO sector(estadio_id, nombre, capacidad_maxima, costo)
    VALUES (p_estadio_id, TRIM(p_nombre), p_capacidad, p_costo);
    SET p_sector_id = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_crear_evento(
    IN p_admin_id INT,
    IN p_estadio_id INT,
    IN p_equipo_local_id INT,
    IN p_equipo_visitante_id INT,
    IN p_inicio DATETIME,
    IN p_fin DATETIME,
    OUT p_evento_id INT
)
BEGIN
    INSERT INTO evento(estadio_id, equipo_local_id, equipo_visitante_id, fecha_hora_inicio, fecha_hora_fin, administrador_id)
    VALUES (p_estadio_id, p_equipo_local_id, p_equipo_visitante_id, p_inicio, p_fin, p_admin_id);
    SET p_evento_id = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_habilitar_sector(
    IN p_admin_id INT,
    IN p_evento_id INT,
    IN p_sector_id INT,
    OUT p_evento_sector_id INT
)
BEGIN
    DECLARE v_admin_evento INT DEFAULT NULL;
    SELECT administrador_id INTO v_admin_evento FROM evento WHERE id = p_evento_id;
    IF v_admin_evento IS NULL OR v_admin_evento <> p_admin_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el administrador del evento puede habilitar sectores';
    END IF;
    INSERT INTO evento_sector(evento_id, sector_id) VALUES (p_evento_id, p_sector_id);
    SET p_evento_sector_id = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_convertir_funcionario(
    IN p_admin_id INT,
    IN p_usuario_id INT,
    IN p_legajo VARCHAR(50)
)
BEGIN
    DECLARE v_es_admin INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;
    SELECT COUNT(*) INTO v_es_admin FROM administrador WHERE usuario_id = p_admin_id;
    IF v_es_admin = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Operacion reservada a administradores';
    END IF;
    START TRANSACTION;
    INSERT IGNORE INTO usuario_rol(usuario_id, rol) VALUES (p_usuario_id, 'FUNCIONARIO');
    INSERT INTO funcionario(usuario_id, numero_legajo) VALUES (p_usuario_id, TRIM(p_legajo));
    COMMIT;
END$$

CREATE PROCEDURE sp_asignar_funcionario(
    IN p_admin_id INT,
    IN p_funcionario_id INT,
    IN p_evento_sector_id INT
)
BEGIN
    DECLARE v_pais_admin INT DEFAULT NULL;
    DECLARE v_pais_evento INT DEFAULT NULL;
    DECLARE v_funcionario INT DEFAULT 0;
    SELECT pais_id INTO v_pais_admin FROM administrador WHERE usuario_id = p_admin_id;
    SELECT est.pais_id INTO v_pais_evento
    FROM evento_sector es
    JOIN evento e ON e.id = es.evento_id
    JOIN estadio est ON est.id = e.estadio_id
    WHERE es.id = p_evento_sector_id AND es.habilitado = TRUE;
    SELECT COUNT(*) INTO v_funcionario FROM funcionario WHERE usuario_id = p_funcionario_id;
    IF v_pais_admin IS NULL OR v_pais_evento IS NULL OR v_pais_admin <> v_pais_evento THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El administrador no puede asignar funcionarios a ese evento';
    END IF;
    IF v_funcionario = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El funcionario no existe';
    END IF;
    INSERT INTO asignacion_funcionario(funcionario_id, evento_sector_id)
    VALUES (p_funcionario_id, p_evento_sector_id);
END$$

CREATE PROCEDURE sp_registrar_dispositivo(
    IN p_admin_id INT,
    IN p_funcionario_id INT,
    IN p_identificador VARCHAR(100),
    OUT p_dispositivo_id INT
)
BEGIN
    DECLARE v_es_admin INT DEFAULT 0;
    DECLARE v_funcionario INT DEFAULT 0;
    SELECT COUNT(*) INTO v_es_admin FROM administrador WHERE usuario_id = p_admin_id;
    SELECT COUNT(*) INTO v_funcionario FROM funcionario WHERE usuario_id = p_funcionario_id;
    IF v_es_admin = 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Operacion reservada a administradores'; END IF;
    IF v_funcionario = 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El funcionario no existe'; END IF;
    INSERT INTO dispositivo(identificador, funcionario_id) VALUES (TRIM(p_identificador), p_funcionario_id);
    SET p_dispositivo_id = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_realizar_venta(
    IN p_usuario_id INT,
    IN p_items JSON,
    OUT p_venta_id INT
)
BEGIN
    DECLARE v_cantidad INT DEFAULT 0;
    DECLARE v_i INT DEFAULT 0;
    DECLARE v_evento_sector_id INT;
    DECLARE v_tasa_id INT DEFAULT NULL;
    DECLARE v_porcentaje DECIMAL(5,2) DEFAULT NULL;
    DECLARE v_costo DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_capacidad INT DEFAULT NULL;
    DECLARE v_vendidas INT DEFAULT 0;
    DECLARE v_estado_evento VARCHAR(20) DEFAULT NULL;
    DECLARE v_inicio DATETIME DEFAULT NULL;
    DECLARE v_subtotal DECIMAL(12,2) DEFAULT 0;
    DECLARE v_comision DECIMAL(12,2) DEFAULT 0;
    DECLARE v_total DECIMAL(12,2) DEFAULT 0;
    DECLARE v_usuario_valido INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_items IS NULL OR JSON_TYPE(p_items) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La lista de entradas debe ser un arreglo JSON';
    END IF;
    SET v_cantidad = JSON_LENGTH(p_items);
    IF v_cantidad < 1 OR v_cantidad > 5 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Se pueden comprar entre 1 y 5 entradas por transaccion';
    END IF;

    SELECT COUNT(*) INTO v_usuario_valido
    FROM usuario u JOIN usuario_rol ur ON ur.usuario_id = u.id AND ur.rol = 'USUARIO_GENERAL'
    WHERE u.id = p_usuario_id AND u.activo = TRUE;
    IF v_usuario_valido = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El comprador no es un usuario general activo';
    END IF;

    SELECT id, porcentaje INTO v_tasa_id, v_porcentaje
    FROM tasa_comision
    WHERE fecha_desde <= CURDATE() AND (fecha_hasta IS NULL OR fecha_hasta >= CURDATE())
    ORDER BY fecha_desde DESC LIMIT 1;
    IF v_tasa_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No existe una tasa de comision vigente';
    END IF;

    START TRANSACTION;
    INSERT INTO venta(usuario_id, tasa_comision_id) VALUES (p_usuario_id, v_tasa_id);
    SET p_venta_id = LAST_INSERT_ID();

    WHILE v_i < v_cantidad DO
        SET v_evento_sector_id = CAST(JSON_UNQUOTE(JSON_EXTRACT(p_items, CONCAT('$[', v_i, ']'))) AS UNSIGNED);
        SET v_costo = NULL;
        SET v_capacidad = NULL;
        SET v_estado_evento = NULL;
        SET v_inicio = NULL;

        SELECT s.costo, s.capacidad_maxima, e.estado, e.fecha_hora_inicio
        INTO v_costo, v_capacidad, v_estado_evento, v_inicio
        FROM evento_sector es
        JOIN sector s ON s.id = es.sector_id
        JOIN evento e ON e.id = es.evento_id
        WHERE es.id = v_evento_sector_id
          AND es.habilitado = TRUE
          AND s.activo = TRUE
          AND e.estado = 'programado'
        FOR UPDATE;

        IF v_costo IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El sector del evento no existe o no esta habilitado';
        END IF;
        IF v_inicio <= NOW() THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se pueden comprar entradas para un evento iniciado';
        END IF;

        SELECT COUNT(*) INTO v_vendidas
        FROM entrada
        WHERE evento_sector_id = v_evento_sector_id AND estado <> 'anulada';
        IF v_vendidas >= v_capacidad THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Se alcanzo la capacidad maxima del sector para este evento';
        END IF;

        INSERT INTO entrada(codigo_publico, venta_id, evento_sector_id, propietario_actual_id, precio_unitario)
        VALUES (UUID(), p_venta_id, v_evento_sector_id, p_usuario_id, v_costo);
        SET v_subtotal = v_subtotal + v_costo;
        SET v_i = v_i + 1;
    END WHILE;

    SET v_comision = ROUND(v_subtotal * v_porcentaje / 100, 2);
    SET v_total = v_subtotal + v_comision;
    UPDATE venta SET subtotal = v_subtotal, monto_comision = v_comision, monto_total = v_total
    WHERE id = p_venta_id;
    INSERT INTO auditoria(usuario_id, accion, entidad, entidad_id, detalle)
    VALUES (p_usuario_id, 'CREAR_VENTA', 'venta', CAST(p_venta_id AS CHAR), JSON_OBJECT('cantidad', v_cantidad, 'total', v_total));
    COMMIT;
END$$

CREATE PROCEDURE sp_confirmar_venta(IN p_venta_id INT, IN p_usuario_id INT)
BEGIN
    UPDATE venta SET estado = 'confirmada'
    WHERE id = p_venta_id AND usuario_id = p_usuario_id AND estado = 'pendiente';
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta no existe, no pertenece al usuario o no esta pendiente';
    END IF;
END$$

CREATE PROCEDURE sp_pagar_venta(IN p_venta_id INT, IN p_usuario_id INT)
BEGIN
    UPDATE venta SET estado = 'paga'
    WHERE id = p_venta_id AND usuario_id = p_usuario_id AND estado = 'confirmada';
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta debe estar confirmada antes de marcarse como paga';
    END IF;
END$$

CREATE PROCEDURE sp_cancelar_venta(IN p_venta_id INT, IN p_usuario_id INT)
BEGIN
    DECLARE v_estado VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
    SELECT estado INTO v_estado
    FROM venta
    WHERE id = p_venta_id AND usuario_id = p_usuario_id
    FOR UPDATE;
    IF v_estado IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta no existe o no pertenece al usuario';
    END IF;
    IF v_estado NOT IN ('pendiente','confirmada') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden cancelar ventas pendientes o confirmadas';
    END IF;

    UPDATE venta SET estado = 'cancelada' WHERE id = p_venta_id;
    UPDATE entrada SET estado = 'anulada' WHERE venta_id = p_venta_id AND estado = 'activa';
    COMMIT;
END$$

CREATE PROCEDURE sp_transferir_entrada(
    IN p_entrada_id INT,
    IN p_usuario_origen INT,
    IN p_mail_destino VARCHAR(150),
    OUT p_transferencia_id INT
)
BEGIN
    DECLARE v_propietario INT DEFAULT NULL;
    DECLARE v_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_estado_venta VARCHAR(20) DEFAULT NULL;
    DECLARE v_destino INT DEFAULT NULL;
    DECLARE v_aceptadas INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
    SELECT en.propietario_actual_id, en.estado, v.estado
    INTO v_propietario, v_estado, v_estado_venta
    FROM entrada en JOIN venta v ON v.id = en.venta_id
    WHERE en.id = p_entrada_id FOR UPDATE;

    IF v_propietario IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada no existe'; END IF;
    IF v_estado <> 'activa' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden transferir entradas activas'; END IF;
    IF v_estado_venta <> 'paga' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta debe estar paga antes de transferir'; END IF;
    IF v_propietario <> p_usuario_origen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el propietario actual puede transferir la entrada'; END IF;

    SELECT u.id INTO v_destino
    FROM usuario u JOIN usuario_rol ur ON ur.usuario_id = u.id AND ur.rol = 'USUARIO_GENERAL'
    WHERE u.mail = LOWER(TRIM(p_mail_destino)) AND u.activo = TRUE;
    IF v_destino IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El destinatario no existe o no es usuario general'; END IF;
    IF v_destino = p_usuario_origen THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede transferir una entrada a si mismo'; END IF;

    SELECT COUNT(*) INTO v_aceptadas FROM transferencia WHERE entrada_id = p_entrada_id AND estado = 'aceptada';
    IF v_aceptadas >= 3 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada ya alcanzo el maximo de 3 transferencias'; END IF;

    INSERT INTO transferencia(entrada_id, usuario_origen_id, usuario_destino_id)
    VALUES (p_entrada_id, p_usuario_origen, v_destino);
    SET p_transferencia_id = LAST_INSERT_ID();
    COMMIT;
END$$

CREATE PROCEDURE sp_aceptar_transferencia(IN p_transferencia_id INT, IN p_usuario_destino INT)
BEGIN
    DECLARE v_entrada INT DEFAULT NULL;
    DECLARE v_origen INT DEFAULT NULL;
    DECLARE v_destino INT DEFAULT NULL;
    DECLARE v_estado_transferencia VARCHAR(20) DEFAULT NULL;
    DECLARE v_propietario INT DEFAULT NULL;
    DECLARE v_estado_entrada VARCHAR(20) DEFAULT NULL;
    DECLARE v_aceptadas INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
    SELECT entrada_id, usuario_origen_id, usuario_destino_id, estado
    INTO v_entrada, v_origen, v_destino, v_estado_transferencia
    FROM transferencia WHERE id = p_transferencia_id FOR UPDATE;
    IF v_entrada IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La transferencia no existe'; END IF;
    IF v_estado_transferencia <> 'pendiente' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La transferencia no esta pendiente'; END IF;
    IF v_destino <> p_usuario_destino THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el destinatario puede aceptar la transferencia'; END IF;

    SELECT propietario_actual_id, estado INTO v_propietario, v_estado_entrada
    FROM entrada WHERE id = v_entrada FOR UPDATE;
    IF v_estado_entrada <> 'activa' OR v_propietario <> v_origen THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada cambio de estado o de propietario';
    END IF;
    SELECT COUNT(*) INTO v_aceptadas FROM transferencia WHERE entrada_id = v_entrada AND estado = 'aceptada';
    IF v_aceptadas >= 3 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada ya alcanzo el maximo de transferencias'; END IF;

    UPDATE entrada SET propietario_actual_id = v_destino WHERE id = v_entrada;
    UPDATE transferencia SET estado = 'aceptada', fecha_respuesta = NOW(6) WHERE id = p_transferencia_id;
    UPDATE token_qr SET estado = 'expirado' WHERE entrada_id = v_entrada AND estado = 'activo';
    COMMIT;
END$$

CREATE PROCEDURE sp_rechazar_transferencia(IN p_transferencia_id INT, IN p_usuario_destino INT)
BEGIN
    UPDATE transferencia
    SET estado = 'rechazada', fecha_respuesta = NOW(6)
    WHERE id = p_transferencia_id AND usuario_destino_id = p_usuario_destino AND estado = 'pendiente';
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La transferencia no existe, no esta pendiente o no pertenece al destinatario';
    END IF;
END$$

CREATE PROCEDURE sp_generar_token_qr(
    IN p_entrada_id INT,
    IN p_usuario_id INT,
    OUT p_token VARCHAR(128)
)
BEGIN
    DECLARE v_propietario INT DEFAULT NULL;
    DECLARE v_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_venta_estado VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
    SELECT en.propietario_actual_id, en.estado, v.estado
    INTO v_propietario, v_estado, v_venta_estado
    FROM entrada en JOIN venta v ON v.id = en.venta_id
    WHERE en.id = p_entrada_id FOR UPDATE;
    IF v_propietario IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada no existe'; END IF;
    IF v_propietario <> p_usuario_id THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada no pertenece al usuario'; END IF;
    IF v_estado <> 'activa' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada no esta activa'; END IF;
    IF v_venta_estado <> 'paga' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La venta debe estar paga para generar el QR'; END IF;

    UPDATE token_qr SET estado = 'expirado'
    WHERE entrada_id = p_entrada_id AND estado = 'activo';
    SET p_token = LOWER(CONCAT(REPLACE(UUID(), '-', ''), REPLACE(UUID(), '-', '')));
    INSERT INTO token_qr(entrada_id, codigo_hash, vence_en)
    VALUES (p_entrada_id, SHA2(p_token, 256), DATE_ADD(NOW(6), INTERVAL 30 SECOND));
    COMMIT;
END$$

CREATE PROCEDURE sp_validar_entrada(
    IN p_codigo_qr VARCHAR(128),
    IN p_funcionario_id INT,
    IN p_dispositivo_identificador VARCHAR(100),
    OUT p_validacion_id BIGINT
)
BEGIN
    DECLARE v_hash CHAR(64);
    DECLARE v_token_id BIGINT DEFAULT NULL;
    DECLARE v_entrada_id INT DEFAULT NULL;
    DECLARE v_token_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_vence DATETIME(6) DEFAULT NULL;
    DECLARE v_entrada_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_evento_sector_id INT DEFAULT NULL;
    DECLARE v_venta_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_dispositivo_id INT DEFAULT NULL;
    DECLARE v_disp_funcionario INT DEFAULT NULL;
    DECLARE v_disp_activo BOOLEAN DEFAULT FALSE;
    DECLARE v_asignado INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;

    SET v_hash = SHA2(TRIM(p_codigo_qr), 256);
    START TRANSACTION;
    SELECT id, entrada_id, estado, vence_en
    INTO v_token_id, v_entrada_id, v_token_estado, v_vence
    FROM token_qr WHERE codigo_hash = v_hash FOR UPDATE;
    IF v_token_id IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El codigo QR no existe'; END IF;
    IF v_token_estado <> 'activo' OR v_vence < NOW(6) THEN
        UPDATE token_qr SET estado = 'expirado' WHERE id = v_token_id AND estado = 'activo';
        COMMIT;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El codigo QR esta vencido o ya fue utilizado';
    END IF;

    SELECT en.estado, en.evento_sector_id, v.estado
    INTO v_entrada_estado, v_evento_sector_id, v_venta_estado
    FROM entrada en JOIN venta v ON v.id = en.venta_id
    WHERE en.id = v_entrada_id FOR UPDATE;
    IF v_entrada_estado <> 'activa' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada ya no esta activa'; END IF;
    IF v_venta_estado <> 'paga' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La entrada no corresponde a una venta paga'; END IF;

    SELECT id, funcionario_id, activo
    INTO v_dispositivo_id, v_disp_funcionario, v_disp_activo
    FROM dispositivo WHERE identificador = TRIM(p_dispositivo_identificador) FOR UPDATE;
    IF v_dispositivo_id IS NULL OR v_disp_activo = FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El dispositivo no esta autorizado'; END IF;
    IF v_disp_funcionario <> p_funcionario_id THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El dispositivo no esta vinculado al funcionario autenticado'; END IF;

    SELECT COUNT(*) INTO v_asignado
    FROM asignacion_funcionario
    WHERE funcionario_id = p_funcionario_id AND evento_sector_id = v_evento_sector_id;
    IF v_asignado = 0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El funcionario no esta asignado al sector de esta entrada'; END IF;

    INSERT INTO validacion(entrada_id, token_qr_id, funcionario_id, dispositivo_id, codigo_qr_hash_aceptado)
    VALUES (v_entrada_id, v_token_id, p_funcionario_id, v_dispositivo_id, v_hash);
    SET p_validacion_id = LAST_INSERT_ID();
    UPDATE entrada SET estado = 'consumida' WHERE id = v_entrada_id;
    UPDATE token_qr SET estado = 'usado' WHERE id = v_token_id;
    UPDATE token_qr SET estado = 'expirado' WHERE entrada_id = v_entrada_id AND id <> v_token_id AND estado = 'activo';
    INSERT INTO auditoria(usuario_id, accion, entidad, entidad_id, detalle)
    VALUES (p_funcionario_id, 'VALIDAR_ENTRADA', 'entrada', CAST(v_entrada_id AS CHAR), JSON_OBJECT('validacionId', p_validacion_id));
    COMMIT;
END$$


CREATE PROCEDURE sp_actualizar_verificacion_usuario(
    IN p_admin_id INT,
    IN p_usuario_id INT,
    IN p_estado VARCHAR(20)
)
BEGIN
    DECLARE v_es_admin INT DEFAULT 0;
    SELECT COUNT(*) INTO v_es_admin FROM administrador WHERE usuario_id = p_admin_id;
    IF v_es_admin = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Operacion reservada a administradores';
    END IF;
    IF p_estado NOT IN ('pendiente','verificada','rechazada') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Estado de verificacion invalido';
    END IF;
    UPDATE usuario_general SET estado_verificacion = p_estado WHERE usuario_id = p_usuario_id;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El usuario general no existe';
    END IF;
END$$

CREATE PROCEDURE sp_finalizar_evento(
    IN p_admin_id INT,
    IN p_evento_id INT
)
BEGIN
    DECLARE v_admin_evento INT DEFAULT NULL;
    DECLARE v_incumplimientos INT DEFAULT 0;

    SELECT administrador_id INTO v_admin_evento
    FROM evento WHERE id = p_evento_id AND estado = 'programado';
    IF v_admin_evento IS NULL OR v_admin_evento <> p_admin_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El evento no existe, no esta programado o no pertenece al administrador';
    END IF;

    SELECT COUNT(*) INTO v_incumplimientos
    FROM asignacion_funcionario af
    JOIN evento_sector es ON es.id = af.evento_sector_id
    WHERE es.evento_id = p_evento_id
      AND NOT EXISTS (
          SELECT 1
          FROM validacion v
          JOIN entrada en ON en.id = v.entrada_id
          WHERE v.funcionario_id = af.funcionario_id
            AND en.evento_sector_id = af.evento_sector_id
      );

    IF v_incumplimientos > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'No se puede finalizar: hay funcionarios sin validaciones en sectores asignados';
    END IF;

    UPDATE evento SET estado = 'finalizado' WHERE id = p_evento_id;
END$$

CREATE PROCEDURE sp_limpiar_tokens_expirados()
BEGIN
    UPDATE token_qr SET estado = 'expirado' WHERE estado = 'activo' AND vence_en < NOW(6);
END$$

DELIMITER ;
