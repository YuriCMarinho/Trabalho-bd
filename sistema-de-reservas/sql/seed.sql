BEGIN;

-- 1
INSERT INTO recursos (nome, descricao) VALUES
    ('Projetor Multimídia', 'Projetor Full HD com entrada HDMI'),
    ('Quadro Branco', 'Quadro magnético de vidro 200x120cm'),
    ('Ar-Condicionado', 'Split Inverter 24.000 BTUs'),
    ('Computador Desktop', 'Estação de trabalho Core i7, 16GB RAM, Linux'),
    ('Sistema de Videoconferência', 'Câmera 4K e microfone omnidirecional'),
    ('Lousa Digital', 'Tela interativa sensível ao toque 75 polegadas')
ON CONFLICT (nome) DO NOTHING;

-- 2
INSERT INTO sala (codigo, nome, tipo, capacidade, ativa) VALUES
    ('SALA-101', 'Sala de Aula 101', 'SALA', 40, true),
    ('SALA-102', 'Sala de Aula 102', 'SALA', 40, true),
    ('SALA-103', 'Sala de Aula 103', 'SALA', 35, true),
    ('SALA-104', 'Sala de Aula 104', 'SALA', 35, true),
    ('SALA-105', 'Sala de Reuniões Bloco A', 'SALA', 15, true),
    ('SALA-201', 'Sala de Seminários 201', 'SALA', 60, true),
    ('SALA-202', 'Sala de Aula 202', 'SALA', 45, true),
    ('SALA-203', 'Sala de Estudos em Grupo', 'SALA', 12, true),
    ('SALA-204', 'Auditório Principal', 'SALA', 120, true),
    ('SALA-999', 'Sala em Reforma', 'SALA', 30, false),
    ('LAB-01', 'Laboratório de Programação I', 'LABORATORIO', 30, true),
    ('LAB-02', 'Laboratório de Programação II', 'LABORATORIO', 30, true),
    ('LAB-03', 'Laboratório de Banco de Dados', 'LABORATORIO', 25, true),
    ('LAB-04', 'Laboratório de Redes e Infraestrutura', 'LABORATORIO', 20, true),
    ('LAB-05', 'Laboratório de Pesquisa e IA', 'LABORATORIO', 15, true)
ON CONFLICT (codigo) DO NOTHING;

-- 3
INSERT INTO sala_recursos (sala_id, recurso_id, quantidade)
SELECT s.id, r.id,
       CASE
           WHEN r.nome = 'Computador Desktop' AND s.tipo = 'LABORATORIO' THEN s.capacidade
           WHEN r.nome = 'Ar-Condicionado' THEN 2
           ELSE 1
       END
FROM sala s
CROSS JOIN recursos r
WHERE (s.tipo = 'LABORATORIO' AND r.nome IN ('Computador Desktop', 'Projetor Multimídia', 'Ar-Condicionado', 'Quadro Branco'))
   OR (s.tipo = 'SALA' AND r.nome IN ('Projetor Multimídia', 'Ar-Condicionado', 'Quadro Branco'))
   OR (s.codigo IN ('SALA-105', 'SALA-204') AND r.nome = 'Sistema de Videoconferência')
ON CONFLICT (sala_id, recurso_id) DO NOTHING;

-- 4
INSERT INTO usuario (nome, email, matricula, tipo)
SELECT
    'Usuário Teste ' || gs,
    'usuario' || gs || '@academico.ufpb.br',
    '2026' || LPAD(gs::TEXT, 6, '0'),
    CASE
        WHEN gs <= 10 THEN 'ADMIN'::tipo_usuario
        WHEN gs <= 80 THEN 'PROFESSOR'::tipo_usuario
        ELSE 'ALUNO'::tipo_usuario
    END
FROM generate_series(1, 500) AS gs
ON CONFLICT (email) DO NOTHING;

-- 5
INSERT INTO reserva (usuario_id, sala_id, periodo, finalidade, status, criada_em)
SELECT
    ((dia_offset * 7 + slot_idx + s.id) % 500) + 1 AS usuario_id,
    s.id AS sala_id,
    tstzrange(
        date_trunc('day', now() - (dia_offset || ' days')::INTERVAL) + ((8 + slot_idx * 2) || ' hours')::INTERVAL,
        date_trunc('day', now() - (dia_offset || ' days')::INTERVAL) + ((10 + slot_idx * 2) || ' hours')::INTERVAL,
        '[)'
    ) AS periodo,
    (ARRAY[
        'Aula Regular',
        'Monitoria de Banco de Dados',
        'Reunião de Pesquisa',
        'Grupo de Estudos',
        'Defesa de Projeto',
        'Minicurso Prático'
    ])[((dia_offset + slot_idx + s.id) % 6) + 1] AS finalidade,
    CASE
        WHEN (dia_offset + slot_idx + s.id) % 10 = 0 THEN 'CANCELADA'::status_reserva
        ELSE 'CONCLUIDA'::status_reserva
    END AS status,
    now() - ((dia_offset + 1) || ' days')::INTERVAL AS criada_em
FROM generate_series(1, 120) AS dia_offset
CROSS JOIN generate_series(0, 5) AS slot_idx
CROSS JOIN (SELECT id FROM sala WHERE ativa = true) AS s;

-- 6
INSERT INTO reserva (usuario_id, sala_id, periodo, finalidade, status)
SELECT
    gs AS usuario_id,
    ((gs - 1) % 14) + 1 AS sala_id,
    tstzrange(
        date_trunc('day', now() + (((gs / 14) + 1) || ' days')::INTERVAL) + '09:00:00'::INTERVAL,
        date_trunc('day', now() + (((gs / 14) + 1) || ' days')::INTERVAL) + '11:00:00'::INTERVAL,
        '[)'
    ),
    'Reserva Futura Ativa #' || gs,
    'ATIVA'::status_reserva
FROM generate_series(1, 40) AS gs;

COMMIT;

-- 7
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_resumo_ocupacao_mensal;