-- 1
CREATE OR REPLACE VIEW vw_agenda_reservas AS
SELECT
    r.id AS reserva_id,
    s.codigo AS sala_codigo,
    s.nome AS sala_nome,
    s.tipo AS sala_tipo,
    u.nome AS usuario_nome,
    u.matricula AS usuario_matricula,
    u.tipo AS usuario_tipo,
    lower(r.periodo) AS inicio,
    upper(r.periodo) AS fim,
    ROUND(EXTRACT(EPOCH FROM (upper(r.periodo) - lower(r.periodo))) / 3600.0, 2) AS duracao_horas,
    r.finalidade,
    r.status
FROM reserva r
JOIN sala s ON s.id = r.sala_id
JOIN usuario u ON u.id = r.usuario_id
WHERE r.status = 'ATIVA';

-- 2
CREATE OR REPLACE VIEW vw_salas_recursos AS
SELECT
    s.id AS sala_id,
    s.codigo,
    s.nome,
    s.tipo,
    s.capacidade,
    COALESCE(
        STRING_AGG(rec.nome || ' (' || sr.quantidade || 'x)', ', ' ORDER BY rec.nome),
        'Sem recursos cadastrados'
    ) AS recursos_disponiveis
FROM sala s
LEFT JOIN sala_recursos sr ON sr.sala_id = s.id
LEFT JOIN recursos rec ON rec.id = sr.recurso_id
WHERE s.ativa = true
GROUP BY s.id, s.codigo, s.nome, s.tipo, s.capacidade;

-- 3
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_resumo_ocupacao_mensal AS
SELECT
    s.id AS sala_id,
    s.codigo AS sala_codigo,
    s.nome AS sala_nome,
    s.tipo AS sala_tipo,
    date_trunc('month', lower(r.periodo))::DATE AS mes_referencia,
    COUNT(r.id) FILTER (WHERE r.status IN ('ATIVA', 'CONCLUIDA')) AS total_reservas_validas,
    COUNT(r.id) FILTER (WHERE r.status = 'CANCELADA') AS total_cancelamentos,
    COALESCE(
        ROUND(
            SUM(EXTRACT(EPOCH FROM (upper(r.periodo) - lower(r.periodo))) / 3600.0)
            FILTER (WHERE r.status IN ('ATIVA', 'CONCLUIDA')),
            2
        ),
        0
    ) AS total_horas_reservadas
FROM sala s
LEFT JOIN reserva r ON r.sala_id = s.id
GROUP BY s.id, s.codigo, s.nome, s.tipo, date_trunc('month', lower(r.periodo))::DATE
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_resumo_ocupacao_unica
    ON mv_resumo_ocupacao_mensal (sala_id, mes_referencia);