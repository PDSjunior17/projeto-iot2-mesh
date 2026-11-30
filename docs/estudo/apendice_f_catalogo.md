# Catálogo de projetos semelhantes

Este catálogo organiza, por tema, projetos que resolvem problemas parecidos com tecnologias ou abordagens diferentes. Serve para comparar decisões e para encontrar caminhos de expansão. Os resumos são **descrições gerais**: confira as páginas oficiais antes de afirmar detalhes de funcionamento.

## Redes LoRa e malhas

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:meshtastic}} | malha LoRa com roteamento por inundação controlada, aplicativos para celular | decisões de uma malha grande e mantida |
| {{ref:reticulum}} | pilha de rede com identidades criptográficas, roteamento por anúncios, vários meios físicos | endereçamento por chave pública |
| {{ref:meshcore}} | malha LoRa com repetidores dedicados | redução de tráfego redundante |
| {{ref:ttn}} | LoRaWAN: estrela com gateways e servidor de rede | infraestrutura pública, adaptação de taxa |

## Criptografia e mensagens

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:signal}} | protocolos de troca de chaves e catraca dupla | sigilo futuro e recuperação |
| {{ref:noise}} | catálogo de padrões de aperto de mão | formalizar a sua troca de chaves |
| {{ref:wireguard}} | túnel de rede com chaves estáticas | identidade por chave pública |

## Servidores, armazenamento e redes

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:minio}} | armazenamento de objetos compatível com S3 | endereçamento por nome e controle de acesso |
| {{ref:syncthing}} | sincronização por blocos entre dispositivos | blocos com hash sem servidor central |
| {{ref:bittorrent}} | distribuição por pedaços com hash | verificação de pedaços e troca entre pares |
| {{ref:tailscale}} | rede privada entre dispositivos | segurança por não expor serviços |
| {{ref:podman}} | contêineres sem daemon central | modelos de segurança de contêineres |
| {{ref:kubernetes}} | orquestração de contêineres | quando a escala justifica |

## Dados, painéis e aplicativos

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:supabase}} | banco relacional com autenticação | SQL e regras por linha |
| {{ref:pocketbase}} | servidor único com banco embutido | hospedar você mesmo |
| {{ref:chartjs}} e {{ref:d3}} | bibliotecas de gráficos | produtividade contra controle |
| {{ref:rn}} e {{ref:kotlin}} | alternativas para aplicativos móveis | base única contra nativo |

## Microcontroladores e ferramentas

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:rak}} | módulos intercambiáveis LoRa | arquitetura modular |
| {{ref:rpipico}} | microcontrolador com E/S programável | outra família de hardware |
| {{ref:zephyr}} | RTOS com árvore de dispositivos | abstração de hardware declarativa |
| {{ref:espidf_build}} e {{ref:cmake}} | construção com CMake | o grafo de dependências em uma ferramenta geral |
| {{ref:arduino_cli}} | ferramenta de linha de comando do ecossistema Arduino | simplicidade contra controle |

## Mensageria

| Projeto | Abordagem | Para que olhar |
|---|---|---|
| {{ref:nats}} | broker de mensagens de baixa latência | outro desenho de publicar/assinar |
| {{ref:rfc7252}} | CoAP: requisição e resposta em UDP | protocolo mínimo para dispositivos restritos |
| {{ref:mosquitto}} | broker MQTT leve para uso local | operar o broker você mesmo |

## Como usar este catálogo

1. Escolha um problema do seu projeto (por exemplo, "como evitar tempestades de retransmissão").
2. Encontre projetos que o resolvem de outro modo e leia a documentação **oficial**.
3. Escreva, em uma página, a comparação: o que cada um faz, o que custa, em que cenário vence.
4. Decida o que, se algo, adotar, e registre a decisão e o motivo.
