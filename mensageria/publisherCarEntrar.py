import json
import pika
from mensageria.logger import logger
from mensageria.config import make_parameters

def publish_veiculo_entrou(car):
    try:
        connection = pika.BlockingConnection(make_parameters())
        logger.info("Conexão estabelecida com o RabbitMQ")

        channel = connection.channel()
        logger.info("Canal criado com sucesso")

        channel.queue_declare(queue='veiculo_entrou', durable=True)
        logger.info("Fila 'veiculo_entrou' declarada com sucesso")

        message = {
            "placa": car.placa,
            "modelo": car.modelo,
            "cor": car.cor
            }

        channel.basic_publish(
            exchange='',
            routing_key='veiculo_entrou',
            body=json.dumps(message),
            properties=pika.BasicProperties(delivery_mode=2)
            )

        logger.info(f"Evento enviado: {message}")

        connection.close()
        
    except Exception as e:
        logger.error(f"Erro ao publicar mensagem: {e}")