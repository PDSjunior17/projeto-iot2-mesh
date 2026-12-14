# Configuração do nó (`config.ini`)

Tudo que pode mudar de um nó para outro fica num arquivo de texto, **sem
recompilar o firmware**. Ao ligar, o nó procura `/config.ini` nesta ordem:

1. **cartão SD** (raiz do cartão);
2. **memória interna** da placa (LittleFS) — para nós sem cartão;
3. nenhum arquivo: valem os **padrões** do firmware.

O display e a serial mostram de onde veio (`Config: cartao SD`, `memoria
interna` ou `padrao`). Um cartão sem o arquivo recebe um modelo comentado com
os valores em uso. O modelo pronto para copiar está em
[`cartao_sd/config.ini`](../cartao_sd/config.ini).

## Formato

```ini
# comentário
[secao]
chave = valor      # comentário no fim da linha também vale
```

- Maiúsculas e minúsculas tanto faz nas chaves; `sim`/`nao` nos liga-desliga.
- Decimais com ponto ou vírgula (`916.5` ou `916,5`); hexadecimal com `0x`.
- Chave ausente = padrão. **Chave desconhecida ou valor inválido não trava o
  nó**: aparece uma linha `CONFIG linha N: ...` no log e o padrão é mantido.
- Uma senha que contenha ` #` (espaço e cerquilha) deve ir entre aspas: `senha = "abc #1"`.

## Chaves

### `[no]`
| Chave | Padrão | Descrição |
|---|---|---|
| `nome` | (final do MAC) | Nome do nó: Bluetooth `RL-<nome>` e título do display. Letras, números, `-` e `_`, até 20. |
| `modo` | `normal` | `normal` ou `internet` (liga esta rede LoRa a outras pela internet; exige `[wifi]` e `[internet]`). |
| `display` | `sim` | Liga o OLED. |
| `log_serial` | `sim` | Logs pela USB. |
| `bateria_mah` | `1000` | Capacidade da bateria (mAh), usada no tempo restante mostrado no display. `0` = sem bateria (o display não mostra a carga). |
| `consumo_ma` | `0` | Consumo médio do nó (mA) para a estimativa. `0` = o nó estima: 100 mA, 150 mA no modo `internet`, 10 mA a menos com o display desligado; depois de 30 min na bateria passa a usar a queda medida. Ver [energia.md](energia.md). |

### `[radio]` — todos os nós da mesma rede precisam dos mesmos valores
| Chave | Padrão | Faixa |
|---|---|---|
| `frequencia_mhz` | 917 | o canal inteiro dentro de 902–907,5 ou 915–928 |
| `largura_banda_khz` | 500 | 125, 250 ou 500 (abaixo de 500 exige salto: [regulamentação](regulamentacao.md)) |
| `spreading_factor` | 10 | 7–12 |
| `coding_rate` | 5 | 5–8 (4/5 a 4/8) |
| `potencia_dbm` | 2 | −9 a 22 (acima de 10, sempre com antena) |
| `palavra_sincronia` | 0x12 | separa redes na mesma frequência |
| `preambulo` | 8 | 6–64 |

### `[acesso]`, `[mensagens]`, `[vizinhos]`
Tempos do protocolo (atrasos aleatórios, reenvios, expiração, NACK, presença).
Os padrões são os da [especificação](especificacao_protocolo.md); cada chave
está explicada no próprio `config.ini`. Exemplos: `reenvios_min = 2, 10, 30`,
`expiracao_pendente_h = 72`, `presenca_s = 20`.

### `[memoria]`
| Chave | Padrão | Descrição |
|---|---|---|
| `max_mensagens` | 96 | mensagens na tabela (inclui registros de entregues) |
| `max_kb` | 48 | memória para o conteúdo |
| `gravar_no_cartao` | `sim` | guarda as mensagens em `/rede` no cartão |

### `[ble]`
`max_conexoes` (1–3, padrão 3) e `potencia_dbm` (−12 a 9, padrão 9).

### `[wifi]` e `[internet]` — só no modo internet
| Chave | Descrição |
|---|---|
| `wifi.nome`, `wifi.senha` | rede Wi-Fi |
| `internet.servidor`, `porta` | broker MQTT (8883 com TLS, 1883 sem) |
| `internet.tls` | `sim` = conexão cifrada |
| `internet.usuario`, `senha` | credenciais do broker |
| `internet.rede` | só nós com o mesmo nome de rede trocam pacotes |
| `internet.certificado` | arquivo `.pem` da autoridade do servidor, no cartão |

As senhas ficam em texto puro no arquivo: quem tem o cartão na mão lê.

## Sem cartão: comandos pela serial (115200)

| Comando | Efeito |
|---|---|
| `config` | mostra a configuração em uso (senhas ocultas) e a origem |
| `config+ <linha>` | acrescenta uma linha ao `config.ini` da memória interna |
| `config limpar` | apaga o `config.ini` da memória interna |
| `reiniciar` | reinicia o nó (a configuração só é lida ao ligar) |
| `bateria` | tensão, carga, estado (bateria/USB) e tempo restante estimado |

Exemplo:
```
config limpar
config+ [no]
config+ nome = Sala
config+ [radio]
config+ potencia_dbm = 14
reiniciar
```
Também dá para gravar um arquivo inteiro: coloque-o em `firmware_no/data/config.ini`
e rode `pio run -e no_lora -t uploadfs`.

O arquivo do cartão tem prioridade: se o cartão tiver `config.ini`, o da
memória interna é ignorado.
