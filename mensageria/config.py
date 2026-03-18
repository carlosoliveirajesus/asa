import os
import pika

RABBIT_HOST = os.getenv("RABBIT_HOST", "rabbitmq")
RABBIT_PORT = int(os.getenv("RABBIT_PORT", "5672"))
RABBIT_USER = os.getenv("RABBIT_USER", "admin")
RABBIT_PASS = os.getenv("RABBIT_PASS", "admin")


def make_parameters():
    credentials = pika.PlainCredentials(RABBIT_USER, RABBIT_PASS)
    return pika.ConnectionParameters(RABBIT_HOST, RABBIT_PORT, '/', credentials)
