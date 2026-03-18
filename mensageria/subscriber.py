import pika
import json
from mensageria.logger import logger
from mensageria.config import make_parameters
from models.database import SessionLocal
from models.car import Car
from models.parking import Parking


def callback_entrada(ch, method, properties, body):
    dados = json.loads(body)
    placa = dados.get("placa")
    logger.info(f"[CANCELA 1] Veículo detectado: {placa}")

    db = SessionLocal()
    try:
       # 1. VERIFICA SE O CARRO EXISTE (Se não, cria. Se sim, reativa)
        car = db.query(Car).filter(Car.placa == placa).first()
        if not car:
            logger.info(f"Veículo {placa} não cadastrado. Criando novo registro...")
            car = Car(
                placa=placa,
                modelo=dados.get("modelo", "Desconhecido"),
                cor=dados.get("cor", "Desconhecida"),
                status="ATIVO" # Garante que nasce ativo
            )
            db.add(car)
        else:
            # Se o carro já existe no banco (já visitou antes), muda pra ATIVO de novo
            car.status = "ATIVO"
            
        db.flush() # Salva temporariamente
        # 2. VERIFICA SE JÁ ESTÁ NO PÁTIO (Evita duplicidade)
        estacionamento_ativo = db.query(Parking).filter(
            Parking.placa == placa,
            Parking.status == "ATIVO"
        ).first()

        if estacionamento_ativo:
            logger.warning(f"Atenção: Carro {placa} já possui entrada ATIVA. Ignorando.")
            try:
                ch.basic_ack(delivery_tag=method.delivery_tag)
            except Exception:
                pass
            return

        # 3. REGISTRA A ENTRADA NO ESTACIONAMENTO
        novo_estacionamento = Parking(placa=placa)
        db.add(novo_estacionamento)
        db.commit()
        logger.info(f"SUCESSO: Entrada do carro {placa} registrada!")
        try:
            ch.basic_ack(delivery_tag=method.delivery_tag)
        except Exception:
            pass

    except Exception as e:
        db.rollback()
        logger.error(f"Erro ao processar entrada do carro {placa}: {e}")
        try:
            ch.basic_nack(delivery_tag=method.delivery_tag, requeue=False)
        except Exception:
            pass
    finally:
        db.close()


def callback_saida(ch, method, properties, body):
    dados = json.loads(body)
    placa = dados.get("placa")
    logger.info(f"[CANCELA 2] Pedido de saída para: {placa}")

    db = SessionLocal()
    try:
        # 1. BUSCA O REGISTRO ATIVO DESTE CARRO
        parking = db.query(Parking).filter(
            Parking.placa == placa,
            Parking.status == "ATIVO"
        ).first()

        if not parking:
            logger.warning(f"Erro: Nenhum registro ATIVO encontrado para o carro {placa}.")
            try:
                ch.basic_ack(delivery_tag=method.delivery_tag)
            except Exception:
                pass
            return
# 2. FINALIZA E CALCULA O VALOR PAGO NO ESTACIONAMENTO
        parking.registrar_saida() 
        
        # 3. ATUALIZA O STATUS NA TABELA DE CARROS PARA INATIVO
        car = db.query(Car).filter(Car.placa == placa).first()
        if car:
            car.status = "INATIVO"

        db.commit() # Salva tudo no banco de uma vez só!
        logger.info(f"SUCESSO: Saída de {placa} finalizada! Valor pago: R$ {parking.valor_pago} | Status do carro: INATIVO")
        try:
            ch.basic_ack(delivery_tag=method.delivery_tag)
        except Exception:
            pass
    except Exception as e:
        db.rollback()
        logger.error(f"Erro ao processar saída do carro {placa}: {e}")
        try:
            ch.basic_nack(delivery_tag=method.delivery_tag, requeue=False)
        except Exception:
            pass
    finally:
        db.close()


def start_consumer():
    # Conectando no RabbitMQ do Kubernetes
    connection = pika.BlockingConnection(make_parameters())
    channel = connection.channel()

    channel.queue_declare(queue='veiculo_entrou', durable=True)
    channel.queue_declare(queue='veiculo_saiu', durable=True)

    channel.basic_consume(queue='veiculo_entrou', on_message_callback=callback_entrada, auto_ack=False)
    channel.basic_consume(queue='veiculo_saiu', on_message_callback=callback_saida, auto_ack=False)

    logger.info("SUBSCRIBER INICIADO! Aguardando eventos das cancelas...")
    channel.start_consuming()

if __name__ == '__main__':
    start_consumer()