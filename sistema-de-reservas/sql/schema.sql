CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TYPE tipo_usuario AS ENUM ('ALUNO', 'PROFESSOR', 'ADMIN');
CREATE TYPE tipo_sala AS ENUM ('SALA', 'LABORATORIO');
CREATE TYPE status_reserva AS ENUM ('ATIVA', 'CANCELADA', 'CONCLUIDA');

CREATE DOMAIN email_institucional AS VARCHAR(150) CHECK (VALUE ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');


CREATE TABLE usuario (
    id SERIAL PRIMARY KEY,
    nome VARCHAR(120) NOT NULL,
    email email_institucional NOT NULL UNIQUE,
    matricula VARCHAR(30) NOT NULL UNIQUE,
    tipo tipo_usuario NOT NULL DEFAULT 'ALUNO',
    criado_em TIMESTAMP NOT NULL DEFAULT now()
);

CREATE TABLE sala (
    id SERIAL PRIMARY KEY,
    codigo VARCHAR(20) NOT NULL UNIQUE,
    nome VARCHAR(120) NOT NULL,
    tipo tipo_sala NOT NULL,
    capacidade INT NOT NULL CHECK (capacidade > 0),
    ativa BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE recursos (
    id SERIAL PRIMARY KEY,
    nome VARCHAR(80) NOT NULL UNIQUE,
    descricao TEXT  
);

CREATE TABLE sala_recursos (
    sala_id INT NOT NULL,
    recurso_id INT NOT NULL,
    PRIMARY KEY (sala_id, recurso_id),
    quantidade INT NOT NULL CHECK (quantidade >= 0),

-- se uma sala ou um recurso for deletado apaga o vinculo deles
    CONSTRAINT fk_sala_recurso_sala FOREIGN KEY (sala_id)
        REFERENCES sala(id) ON DELETE CASCADE,
    CONSTRAINT fk_sala_recurso_recurso FOREIGN KEY (recurso_id)
        REFERENCES recursos(id) ON DELETE CASCADE
);


CREATE TABLE reserva (
    id SERIAL PRIMARY KEY,
    usuario_id INT NOT NULL,
    sala_id INT NOT NULL,
    periodo TSTZRANGE NOT NULL,
    finalidade VARCHAR(200) NOT NULL,
    status status_reserva NOT NULL DEFAULT 'ATIVA',
    criada_em TIMESTAMP NOT NULL DEFAULT now(),

-- confere se é um periodo valido
    CONSTRAINT ck_periodo_valido CHECK ((NOT isempty(periodo)) AND lower(periodo) < upper(periodo)),

-- impede deletar sala ou usuario com status de reservado 
    CONSTRAINT fk_reserva_usuario FOREIGN KEY (usuario_id)
        REFERENCES usuario(id) ON DELETE RESTRICT,
    CONSTRAINT fk_reserva_sala FOREIGN KEY (sala_id)
        REFERENCES sala(id) ON DELETE RESTRICT,

-- nao deixa reservar horarios que se sebrepoem para a mesma sala
    CONSTRAINT sem_conflito EXCLUDE USING gist (
        sala_id WITH =,
        periodo WITH &&
    ) WHERE (status = 'ATIVA')
     
);

CREATE TABLE log_reservas (
    id SERIAL PRIMARY KEY,
    reserva_id  INT,
    usuario_acao_id INT,
    acao VARCHAR(15) NOT NULL CHECK (acao IN ('INSERT', 'UPDATE', 'CANCELAMENTO')),
    data_hora TIMESTAMP NOT NULL DEFAULT now(),
    dados_antes JSONB,
    dados_novos JSONB,

    CONSTRAINT fk_log_reserva FOREIGN KEY (reserva_id)
        REFERENCES reserva(id) ON DELETE SET NULL,
    CONSTRAINT fk_log_usuario FOREIGN KEY (usuario_acao_id)
        REFERENCES usuario(id) ON DELETE SET NULL 
);