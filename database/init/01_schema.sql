DROP DATABASE IF EXISTS ticketing;
CREATE DATABASE ticketing CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE ticketing;

CREATE TABLE pais (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    es_sede BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT uq_pais_nombre UNIQUE (nombre)
) ENGINE=InnoDB;

CREATE TABLE tipo_documento (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(50) NOT NULL,
    CONSTRAINT uq_tipo_documento_nombre UNIQUE (nombre)
) ENGINE=InnoDB;

CREATE TABLE equipo (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    CONSTRAINT uq_equipo_nombre UNIQUE (nombre)
) ENGINE=InnoDB;

CREATE TABLE usuario (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre_completo VARCHAR(150) NOT NULL,
    mail VARCHAR(150) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    pais_documento_id INT NOT NULL,
    tipo_documento_id INT NOT NULL,
    numero_documento VARCHAR(50) NOT NULL,
    direccion_pais_id INT NOT NULL,
    direccion_localidad VARCHAR(100) NOT NULL,
    direccion_calle VARCHAR(150) NOT NULL,
    direccion_numero VARCHAR(20) NOT NULL,
    direccion_codigo_postal VARCHAR(20) NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT uq_usuario_mail UNIQUE (mail),
    CONSTRAINT uq_usuario_documento UNIQUE (pais_documento_id, tipo_documento_id, numero_documento),
    CONSTRAINT fk_usuario_pais_documento FOREIGN KEY (pais_documento_id) REFERENCES pais(id),
    CONSTRAINT fk_usuario_tipo_documento FOREIGN KEY (tipo_documento_id) REFERENCES tipo_documento(id),
    CONSTRAINT fk_usuario_direccion_pais FOREIGN KEY (direccion_pais_id) REFERENCES pais(id)
) ENGINE=InnoDB;

CREATE TABLE telefono (
    id INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id INT NOT NULL,
    numero VARCHAR(30) NOT NULL,
    CONSTRAINT uq_telefono_usuario UNIQUE (usuario_id, numero),
    CONSTRAINT fk_telefono_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE usuario_rol (
    usuario_id INT NOT NULL,
    rol ENUM('ADMINISTRADOR','FUNCIONARIO','USUARIO_GENERAL') NOT NULL,
    PRIMARY KEY (usuario_id, rol),
    CONSTRAINT fk_usuario_rol_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE administrador (
    usuario_id INT PRIMARY KEY,
    pais_id INT NOT NULL,
    fecha_asignacion DATE NOT NULL,
    CONSTRAINT fk_administrador_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_administrador_pais FOREIGN KEY (pais_id) REFERENCES pais(id)
) ENGINE=InnoDB;

CREATE TABLE funcionario (
    usuario_id INT PRIMARY KEY,
    numero_legajo VARCHAR(50) NOT NULL,
    CONSTRAINT uq_funcionario_legajo UNIQUE (numero_legajo),
    CONSTRAINT fk_funcionario_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE usuario_general (
    usuario_id INT PRIMARY KEY,
    fecha_registro DATE NOT NULL,
    estado_verificacion ENUM('pendiente','verificada','rechazada') NOT NULL DEFAULT 'pendiente',
    CONSTRAINT fk_usuario_general_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE estadio (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(150) NOT NULL,
    pais_id INT NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_estadio_pais_nombre UNIQUE (pais_id, nombre),
    CONSTRAINT fk_estadio_pais FOREIGN KEY (pais_id) REFERENCES pais(id)
) ENGINE=InnoDB;

CREATE TABLE sector (
    id INT AUTO_INCREMENT PRIMARY KEY,
    estadio_id INT NOT NULL,
    nombre VARCHAR(30) NOT NULL,
    capacidad_maxima INT NOT NULL,
    costo DECIMAL(12,2) NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_sector_estadio_nombre UNIQUE (estadio_id, nombre),
    CONSTRAINT ck_sector_capacidad CHECK (capacidad_maxima > 0),
    CONSTRAINT ck_sector_costo CHECK (costo >= 0),
    CONSTRAINT fk_sector_estadio FOREIGN KEY (estadio_id) REFERENCES estadio(id)
) ENGINE=InnoDB;

CREATE TABLE evento (
    id INT AUTO_INCREMENT PRIMARY KEY,
    estadio_id INT NOT NULL,
    equipo_local_id INT NOT NULL,
    equipo_visitante_id INT NOT NULL,
    fecha_hora_inicio DATETIME NOT NULL,
    fecha_hora_fin DATETIME NOT NULL,
    administrador_id INT NOT NULL,
    estado ENUM('programado','cancelado','finalizado') NOT NULL DEFAULT 'programado',
    creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT ck_evento_equipos_distintos CHECK (equipo_local_id <> equipo_visitante_id),
    CONSTRAINT ck_evento_horario CHECK (fecha_hora_fin > fecha_hora_inicio),
    CONSTRAINT fk_evento_estadio FOREIGN KEY (estadio_id) REFERENCES estadio(id),
    CONSTRAINT fk_evento_local FOREIGN KEY (equipo_local_id) REFERENCES equipo(id),
    CONSTRAINT fk_evento_visitante FOREIGN KEY (equipo_visitante_id) REFERENCES equipo(id),
    CONSTRAINT fk_evento_administrador FOREIGN KEY (administrador_id) REFERENCES administrador(usuario_id)
) ENGINE=InnoDB;

CREATE TABLE evento_sector (
    id INT AUTO_INCREMENT PRIMARY KEY,
    evento_id INT NOT NULL,
    sector_id INT NOT NULL,
    habilitado BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_evento_sector UNIQUE (evento_id, sector_id),
    CONSTRAINT fk_evento_sector_evento FOREIGN KEY (evento_id) REFERENCES evento(id) ON DELETE CASCADE,
    CONSTRAINT fk_evento_sector_sector FOREIGN KEY (sector_id) REFERENCES sector(id)
) ENGINE=InnoDB;

CREATE TABLE tasa_comision (
    id INT AUTO_INCREMENT PRIMARY KEY,
    porcentaje DECIMAL(5,2) NOT NULL,
    fecha_desde DATE NOT NULL,
    fecha_hasta DATE NULL,
    CONSTRAINT ck_tasa_porcentaje CHECK (porcentaje >= 0 AND porcentaje <= 100),
    CONSTRAINT ck_tasa_fechas CHECK (fecha_hasta IS NULL OR fecha_hasta >= fecha_desde)
) ENGINE=InnoDB;

CREATE TABLE venta (
    id INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id INT NOT NULL,
    fecha DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    estado ENUM('pendiente','confirmada','paga','cancelada') NOT NULL DEFAULT 'pendiente',
    subtotal DECIMAL(12,2) NOT NULL DEFAULT 0,
    monto_comision DECIMAL(12,2) NOT NULL DEFAULT 0,
    monto_total DECIMAL(12,2) NOT NULL DEFAULT 0,
    tasa_comision_id INT NOT NULL,
    CONSTRAINT ck_venta_montos CHECK (subtotal >= 0 AND monto_comision >= 0 AND monto_total >= 0),
    CONSTRAINT fk_venta_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id),
    CONSTRAINT fk_venta_tasa FOREIGN KEY (tasa_comision_id) REFERENCES tasa_comision(id)
) ENGINE=InnoDB;

CREATE TABLE entrada (
    id INT AUTO_INCREMENT PRIMARY KEY,
    codigo_publico CHAR(36) NOT NULL,
    venta_id INT NOT NULL,
    evento_sector_id INT NOT NULL,
    propietario_actual_id INT NOT NULL,
    precio_unitario DECIMAL(12,2) NOT NULL,
    estado ENUM('activa','consumida','anulada') NOT NULL DEFAULT 'activa',
    creada_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT uq_entrada_codigo UNIQUE (codigo_publico),
    CONSTRAINT ck_entrada_precio CHECK (precio_unitario >= 0),
    CONSTRAINT fk_entrada_venta FOREIGN KEY (venta_id) REFERENCES venta(id),
    CONSTRAINT fk_entrada_evento_sector FOREIGN KEY (evento_sector_id) REFERENCES evento_sector(id),
    CONSTRAINT fk_entrada_propietario FOREIGN KEY (propietario_actual_id) REFERENCES usuario(id)
) ENGINE=InnoDB;

CREATE TABLE transferencia (
    id INT AUTO_INCREMENT PRIMARY KEY,
    entrada_id INT NOT NULL,
    usuario_origen_id INT NOT NULL,
    usuario_destino_id INT NOT NULL,
    fecha_solicitud DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    fecha_respuesta DATETIME(6) NULL,
    estado ENUM('pendiente','aceptada','rechazada','cancelada') NOT NULL DEFAULT 'pendiente',
    pendiente_unica TINYINT GENERATED ALWAYS AS (CASE WHEN estado = 'pendiente' THEN 1 ELSE NULL END) STORED,
    CONSTRAINT uq_transferencia_pendiente UNIQUE (entrada_id, pendiente_unica),
    CONSTRAINT ck_transferencia_usuarios CHECK (usuario_origen_id <> usuario_destino_id),
    CONSTRAINT fk_transferencia_entrada FOREIGN KEY (entrada_id) REFERENCES entrada(id),
    CONSTRAINT fk_transferencia_origen FOREIGN KEY (usuario_origen_id) REFERENCES usuario(id),
    CONSTRAINT fk_transferencia_destino FOREIGN KEY (usuario_destino_id) REFERENCES usuario(id)
) ENGINE=InnoDB;

CREATE TABLE dispositivo (
    id INT AUTO_INCREMENT PRIMARY KEY,
    identificador VARCHAR(100) NOT NULL,
    funcionario_id INT NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT uq_dispositivo_identificador UNIQUE (identificador),
    CONSTRAINT fk_dispositivo_funcionario FOREIGN KEY (funcionario_id) REFERENCES funcionario(usuario_id)
) ENGINE=InnoDB;

CREATE TABLE asignacion_funcionario (
    id INT AUTO_INCREMENT PRIMARY KEY,
    funcionario_id INT NOT NULL,
    evento_sector_id INT NOT NULL,
    asignado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT uq_asignacion_funcionario UNIQUE (funcionario_id, evento_sector_id),
    CONSTRAINT fk_asignacion_funcionario FOREIGN KEY (funcionario_id) REFERENCES funcionario(usuario_id),
    CONSTRAINT fk_asignacion_evento_sector FOREIGN KEY (evento_sector_id) REFERENCES evento_sector(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE token_qr (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    entrada_id INT NOT NULL,
    codigo_hash CHAR(64) NOT NULL,
    generado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    vence_en DATETIME(6) NOT NULL,
    estado ENUM('activo','usado','expirado') NOT NULL DEFAULT 'activo',
    CONSTRAINT uq_token_qr_hash UNIQUE (codigo_hash),
    CONSTRAINT fk_token_qr_entrada FOREIGN KEY (entrada_id) REFERENCES entrada(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE validacion (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    entrada_id INT NOT NULL,
    token_qr_id BIGINT NOT NULL,
    funcionario_id INT NOT NULL,
    dispositivo_id INT NOT NULL,
    codigo_qr_hash_aceptado CHAR(64) NOT NULL,
    fecha_hora DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT uq_validacion_entrada UNIQUE (entrada_id),
    CONSTRAINT uq_validacion_token UNIQUE (token_qr_id),
    CONSTRAINT fk_validacion_entrada FOREIGN KEY (entrada_id) REFERENCES entrada(id),
    CONSTRAINT fk_validacion_token FOREIGN KEY (token_qr_id) REFERENCES token_qr(id),
    CONSTRAINT fk_validacion_funcionario FOREIGN KEY (funcionario_id) REFERENCES funcionario(usuario_id),
    CONSTRAINT fk_validacion_dispositivo FOREIGN KEY (dispositivo_id) REFERENCES dispositivo(id)
) ENGINE=InnoDB;

CREATE TABLE sesion (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    usuario_id INT NOT NULL,
    token_hash CHAR(64) NOT NULL,
    creada_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    vence_en DATETIME(6) NOT NULL,
    revocada_en DATETIME(6) NULL,
    CONSTRAINT uq_sesion_token UNIQUE (token_hash),
    CONSTRAINT fk_sesion_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE auditoria (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    usuario_id INT NULL,
    accion VARCHAR(100) NOT NULL,
    entidad VARCHAR(100) NOT NULL,
    entidad_id VARCHAR(100) NULL,
    detalle JSON NULL,
    fecha_hora DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    CONSTRAINT fk_auditoria_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id)
) ENGINE=InnoDB;

CREATE INDEX ix_evento_estadio_horario ON evento(estadio_id, fecha_hora_inicio, fecha_hora_fin);
CREATE INDEX ix_evento_sector_evento ON evento_sector(evento_id);
CREATE INDEX ix_entrada_evento_sector ON entrada(evento_sector_id);
CREATE INDEX ix_entrada_propietario ON entrada(propietario_actual_id, estado);
CREATE INDEX ix_venta_usuario_fecha ON venta(usuario_id, fecha);
CREATE INDEX ix_transferencia_origen ON transferencia(usuario_origen_id, fecha_solicitud);
CREATE INDEX ix_transferencia_destino ON transferencia(usuario_destino_id, estado, fecha_solicitud);
CREATE INDEX ix_token_qr_entrada_estado ON token_qr(entrada_id, estado, vence_en);
CREATE INDEX ix_sesion_usuario_vigencia ON sesion(usuario_id, vence_en, revocada_en);
