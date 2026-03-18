# Projeto Estacionamento

Este repositório implementa uma API simples com FastAPI, armazenamento em PostgreSQL via SQLAlchemy, e integração com RabbitMQ para processamento de entradas/saídas (simulando cancelas).

Principais componentes:
- `app.py`: entrada da aplicação FastAPI
- `models/`: modelos SQLAlchemy (`Car`, `Parking`)
- `routes/car.py`: endpoints CRUD e lógica de saída
- `mensageria/`: publisher e subscriber RabbitMQ
- `cancela_entrada.py` / `cancela_saida.py`: scripts para simular eventos das cancelas

Alterações feitas:
- Corrigidos schemas Pydantic (`orm_mode` e typing)
- Normalização de placas para uppercase em criação/atualização
- Centralizado `mensageria/config.py` para variáveis de ambiente do RabbitMQ
- Publishers agora marcam mensagens como persistentes (`delivery_mode=2`)
- Subscriber agora usa `auto_ack=False` com `basic_ack`/`basic_nack` apropriados
- Configuração dinâmica de hosts RabbitMQ e PostgreSQL via variáveis de ambiente

Variáveis de ambiente recomendadas:
- `DATABASE_URL` — URL do PostgreSQL (padrão: `postgresql://postgres:banco123@postgres:5432/universidade`)
- `RABBIT_HOST` — host do RabbitMQ (padrão: `rabbitmq`)
- `RABBIT_PORT` — porta do RabbitMQ (padrão: `5672`)
- `RABBIT_USER` — usuário RabbitMQ (padrão: `admin`)
- `RABBIT_PASS` — senha RabbitMQ (padrão: `admin`)

## 🚀 Como rodar

### Opção 1: Localmente (sem containers)

1) Instale dependências:
```bash
pip install -r requirements.txt
```

2) Configure variáveis de ambiente (crie `.env`):
```bash
cp .env.example .env
```

3) Rode a API:
```bash
uvicorn app:app --reload --host 0.0.0.0 --port 8000
```

4) Em outro terminal, rode o subscriber:
```bash
python -m mensageria.subscriber
```

5) Teste enviando entrada/saída via scripts de cancela ou via API em `http://localhost:8000/docs`

### Opção 2: Com Docker Compose (recomendado para dev)

1) Build e inicie os containers:
```bash
docker-compose up -d
```

2) Verifique status:
```bash
docker-compose ps
```

3) Acesse:
   - API: `http://localhost:8000/docs`
   - RabbitMQ: `http://localhost:15672` (admin/admin)

4) Para parar:
```bash
docker-compose down
```

### Opção 3: Com K3s (produção)

Veja [DEPLOYMENT_K3S_GUIDE.md](DEPLOYMENT_K3S_GUIDE.md) para instruções completas.

**Quick start** (no WSL):

```bash
# 1. Build da imagem
sudo docker build -t sistema-estacionamento:v1 .

# 2. Importar para K3s
sudo docker save sistema-estacionamento:v1 > /tmp/sistema.tar
sudo ctr -a /run/k3s/containerd/containerd.sock image import /tmp/sistema.tar

# 3. Deploy
sudo k3s kubectl apply -f kubernetes/postgres.yaml
sudo k3s kubectl apply -f kubernetes/rabbitmq.yaml
sudo k3s kubectl apply -f kubernetes/publisher.yaml
sudo k3s kubectl apply -f kubernetes/subscriber.yaml

# 4. Verificar status
sudo k3s kubectl get pods -w

# 5. Port-forward para acessar do Windows
sudo k3s kubectl port-forward svc/publisher-service 30000:8000
```

Acesse: `http://localhost:30000/docs`
