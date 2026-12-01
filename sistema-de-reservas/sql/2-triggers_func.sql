-- 1
CREATE OR REPLACE FUNCTION fn_auditoria_reserva()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_acao VARCHAR(15);
BEGIN 
    IF (TG_OP = 'INSERT') THEN 
        INSERT INTO log_reservas (reserva_id, usuario_acao_id, acao, dados_antes, dados_novos)
        VALUES (NEW.id, NEW.usuario_id, 'INSERT', NULL, to_jsonb(NEW));
        RETURN NEW;

    ELSIF (TG_OP = 'UPDATE') THEN
        IF (OLD.status = 'ATIVA' AND NEW.status = 'CANCELADA') THEN
            v_acao := 'CANCELAMENTO';
        ELSE
            v_acao := 'UPDATE';
        END IF;
        
        INSERT INTO log_reservas (reserva_id, usuario_acao_id, acao, dados_antes, dados_novos)
        VALUES (NEW.id, NEW.usuario_id, v_acao, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_auditoria_reserva
AFTER INSERT OR UPDATE ON reserva
FOR EACH ROW
EXECUTE FUNCTION fn_auditoria_reserva();

-- 2
CREATE OR REPLACE FUNCTION fn_validar_regras_reserva()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_qtd_ativas INT;
    v_duracao INTERVAL;
BEGIN
    IF (NEW.status = 'ATIVA') THEN
        v_duracao := upper(NEW.periodo) - lower(NEW.periodo);

        IF v_duracao > INTERVAL '4 hours' THEN
            RAISE EXCEPTION 'A duração máxima por reserva é de 4 horas (pedido: %).', v_duracao;
        END IF;

        SELECT COUNT(*) INTO v_qtd_ativas
            FROM reserva
        WHERE usuario_id = NEW.usuario_id
            AND status = 'ATIVA'
            AND upper(periodo) > now()
            AND id IS DISTINCT FROM NEW.id;

        IF (v_qtd_ativas >= 3) THEN
            RAISE EXCEPTION 'Limite máximo de reuniões por usuario atingido. (máximo 3)';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validar_regras_reserva
BEFORE INSERT OR UPDATE ON reserva
FOR EACH ROW
EXECUTE FUNCTION fn_validar_regras_reserva();

-- 3
CREATE OR REPLACE FUNCTION criar_reserva(
    p_usuario_id INT,
    p_sala_id INT,
    p_inicio TIMESTAMPTZ,
    p_fim TIMESTAMPTZ,
    p_finalidade VARCHAR
)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_sala_ativa BOOLEAN;
    v_nova_reserva_id INT;
BEGIN
    SELECT ativa INTO v_sala_ativa FROM sala WHERE id = p_sala_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sala com ID % não encontrada.', p_sala_id;
    END IF;

    IF NOT v_sala_ativa THEN
        RAISE EXCEPTION 'A sala selecionada está inativa.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM usuario WHERE id = p_usuario_id) THEN
        RAISE EXCEPTION 'Usuário com ID % não encontrado.', p_usuario_id;
    END IF;

    IF p_fim <= p_inicio THEN
        RAISE EXCEPTION 'A hora do termino % precisa vir depois da de início %.', p_fim, p_inicio;
    END IF;

    INSERT INTO reserva (usuario_id, sala_id, periodo, finalidade, status)
    VALUES (p_usuario_id, p_sala_id, tstzrange(p_inicio, p_fim, '[)'), p_finalidade, 'ATIVA')
    RETURNING id INTO v_nova_reserva_id;

    RETURN v_nova_reserva_id;

EXCEPTION
    WHEN exclusion_violation THEN
        RAISE EXCEPTION 'já existe uma reserva para esta sala nesse período.';
END;
$$;

-- 4
CREATE OR REPLACE FUNCTION cancelar_reserva(
    p_reserva_id INT,
    p_usuario_id INT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_dono_id INT;
    v_status status_reserva;
BEGIN
    SELECT usuario_id, status INTO v_dono_id, v_status
    FROM reserva
    WHERE id = p_reserva_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reserva % não encontrada.', p_reserva_id;
    END IF;

    IF v_dono_id <> p_usuario_id THEN
        RAISE EXCEPTION 'Apenas o usuário que criou a reserva pode cancelar ela.';
    END IF;

    IF v_status <> 'ATIVA' THEN
        RAISE EXCEPTION 'Não é possível cancelar uma reserva  %.', v_status;
    END IF;

    UPDATE reserva
        SET status = 'CANCELADA'
    WHERE id = p_reserva_id;

    RETURN TRUE;
END;
$$;

-- 5
CREATE OR REPLACE FUNCTION taxa_ocupacao(
    p_sala_id INT,
    p_mes DATE
)
RETURNS NUMERIC(5,2)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_inicio_mes TIMESTAMPTZ;
    v_fim_mes TIMESTAMPTZ;
    v_dias_mes INT;
    v_horas_disponiveis NUMERIC;
    v_horas_reservadas NUMERIC;
BEGIN
    v_inicio_mes := date_trunc('month', p_mes);
    v_fim_mes := v_inicio_mes + INTERVAL '1 month';
    v_dias_mes := EXTRACT(DAY FROM (v_fim_mes - INTERVAL '1 day'));
    v_horas_disponiveis := v_dias_mes * 14.0; -- 8h as 22h

-- soma só as horas de reservas válidas que caem dentro do mês
    SELECT COALESCE(SUM(
        EXTRACT(EPOCH FROM (
            LEAST(upper(periodo), v_fim_mes) - GREATEST(lower(periodo), v_inicio_mes)
        )) / 3600.0
    ), 0)
    INTO v_horas_reservadas
    FROM reserva
    WHERE sala_id = p_sala_id
    AND status IN ('ATIVA', 'CONCLUIDA')
    AND periodo && tstzrange(v_inicio_mes, v_fim_mes, '[)');

-- evita divisão por 0
    IF v_horas_disponiveis = 0 THEN
        RETURN 0.00;
    END IF;

-- retorna o percentual com 2 casas decimais arredondadas 
    RETURN ROUND((v_horas_reservadas / v_horas_disponiveis) * 100, 2);
END;
$$;