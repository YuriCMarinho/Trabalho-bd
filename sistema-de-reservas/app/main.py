import os
import sys
from datetime import datetime
import psycopg2
from psycopg2.extras import RealDictCursor


def get_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", "5433")),
        dbname=os.getenv("DB_NAME", "sistema_reservas"),
        user=os.getenv("DB_USER", "app_reservas"),
        password=os.getenv("DB_PASSWORD", "app_reservas_senha_segura"),
    )


def listar_salas(conn):
    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT * FROM vw_salas_recursos ORDER BY sala_id;")
        rows = cur.fetchall()

    print("\n--- SALAS E RECURSOS ---")
    if not rows:
        print("Nenhuma sala encontrada.")
        return

    for r in rows:
        print(dict(r))


def listar_agenda(conn):
    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT * FROM vw_agenda_reservas LIMIT 20;")
        rows = cur.fetchall()

    print("\n--- AGENDA DE RESERVAS (ULTIMAS 20) ---")
    if not rows:
        print("Nenhuma reserva encontrada.")
        return

    for r in rows:
        print(dict(r))


def criar_reserva_cli(conn):
    print("\n--- NOVA RESERVA ---")
    try:
        usuario_id = int(input("ID do usuario: ").strip())
        sala_id = int(input("ID da sala: ").strip())
        inicio_str = input("Inicio (YYYY-MM-DD HH:MM): ").strip()
        fim_str = input("Fim (YYYY-MM-DD HH:MM): ").strip()
        finalidade = input("Finalidade: ").strip()

        inicio_dt = datetime.strptime(inicio_str, "%Y-%m-%d %H:%M")
        fim_dt = datetime.strptime(fim_str, "%Y-%m-%d %H:%M")

        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT criar_reserva(
                    %s::INT,
                    %s::INT,
                    %s::TIMESTAMPTZ,
                    %s::TIMESTAMPTZ,
                    %s::VARCHAR
                );
                """,
                (usuario_id, sala_id, inicio_dt, fim_dt, finalidade),
            )
            nova_id = cur.fetchone()[0]
        conn.commit()
        print(f"Reserva criada com sucesso. ID: {nova_id}")

    except ValueError:
        conn.rollback()
        print("Erro de formato: verifique os IDs numericos e as datas (YYYY-MM-DD HH:MM).")
    except psycopg2.Error as e:
        conn.rollback()
        print(f"Erro do banco de dados: {e.pgerror or e}")


def cancelar_reserva_cli(conn):
    print("\n--- CANCELAR RESERVA ---")
    try:
        reserva_id = int(input("ID da reserva: ").strip())
        usuario_id = int(input("ID do usuario solicitante: ").strip())

        with conn.cursor() as cur:
            cur.execute(
                "SELECT cancelar_reserva(%s::INT, %s::INT);",
                (reserva_id, usuario_id),
            )
            ok = cur.fetchone()[0]
        conn.commit()
        if ok:
            print(f"Reserva {reserva_id} cancelada com sucesso.")

    except ValueError:
        conn.rollback()
        print("Erro de formato: informe IDs numericos validos.")
    except psycopg2.Error as e:
        conn.rollback()
        print(f"Erro do banco de dados: {e.pgerror or e}")


def consultar_taxa_ocupacao_cli(conn):
    print("\n--- TAXA DE OCUPACAO MENSAL ---")
    try:
        sala_id = int(input("ID da sala: ").strip())
        mes_str = input("Mes de referencia (YYYY-MM-01): ").strip()
        mes_date = datetime.strptime(mes_str, "%Y-%m-%d").date()

        with conn.cursor() as cur:
            cur.execute(
                "SELECT taxa_ocupacao(%s::INT, %s::DATE);",
                (sala_id, mes_date),
            )
            taxa = cur.fetchone()[0]
        print(f"Taxa de ocupacao da sala {sala_id} em {mes_str[:7]}: {taxa}%")

    except ValueError:
        print("Erro de formato: use ID numerico e data no formato YYYY-MM-01.")
    except psycopg2.Error as e:
        conn.rollback()
        print(f"Erro do banco de dados: {e.pgerror or e}")


def testar_seguranca_cli(conn):
    print("\n--- TESTE DE SEGURANCA ---")
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM log_reservas LIMIT 1;")
        print("FALHA DE SEGURANCA: acesso direto a log_reservas foi permitido.")
    except psycopg2.Error as e:
        conn.rollback()
        print(f"Bloqueio confirmado pelo PostgreSQL: {e.pgerror.strip()}")


def menu():
    try:
        conn = get_connection()
    except psycopg2.Error as e:
        print(f"Falha ao conectar no PostgreSQL: {e}")
        sys.exit(1)

    opcoes = {
        "1": ("Listar salas e recursos (vw_salas_recursos)", listar_salas),
        "2": ("Listar agenda de reservas (vw_agenda_reservas)", listar_agenda),
        "3": ("Criar reserva (criar_reserva)", criar_reserva_cli),
        "4": ("Cancelar reserva (cancelar_reserva)", cancelar_reserva_cli),
        "5": ("Consultar taxa de ocupacao (taxa_ocupacao)", consultar_taxa_ocupacao_cli),
        "6": ("Validar bloqueio de acesso direto (log_reservas)", testar_seguranca_cli),
    }

    try:
        while True:
            print("\n=== SISTEMA DE RESERVAS ===")
            for k, (descricao, _) in opcoes.items():
                print(f"{k}. {descricao}")
            print("0. Sair")

            escolha = input("Escolha uma opcao: ").strip()
            if escolha == "0":
                break
            if escolha in opcoes:
                opcoes[escolha][1](conn)
            else:
                print("Opcao invalida.")
    finally:
        conn.close()


if __name__ == "__main__":
    menu()