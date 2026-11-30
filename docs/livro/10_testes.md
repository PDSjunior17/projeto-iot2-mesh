# Testes e o simulador

Em redes de rádio o difícil é o comportamento no tempo: colisões, perdas, nós que somem. Este projeto aposta em testes em camadas, e a mais importante é um **simulador** que roda a lógica real do firmware no PC.

## Tipos de teste

| Tipo | O que prova | Onde roda |
|---|---|---|
| **Unitário** | uma função isolada (codificar um pacote, cifrar) | PC |
| **Com vetores** | as implementações em C++, Dart e Python dão os mesmos bytes | PC |
| **Simulação** | o comportamento da rede (múltiplos saltos, perdas, 72 h) | PC |
| **Com hardware** | rádio, BLE, Wi-Fi e cartão reais | placas na bancada |
| **De servidor** | segurança e funcionamento dos servidores | Docker |
| **De interface** | telas (comparação de imagem) e roteiros com o BLE real | PC |

## Vetores de teste: o contrato entre linguagens

`test_vectors/vetores.json` e `cripto.json` são gerados por scripts Python (`tools/gerar_vetores.py`, `tools/gerar_vetores_cripto.py`) que usam uma **terceira implementação**, independente do C++ e do Dart (para a criptografia, a libsodium). Ela contém pacotes válidos (com os campos esperados), pacotes inválidos (que devem ser rejeitados) e valores de criptografia. As duas linguagens têm de dar exatamente os mesmos bytes. Se alguém mudar o formato, muda o gerador, e os dois testes quebram até as duas implementações serem atualizadas.

## O simulador da rede

O simulador (`firmware_no/lib/simulador`) roda **a mesma lógica** do firmware (`lib/nucleo`) e a do cliente do usuário. Só o que é hardware é simulado:

- **rádio:** alcance entre pares de nós, tempo no ar pela fórmula do LoRa, colisões, meio-duplex, perdas aleatórias;
- **BLE**, **cartão SD** e **internet**;
- **relógio virtual:** 7 dias de rede passam em cerca de 2 s.

Cenários cobertos (resumo da tabela em `docs/testes.md`):

| Cenário | O que valida |
|---|---|
| dois nós, curta + ACK | caminho básico; depois de entregue só sobram os anúncios de presença |
| longa com 15 % de perda | NACK e resposta até completar 3 000 B |
| 6 e 10 nós em linha | múltiplos saltos (5); o TTL 7 limita o alcance |
| losango com nós escondidos | caminhos redundantes sem duplicar; colisões recuperadas |
| destinatário offline 3 h | guardar e entregar ao conectar |
| afastar e aproximar | presença → reenvio antecipado em menos de 45 s |
| resumo | só o que falta; resumo como ACK; resumo em partes (70 mensagens) |
| grupo em 3 nós | membros no mesmo nó e em outros; quem chega depois recebe |
| 3 conexões BLE; BLE travado | limite, entrega separada, conexão derrubada |
| nível 1 | cifrada por 3 nós que só veem bytes cifrados; intruso; remetente sem chave; grupo privado |
| cartão SD | desligar e ligar, mensagem incompleta, `.tmp`, arquivo cortado, cartão com defeito |
| `config.ini` | arquivo válido; inválido usa padrões; gerar e ler de volta; modelo do repositório em dia |
| 72 horas; 7 dias + virada do `millis()` | reenvios e expiração; registros; relógio dá a volta |
| tabela cheia | erro 3 ao remetente; entregues saem antes das pendentes |
| nó de internet | duas regiões sem rádio entre si; ACK volta; servidor fora do ar; redes separadas |

### O que o simulador achou que a bancada de 2 nós não mostrava

1. o anúncio de presença sem atraso aleatório colidia;
2. a manutenção de 1 s em fase fazia os nós saírem juntos do silêncio;
3. nós que ouviam o mesmo pacote saíam juntos do silêncio de 500 ms (colisão certa quando não se ouvem);
4. pacotes de controle esperavam atrás de dezenas de mensagens na fila (agora passam à frente);
5. a perda no primeiro salto só era recuperada em 2 min (nasceu o eco de 12 s).

## Testes com hardware

| Roteiro | O que usa | O que prova |
|---|---|---|
| `lib/teste_ble.dart` | notebook como dois usuários, 2 nós | 16 verificações: curta, longa, ACK, resposta, grupo, cifradas e grupo privado |
| `lib/teste_app.dart` | o aplicativo, 2 nós | 18 verificações do aplicativo com BLE real |
| `tools/teste_bancada.py` | 2 nós + 1 ESP32 de usuário, pela serial | cenário completo com NACK forçado; 10 de 10 rodadas em 2026-10-19 (não repetido depois das mudanças de novembro) |

!!! dica "Dica: muitas rodadas"
    Problemas de rádio e de BLE são intermitentes. Três falhas só apareceram depois de várias execuções seguidas. Um teste de hardware deve passar **várias rodadas**, não uma.

!!! dica "Dica: o teste também erra"
    Falsos negativos já aconteceram (o script exigia ordem e quantidade de blocos que o comportamento correto não garante). Teste o comportamento, não detalhes incidentais.

### Isolar para provar

Para provar que uma mensagem passou pela **internet**, e não pelo rádio, os nós precisam estar isolados. Lado a lado, mudar só a frequência (8 MHz) não bastou: pacotes ainda chegaram pelo rádio. Mudar **também o SF** calou o rádio. Em seguida os logs mostraram zero pacotes válidos recebidos por rádio e todos por `NET>`.

## Testes de servidor

- `servidor/mqtt/testar.sh`: anônimo e senha errada recusados; certificado de outra autoridade recusado; nó da mesma rede recebe; usuário de outra rede não lê nem publica. (7 de 7)
- `servidor/ipfs/testar.sh`: token obrigatório; CID devolvido; download por multihash e por CID; limites (413, 400); pin; CID de fora e identificador inválido (404). (12 de 12)
- `flutter/rede_lora/tool/teste_ipfs.dart`: arquivo de 200 kB cifrado, enviado e baixado de ponta a ponta. (5 de 5)
- Receptor: `dart test` no núcleo (6), e o simulador de estação `tool/simular_estacao.dart` contra o MQTT e o Firestore reais.

## Testes do site

O site tem um modo `?demo` com dados inventados. Ele permitiu testar a interface sem login nem dados reais: um Chromium sem tela, controlado pelo **protocolo de depuração do Chrome (CDP)**, abre a página, move o mouse sobre um gráfico, troca o período, abre a tabela e tira capturas em tamanho de computador e de celular, nos temas claro e escuro. Foi assim que apareceram, por exemplo, o gráfico encolhido por ter sido medido antes de a grade estar completa e a regra de lacuna que quebrava a linha à toa.

## Números e datas

Os resultados mudam; **rode de novo** antes de publicar. Última medição completa dos testes do PC (2026-11-13): firmware e simulador 50 de 50; biblioteca Dart 48 de 48; aplicativo 15 de 19 (as 4 falhas de imagem). Hardware (2026-11-14 a 17): nó de internet 16 de 16; BLE real da biblioteca 16 de 16 e do aplicativo 18 de 18; servidores 7 de 7 e 12 de 12; receptor 6 de 6. Comandos em `docs/testes.md`.

!!! exercicio "Exercício 10.1"
    Por que gerar os vetores de teste com uma terceira implementação, e não com o próprio C++ ou o Dart?

!!! exercicio "Exercício 10.2"
    O simulador roda "a mesma lógica do firmware". O que ele **não** consegue testar? (Pense no que é simulado.)

!!! exercicio "Exercício 10.3"
    Você mudou a frequência de um nó para provar que a mensagem passa pela internet, mas a mensagem ainda chegou pelo rádio. Qual a explicação e o que fazer?
