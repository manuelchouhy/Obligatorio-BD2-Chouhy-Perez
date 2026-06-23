package uy.edu.ucu.ticketing;

import java.lang.reflect.Array;
import java.math.BigDecimal;
import java.sql.Date;
import java.sql.Time;
import java.sql.Timestamp;
import java.time.temporal.TemporalAccessor;
import java.util.*;

final class Json {
    private Json() {}

    static Object parse(String text) {
        if (text == null || text.isBlank()) return new LinkedHashMap<String, Object>();
        Parser parser = new Parser(text);
        Object value = parser.parseValue();
        parser.skipWhitespace();
        if (!parser.end()) throw new ApiException(400, "JSON invalido");
        return value;
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> object(String text) {
        Object value = parse(text);
        if (!(value instanceof Map<?, ?>)) throw new ApiException(400, "Se esperaba un objeto JSON");
        return (Map<String, Object>) value;
    }

    static String stringify(Object value) {
        StringBuilder out = new StringBuilder();
        write(value, out);
        return out.toString();
    }

    private static void write(Object value, StringBuilder out) {
        if (value == null) {
            out.append("null");
        } else if (value instanceof String || value instanceof Character || value instanceof UUID
                || value instanceof TemporalAccessor || value instanceof Timestamp || value instanceof Date || value instanceof Time) {
            quote(String.valueOf(value), out);
        } else if (value instanceof Number || value instanceof Boolean) {
            out.append(value);
        } else if (value instanceof Map<?, ?> map) {
            out.append('{');
            boolean first = true;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (!first) out.append(',');
                first = false;
                quote(String.valueOf(entry.getKey()), out);
                out.append(':');
                write(entry.getValue(), out);
            }
            out.append('}');
        } else if (value instanceof Iterable<?> iterable) {
            out.append('[');
            boolean first = true;
            for (Object item : iterable) {
                if (!first) out.append(',');
                first = false;
                write(item, out);
            }
            out.append(']');
        } else if (value.getClass().isArray()) {
            out.append('[');
            for (int i = 0; i < Array.getLength(value); i++) {
                if (i > 0) out.append(',');
                write(Array.get(value, i), out);
            }
            out.append(']');
        } else {
            quote(String.valueOf(value), out);
        }
    }

    private static void quote(String text, StringBuilder out) {
        out.append('"');
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\b' -> out.append("\\b");
                case '\f' -> out.append("\\f");
                case '\n' -> out.append("\\n");
                case '\r' -> out.append("\\r");
                case '\t' -> out.append("\\t");
                default -> {
                    if (c < 32) out.append(String.format("\\u%04x", (int) c));
                    else out.append(c);
                }
            }
        }
        out.append('"');
    }

    private static final class Parser {
        private final String text;
        private int pos;
        Parser(String text) { this.text = text; }
        boolean end() { return pos >= text.length(); }
        void skipWhitespace() { while (!end() && Character.isWhitespace(text.charAt(pos))) pos++; }

        Object parseValue() {
            skipWhitespace();
            if (end()) throw error();
            return switch (text.charAt(pos)) {
                case '{' -> parseObject();
                case '[' -> parseArray();
                case '"' -> parseString();
                case 't' -> literal("true", Boolean.TRUE);
                case 'f' -> literal("false", Boolean.FALSE);
                case 'n' -> literal("null", null);
                default -> parseNumber();
            };
        }

        private Map<String, Object> parseObject() {
            LinkedHashMap<String, Object> map = new LinkedHashMap<>();
            expect('{');
            skipWhitespace();
            if (peek('}')) { pos++; return map; }
            while (true) {
                skipWhitespace();
                String key = parseString();
                skipWhitespace();
                expect(':');
                map.put(key, parseValue());
                skipWhitespace();
                if (peek('}')) { pos++; return map; }
                expect(',');
            }
        }

        private List<Object> parseArray() {
            ArrayList<Object> list = new ArrayList<>();
            expect('[');
            skipWhitespace();
            if (peek(']')) { pos++; return list; }
            while (true) {
                list.add(parseValue());
                skipWhitespace();
                if (peek(']')) { pos++; return list; }
                expect(',');
            }
        }

        private String parseString() {
            expect('"');
            StringBuilder out = new StringBuilder();
            while (!end()) {
                char c = text.charAt(pos++);
                if (c == '"') return out.toString();
                if (c == '\\') {
                    if (end()) throw error();
                    char e = text.charAt(pos++);
                    switch (e) {
                        case '"', '\\', '/' -> out.append(e);
                        case 'b' -> out.append('\b');
                        case 'f' -> out.append('\f');
                        case 'n' -> out.append('\n');
                        case 'r' -> out.append('\r');
                        case 't' -> out.append('\t');
                        case 'u' -> {
                            if (pos + 4 > text.length()) throw error();
                            out.append((char) Integer.parseInt(text.substring(pos, pos + 4), 16));
                            pos += 4;
                        }
                        default -> throw error();
                    }
                } else out.append(c);
            }
            throw error();
        }

        private Object parseNumber() {
            int start = pos;
            if (peek('-')) pos++;
            while (!end() && Character.isDigit(text.charAt(pos))) pos++;
            boolean decimal = false;
            if (!end() && text.charAt(pos) == '.') {
                decimal = true;
                pos++;
                while (!end() && Character.isDigit(text.charAt(pos))) pos++;
            }
            if (!end() && (text.charAt(pos) == 'e' || text.charAt(pos) == 'E')) {
                decimal = true;
                pos++;
                if (!end() && (text.charAt(pos) == '+' || text.charAt(pos) == '-')) pos++;
                while (!end() && Character.isDigit(text.charAt(pos))) pos++;
            }
            if (start == pos) throw error();
            String number = text.substring(start, pos);
            try {
                if (decimal) return new BigDecimal(number);
                long parsed = Long.parseLong(number);
                return parsed >= Integer.MIN_VALUE && parsed <= Integer.MAX_VALUE ? (int) parsed : parsed;
            } catch (NumberFormatException ex) {
                throw error();
            }
        }

        private Object literal(String token, Object value) {
            if (!text.startsWith(token, pos)) throw error();
            pos += token.length();
            return value;
        }
        private boolean peek(char c) { return !end() && text.charAt(pos) == c; }
        private void expect(char c) { skipWhitespace(); if (end() || text.charAt(pos++) != c) throw error(); }
        private ApiException error() { return new ApiException(400, "JSON invalido cerca de la posicion " + pos); }
    }
}
