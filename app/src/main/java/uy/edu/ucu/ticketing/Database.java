package uy.edu.ucu.ticketing;

import java.sql.*;
import java.util.*;

final class Database {
    static {
        try {
            Class.forName("com.mysql.cj.jdbc.Driver");
        } catch (ClassNotFoundException e) {
            throw new ExceptionInInitializerError("No se encontro MySQL Connector/J en el classpath");
        }
    }

    private static final String URL = env("DB_URL", "jdbc:mysql://localhost:3306/ticketing?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC");
    private static final String USER = env("DB_USER", "ticketing_app");
    private static final String PASSWORD = env("DB_PASSWORD", "ticketing_app_2026");

    private Database() {}

    static Connection connection() throws SQLException {
        return DriverManager.getConnection(URL, USER, PASSWORD);
    }

    static void waitUntilReady() {
        int attempts = 0;
        while (true) {
            attempts++;
            try (Connection con = connection();
                 PreparedStatement ps = con.prepareStatement("SELECT COUNT(*) FROM usuario");
                 ResultSet rs = ps.executeQuery()) {
                if (!con.isValid(2) || !rs.next()) throw new SQLException("Esquema todavia no disponible");
                System.out.println("Base de datos disponible. Usuarios cargados: " + rs.getInt(1));
                return;
            } catch (SQLException ex) {
                if (attempts >= 60) throw new IllegalStateException("No se pudo conectar a MySQL", ex);
                System.out.println("Esperando MySQL... intento " + attempts);
                try { Thread.sleep(2_000); } catch (InterruptedException e) { Thread.currentThread().interrupt(); throw new IllegalStateException(e); }
            }
        }
    }

    static List<Map<String, Object>> query(String sql, Object... params) {
        try (Connection con = connection(); PreparedStatement ps = con.prepareStatement(sql)) {
            bind(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                return rows(rs);
            }
        } catch (SQLException ex) {
            throw sqlException(ex);
        }
    }

    static Optional<Map<String, Object>> one(String sql, Object... params) {
        List<Map<String, Object>> rows = query(sql, params);
        return rows.isEmpty() ? Optional.empty() : Optional.of(rows.getFirst());
    }

    static int update(String sql, Object... params) {
        try (Connection con = connection(); PreparedStatement ps = con.prepareStatement(sql)) {
            bind(ps, params);
            return ps.executeUpdate();
        } catch (SQLException ex) {
            throw sqlException(ex);
        }
    }

    static <T> T withConnection(SqlFunction<Connection, T> work) {
        try (Connection con = connection()) {
            return work.apply(con);
        } catch (SQLException ex) {
            throw sqlException(ex);
        }
    }

    static List<Map<String, Object>> rows(ResultSet rs) throws SQLException {
        ArrayList<Map<String, Object>> rows = new ArrayList<>();
        ResultSetMetaData md = rs.getMetaData();
        while (rs.next()) {
            LinkedHashMap<String, Object> row = new LinkedHashMap<>();
            for (int i = 1; i <= md.getColumnCount(); i++) {
                Object value = rs.getObject(i);
                if (value instanceof byte[] bytes) value = Base64.getEncoder().encodeToString(bytes);
                row.put(md.getColumnLabel(i), value);
            }
            rows.add(row);
        }
        return rows;
    }

    static void bind(PreparedStatement ps, Object... params) throws SQLException {
        for (int i = 0; i < params.length; i++) {
            Object value = params[i];
            if (value == null) ps.setNull(i + 1, Types.NULL);
            else if (value instanceof Integer n) ps.setInt(i + 1, n);
            else if (value instanceof Long n) ps.setLong(i + 1, n);
            else if (value instanceof Boolean b) ps.setBoolean(i + 1, b);
            else if (value instanceof java.math.BigDecimal d) ps.setBigDecimal(i + 1, d);
            else if (value instanceof Timestamp t) ps.setTimestamp(i + 1, t);
            else ps.setObject(i + 1, value);
        }
    }

    static ApiException sqlException(SQLException ex) {
        String message = ex.getMessage();
        if (message == null || message.isBlank()) message = "Error de base de datos";
        if (message.contains("Duplicate entry")) message = "Ya existe un registro con esos datos";
        int status = ex.getSQLState() != null && ex.getSQLState().startsWith("23") ? 409 : 400;
        return new ApiException(status, message);
    }

    private static String env(String name, String fallback) {
        String value = System.getenv(name);
        return value == null || value.isBlank() ? fallback : value;
    }

    @FunctionalInterface
    interface SqlFunction<A, R> {
        R apply(A value) throws SQLException;
    }
}
