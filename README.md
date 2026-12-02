# Atividade-Individual-2-Mensageria

# Mensageria com fila compatível com SQS — Atividade individual 2

**Disciplina:** Infraestrutura de Software (ADS, CESAR School, 2026.2)
**Autor(a):** Mateus Felipe de Souza Oliveira
**Caminho adotado:** A — ElasticMQ rodando localmente em Docker (nenhuma conta de nuvem foi usada).

## Visão geral
O projeto simula a geração de guias de transporte do Rota Vital de forma assíncrona. Um produtor envia pedidos para uma fila e um ou mais consumidores os retiram, geram a guia e confirmam o processamento.

```
produtor.py  →  fila "guias" (ElasticMQ :9324, visibility timeout 15 s)  →  consumidor.py (1..N)
```

- **Produtor:** envia 20 pedidos válidos (`R-001` a `R-020`) e 1 pedido defeituoso, sem o campo `requisicaoId`.
- **Consumidor:** lê até 10 mensagens por vez, "gera" a guia `G-<requisicaoId>` e somente depois remove a mensagem da fila. Em caso de exceção, nada é removido e a mensagem reaparece quando o visibility timeout expira.

## Arquivos do repositório
```
produtor.py            publica as 21 mensagens
consumidor.py          lê, processa e confirma
requirements.txt       dependência (boto3)
scripts/criar_fila.sh  criação da fila em bash (no PowerShell, use os comandos abaixo)
evidencias/            capturas de tela e saídas dos testes
```

## Reproduzindo o experimento (Windows, PowerShell)
Requisitos: Docker Desktop em execução, AWS CLI v2 e Python 3.

1. **Preparar o ambiente**
   ```powershell
   pip install -r requirements.txt
   docker --version; aws --version; python --version
   ```
2. **Iniciar o ElasticMQ** (terminal 1, mantê-lo aberto)
   ```powershell
   docker run --rm -p 9324:9324 softwaremill/elasticmq-native
   ```
3. **Criar a fila** com visibility timeout de 15 s (terminal 2)
   ```powershell
   $env:AWS_ACCESS_KEY_ID="x"; $env:AWS_SECRET_ACCESS_KEY="x"; $env:AWS_DEFAULT_REGION="us-east-1"
   aws sqs create-queue --queue-name guias --attributes VisibilityTimeout=15 --endpoint-url http://localhost:9324
   aws sqs get-queue-attributes --queue-url http://localhost:9324/000000000000/guias --attribute-names VisibilityTimeout --endpoint-url http://localhost:9324
   ```
4. **Teste com um consumidor:** rode `python consumidor.py` (terminal 3) e, em seguida, `python produtor.py` (terminal 4).
5. **Teste com dois consumidores:** encerre o consumidor com Ctrl+C, abra dois terminais com `python consumidor.py` e execute `python produtor.py` novamente.

> Para refazer o teste limpo, reinicie o container do ElasticMQ e crie a fila de novo; assim as mensagens inválidas de rodadas anteriores não se acumulam. Em Linux, macOS ou Git Bash, o passo 3 equivale a `bash scripts/criar_fila.sh`.

## Evidências coletadas
| Arquivo em `evidencias/` | Conteúdo |
|---|---|
| `00-versoes.png` | Versões de Docker, AWS CLI e Python; instalação do boto3 |
| `01-elasticmq-no-ar.png` | Container do ElasticMQ ativo na porta 9324 |
| `02-fila-criada.png` | Fila `guias` criada, com VisibilityTimeout = 15 |
| `03b-produtor.png` | Produtor informando 21 mensagens enviadas |
| `03-um-consumidor.png` | Guias geradas por um único consumidor |
| `04-mensagem-invalida.png` | Mensagem defeituosa retornando com contador crescente |
| `05-dois-consumidores.png` | Dois PIDs diferentes repartindo o trabalho |

## Resultados dos testes (completar com os meus logs)
**Consumidor único.** Foram geradas [__] guias, [em ordem / fora de ordem]. A mensagem sem `requisicaoId` provocou `ValueError`; como não foi confirmada, voltou a cada cerca de [__] s e seu `ApproximateReceiveCount` foi de 1 até [__].

**Dois consumidores.** Cada mensagem foi atendida por apenas um deles:
- PID [47540] → [122, 124 128, 130, 131, 132, 134, 138, 140] guias: [lista]
- PID [44592] → [01, 02,03,04,05,06,07,08,09,10,11,12,13,14,15,16,17,18,19,20] guias: [lista]

Soma: 29 guias, sem duplicadas e sem faltantes. A sequência se manteve / se misturou entre os dois porque [exemplo tirado do log].

**Reentrega com dois consumidores.** A mensagem inválida foi recebida por [um dos consumidores / pelos dois], e o contador [descreva o comportamento observado].

## Perguntas da atividade

**1. Por que apagar só depois de processar? E se fosse antes?**
A remoção funciona como a confirmação de que o trabalho acabou. Enquanto ela não acontece, a mensagem apenas fica oculta e retorna se algo der errado. Se eu removesse antes e o consumidor falhasse no meio, o pedido sumiria sem aviso e a guia jamais seria emitida. Confirmando no final, o risco passa a ser repetir o trabalho, e não perdê-lo.

**2. Como o trabalho se dividiu entre dois consumidores? Houve ordem? O que diz a documentação?**
As mensagens foram distribuídas entre os dois processos, cada uma indo para um só ([__] e [__] guias na minha execução), o que eleva a capacidade de processamento. Não houve ordem global: cada consumidor avança no próprio ritmo e as guias aparecem misturadas. Segundo a documentação do SQS, as filas padrão preservam a ordem apenas em "melhor esforço", sem garantia; quem precisa de ordem estrita deve usar fila FIFO.

**3. O que a entrega "pelo menos uma vez" exige do consumidor? Como torná-lo idempotente?**
Exige que receber a mesma mensagem duas vezes não gere efeito duplicado, o que pode ocorrer se o consumidor processar e falhar antes do delete, ou por duplicação da própria fila. Eu usaria o `requisicaoId` como chave: antes de emitir, verifico se a guia já existe e, se existir, apenas confirmo a mensagem. Com banco de dados, uma restrição de unicidade nesse campo (`INSERT ... ON CONFLICT DO NOTHING`) cobre até o caso de dois consumidores simultâneos.
```python
def processar(pedido):
    if "requisicaoId" not in pedido:
        raise ValueError("mensagem sem requisicaoId")
    if guia_ja_existe(pedido["requisicaoId"]):
        return                      # duplicata: só confirma
    gerar_guia(pedido)
```

**4. O que é o visibility timeout (com o exemplo da mensagem inválida) e para que serve a DLQ?**
Ao ser recebida, a mensagem some para os demais consumidores por 15 s. A inválida sempre falha e nunca é confirmada, então, vencido o prazo, ela retorna à fila; por isso vi novas falhas a cada ~15 s, com o `ApproximateReceiveCount` aumentando (até [__]). Sem um limite, esse ciclo se repete indefinidamente e desperdiça processamento. A DLQ resolve isso: após `maxReceiveCount` tentativas (por exemplo 3), a mensagem é desviada para outra fila, onde pode ser investigada ou reprocessada. A DLQ era opcional e não foi implementada; por isso, nos testes, a inválida continuou voltando.

**5. Chamada direta (síncrona) ou fila (assíncrona) no Rota Vital?**
*O que se ganha com a fila:* o hospital não fica bloqueado nem é afetado se o serviço de guias estiver lento ou indisponível; picos de pedidos são absorvidos; dá para escalar adicionando consumidores; e os sistemas ficam independentes.
*O que se perde:* a resposta imediata (o hospital precisa descobrir depois que a guia ficou pronta), a garantia de ordem e parte da simplicidade, já que surgem idempotência, DLQ, monitoramento e depuração mais trabalhosa. Para respostas que precisam ser instantâneas, a chamada direta é melhor; para emissão em grande volume, a fila compensa.

## Uso de IA
- **Ferramenta:** Claude (Anthropic).
- **Finalidade:** Organização dos arquivos do repositório, elaboração dos scripts para configurar a fila, adaptação dos comandos para o PowerShell, orientação durante as etapas de execução e correção de problemas no ambiente, além da construção do README e elaboração das respostas.
- **Validação:** Executei todos os testes localmente no Windows, utilizando o PowerShell, e analisei os resultados registrados nos prints da pasta `evidencias/`. Verifiquei a geração das guias, o processamento por dois consumidores e o retorno da mensagem inválida em intervalos de aproximadamente 15 segundos. Também comparei os resultados obtidos com o comportamento esperado, conforme a documentação do SQS e do ElasticMQ.

## Fontes consultadas
- ElasticMQ: https://github.com/softwaremill/elasticmq
- Visibility timeout: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html
- Filas padrão: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues.html
- Filas de mensagens mortas: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html

- Crie o repositório e coloque os cinco arquivos na raiz, mais a pasta evidencias/.
Suba o ElasticMQ: docker run --rm -p 9324:9324 softwaremill/elasticmq-native.
Em outro terminal (Git Bash ou WSL), rode ./rodar_evidencias.sh. Ele cria a fila com visibility timeout de 15 s e roda um consumidor e depois dois. Ele também mostra a inválida voltando e salva tudo em evidencias/*.txt.
Tire prints dos terminais (fila no ar, produtor, consumidor único, dois consumidores, inválida reaparecendo) e salve em evidencias/.
Preencha [SEU NOME], [MATRÍCULA] e [TURMA] nos dois arquivos de texto, e a linha "Como validei" no README.
Na resposta 2, ajuste o texto ao que você viu nos seus logs, por exemplo quais guias cada PID processou.
Grave o vídeo de até 3 minutos mostrando a fila, os dois consumidores e a inválida voltando. O enunciado exige o vídeo, mesmo você não querendo que eu o faça.
