-- 1 
SELECT
    s.codigo,
    s.nome,
    s.tipo,
    COUNT(r.id) AS total_reservas,
    ROUND(SUM(EXTRACT(EPOCH FROM (upper(r.periodo) - lower(r.periodo))) / 3600.0), 2) AS total_horas,
    RANK() OVER (
        PARTITION BY s.tipo
        ORDER BY SUM(EXTRACT(EPOCH FROM (upper(r.periodo) - lower(r.periodo)))) DESC
    ) AS ranking_na_categoria
FROM sala s
JOIN reserva r ON r.sala_id = s.id
WHERE r.status IN ('ATIVA', 'CONCLUIDA')
GROUP BY s.id, s.codigo, s.nome, s.tipo
ORDER BY total_horas DESC;

-- 2
WITH resumo_usuario AS (
    SELECT
        u.tipo AS perfil_usuario,
        COUNT(r.id) AS total_solicitacoes,
        COUNT(r.id) FILTER (WHERE r.status = 'CANCELADA') AS total_canceladas,
        COUNT(r.id) FILTER (WHERE r.status IN ('ATIVA', 'CONCLUIDA')) AS total_efetivadas
    FROM usuario u
    JOIN reserva r ON r.usuario_id = u.id
    GROUP BY u.tipo
)
SELECT
    perfil_usuario,
    total_solicitacoes,
    total_efetivadas,
    total_canceladas,
    ROUND((total_canceladas::NUMERIC / NULLIF(total_solicitacoes, 0)) * 100, 2) AS taxa_cancelamento_pct
FROM resumo_usuario
ORDER BY taxa_cancelamento_pct DESC;

-- 3
SELECT
    EXTRACT(HOUR FROM lower(periodo))::INT AS hora_inicio,
    COUNT(*) AS qtd_reservas,
    ROUND((COUNT(*)::NUMERIC / SUM(COUNT(*)) OVER ()) * 100, 2) AS percentual_demanda
FROM reserva
WHERE status IN ('ATIVA', 'CONCLUIDA')
GROUP BY hora_inicio
ORDER BY hora_inicio;

-- 4
SELECT
    l.id AS log_id,
    l.data_hora,
    u.nome AS usuario_responsavel,
    u.tipo AS perfil,
    l.dados_antes->>'finalidade' AS finalidade_original,
    l.dados_antes->>'sala_id' AS sala_id_original
FROM log_reservas l
JOIN usuario u ON u.id = l.usuario_acao_id
WHERE l.acao = 'CANCELAMENTO'
  AND l.dados_antes @> '{"status": "ATIVA"}'::jsonb
ORDER BY l.data_hora DESC
LIMIT 20;

-- 5
SELECT
    mv.sala_codigo,
    mv.sala_nome,
    mv.mes_referencia,
    mv.total_reservas_validas,
    mv.total_cancelamentos,
    mv.total_horas_reservadas,
    taxa_ocupacao(mv.sala_id, mv.mes_referencia) AS taxa_ocupacao_pct
FROM mv_resumo_ocupacao_mensal mv
WHERE mv.mes_referencia IS NOT NULL
ORDER BY mv.mes_referencia DESC, taxa_ocupacao_pct DESC
LIMIT 20;

-- 6
EXPLAIN ANALYZE
SELECT id, sala_id, periodo, finalidade
FROM reserva
WHERE usuario_id = 42
  AND status = 'ATIVA';

CREATE INDEX IF NOT EXISTS idx_reserva_usuario_ativas
    ON reserva (usuario_id)
    WHERE status = 'ATIVA';

ANALYZE reserva;

EXPLAIN ANALYZE
SELECT id, sala_id, periodo, finalidade
FROM reserva
WHERE usuario_id = 42
  AND status = 'ATIVA';

-- 7
EXPLAIN ANALYZE
SELECT sala_id, usuario_id, periodo, status
FROM reserva
WHERE periodo && tstzrange(now() - INTERVAL '7 days', now(), '[)')
  AND status IN ('ATIVA', 'CONCLUIDA');

CREATE INDEX IF NOT EXISTS idx_reserva_periodo_gist
    ON reserva USING gist (periodo);

ANALYZE reserva;

EXPLAIN ANALYZE
SELECT sala_id, usuario_id, periodo, status
FROM reserva
WHERE periodo && tstzrange(now() - INTERVAL '7 days', now(), '[)')
  AND status IN ('ATIVA', 'CONCLUIDA');

-- 8
EXPLAIN ANALYZE
SELECT id, reserva_id, data_hora
FROM log_reservas
WHERE dados_antes @> '{"sala_id": 5, "status": "ATIVA"}'::jsonb;

CREATE INDEX IF NOT EXISTS idx_log_reservas_dados_antes_gin
    ON log_reservas USING gin (dados_antes jsonb_path_ops);

ANALYZE log_reservas;

EXPLAIN ANALYZE
SELECT id, reserva_id, data_hora
FROM log_reservas
WHERE dados_antes @> '{"sala_id": 5, "status": "ATIVA"}'::jsonb;