# Próximos passos (situação em 14/12/2026)

O projeto foi entregue e apresentado em 14/12/2026 com tudo o que está nesta documentação funcionando. Para refazer do zero, siga o [guia de implantação](guia_implantacao.md) e os roteiros do [Firebase](roteiro_firebase.md) e da [AWS](roteiro_aws.md).

## Pronto

- **Rede:** malha LoRa de mensagens assíncronas (inundação com TTL, guarda e entrega, ACK/NACK, presença e resumo), criptografia ponta a ponta (nível 1) em C++ e Dart, arquivos grandes pelo IPFS.
- **Nós:** Heltec WiFi LoRa 32 V3 (com cartão SD, nó de internet e bateria no display) e ESP32 + SX1276, conversando na mesma rede.
- **Estação de monitoramento:** ESP32 com botão, LDR e display de 7 segmentos; leituras até o site e comandos de volta (`display`, `zerar`, `ler`, LED, `status`).
- **Nuvem:** EMQX Cloud (MQTT), receptor, servidor de arquivos e anunciador na AWS EC2, Firestore e site no Firebase.
- **Aplicativos:** mensagens com conversas, grupos e feed público com fotos, vídeos e moderação (`rede_lora_v2`, mais o app do moderador) e app da estação.
- **Reprodução:** `configurar.py` prepara o ambiente e roda os testes; resultados em [testes_reproducao.md](testes_reproducao.md).

## Ideias para continuar

| Ideia | Por quê | Por onde começar |
|---|---|---|
| **Deep sleep** nas estações e nós de ponta (`[energia]` no `config.ini`: `deep_sleep`, `acordado_s`, `dormindo_s`) | o nó hoje dura ~9 h na bateria; dormindo, dias ou semanas | o rádio pode acordar o ESP32 pelo DIO1; testar primeiro no simulador |
| **Hora da medição** junto com a leitura | o site mostra a hora da chegada ao receptor, não a da medição | número de sequência e "há quantos segundos" na leitura |
| **Análise e ações no receptor** | alertas e comandos automáticos (ex.: luz abaixo de um limite) | limites configuráveis no Firestore; o receptor já envia comandos |
| **Site com blocos personalizáveis** | cada pessoa monta o painel que quer | botão "+" com estação, grandeza, tipo de gráfico e período |
| **Alcance em campo** com distância registrada | o ganho do SF10 é calculado, não medido | dois nós, GPS do celular e o RSSI/SNR da página STATUS |
| **Longa duração** (dias ligado) | os prazos de 72 h e 7 dias só foram testados no simulador | bancada com dois nós e cartão SD |
| **Endereço próprio** para os servidores | o `sslip.io` depende do IP da AWS | domínio próprio ou túnel nomeado da Cloudflare |
| **Envio de arquivos com chave por aparelho** | hoje um token único vale para todos | assinatura Ed25519 de cada aplicativo no envio |
| **Salto de frequência** | permite 125 kHz dentro da regra da Anatel | combinar a sequência de canais pela presença dos nós ([regulamentacao.md](regulamentacao.md)) |
| **Medir o consumo real** | os números de [energia.md](energia.md) são estimativas | medidor USB ou o consumo medido pelo próprio nó na bateria |

## Ao encerrar o uso da nuvem

- AWS: encerrar a instância, liberar o IP elástico e apagar o grupo de segurança ([roteiro_aws.md](roteiro_aws.md), seção 9).
- EMQX: apagar os usuários que não forem mais usados.
- Firebase: o plano gratuito não cobra; para apagar tudo, *Configurações do projeto → Excluir projeto*.
