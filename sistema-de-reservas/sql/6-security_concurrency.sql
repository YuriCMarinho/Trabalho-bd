-- 1
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_reservas') THEN
        CREATE ROLE app_reservas WITH LOGIN PASSWORD 'app_reservas_senha_segura';
    END IF;
END
$$;

-- 2
GRANT CONNECT ON DATABASE sistema_reservas TO app_reservas;
GRANT USAGE ON SCHEMA public TO app_reservas;

-- 3
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM app_reservas;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM app_reservas;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM app_reservas;

-- 4
GRANT SELECT ON vw_agenda_reservas TO app_reservas;
GRANT SELECT ON vw_salas_recursos TO app_reservas;
GRANT SELECT ON mv_resumo_ocupacao_mensal TO app_reservas;
GRANT SELECT (id, nome, matricula, tipo) ON usuario TO app_reservas;

-- 5
GRANT EXECUTE ON FUNCTION criar_reserva(INT, INT, TIMESTAMPTZ, TIMESTAMPTZ, VARCHAR) TO app_reservas;
GRANT EXECUTE ON FUNCTION cancelar_reserva(INT, INT) TO app_reservas;
GRANT EXECUTE ON FUNCTION taxa_ocupacao(INT, DATE) TO app_reservas;