# Referência rápida de comandos

Todos os caminhos são relativos à raiz do repositório.

## Firmware (PlatformIO)

```bash
pio device list                                              # portas seriais
cd firmware_no
pio run -e no_lora -t upload --upload-port /dev/ttyUSB0      # compila e grava o nó
pio run -e no_lora -t uploadfs --upload-port /dev/ttyUSB0    # grava firmware_no/data/ na memória interna
PLATFORMIO_DATA_DIR=<pasta> pio run -e no_lora -t uploadfs --upload-port /dev/ttyUSB0   # outra pasta (ex.: com ca.pem)
pio device monitor -p /dev/ttyUSB0                           # logs e comandos (Ctrl+C sai)
pio test -e native                                           # testes no PC, inclui o simulador
pio test -e native -f test_exemplo_estacao                   # só a estação de exemplo
cd ../firmware_usuario
pio run -t upload --upload-port /dev/ttyUSB2                 # chat_serial num ESP32
PLATFORMIO_SRC_DIR=../arduino/RedeLoRa/examples/estacao_sensor pio run -t upload --upload-port /dev/ttyUSB2
```

## Comandos pela serial do nó (115200)

| Comando | Efeito |
|---|---|
| `config` | mostra a configuração em uso e a origem |
| `config+ <linha>` | acrescenta uma linha ao `config.ini` da memória interna |
| `config limpar` | apaga o `config.ini` da memória interna |
| `reiniciar` | reinicia o nó |
| `perder <n>` | teste: descarta os próximos `n` blocos recebidos |

Exemplo:

```
config limpar
config+ [no]
config+ nome = Sala
config+ [radio]
config+ potencia_dbm = 14
reiniciar
```

## Comandos do exemplo `chat_serial` (ESP32 de usuário)

`id 1`, `conectar`, `msg 2 Olá` (envia ao ID 2); no `estacao_sensor`, da central: `msg E5 status`, `msg E5 led on`, `msg E5 intervalo 30`.

## Flutter e Dart

```bash
cd flutter/rede_lora && flutter test                         # biblioteca (48)
cd example && flutter test                                   # aplicativo
flutter analyze                                              # análise estática
flutter run -d linux                                         # aplicativo no PC (precisa de BlueZ)
flutter run -d linux -t lib/teste_ble.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
flutter run -d linux -t lib/teste_app.dart --dart-define=NO_A=RL-AEA4 --dart-define=NO_B=RL-E514
flutter build apk --release                                  # APK em build/app/outputs/flutter-apk/
flutter test test/imagens_test.dart --update-goldens         # regenera as imagens de referência
cd .. && dart run tool/teste_ipfs.dart https://<endereço> <token>
```

## Servidores (Docker)

```bash
cd servidor/mqtt && ./preparar.sh <endereço> && ./usuario.sh no1 campus && docker compose up -d && ./testar.sh
cd servidor/ipfs && cp exemplo.env .env && docker compose up -d --build && ./testar.sh
docker run -d --name tunel-rede-lora --network host cloudflare/cloudflared:latest tunnel --no-autoupdate --url http://localhost:8090
docker logs tunel-rede-lora 2>&1 | grep trycloudflare.com
docker rm -f tunel-rede-lora
docker ps ; docker compose logs -f ; docker compose down
```

## Receptor e site

```bash
cd servidor/receptor
cp exemplo.env .env ; ./iniciar.sh ; docker compose logs -f
dart test
dart run tool/simular_estacao.dart "T=23.0;U=63.0;bat=90"
dart run tool/autorizar.dart ; dart run tool/autorizar.dart <uid> ; dart run tool/autorizar.dart --remover <uid>
dart run tool/publicar_regras.dart
cd ../../site
python3 -m http.server 8765 --directory public               # teste local (abra /index.html?demo)
GOOGLE_APPLICATION_CREDENTIALS=<chave.json> npx firebase-tools@15.36.0 deploy --only hosting --project <id>
```

## Ferramentas gerais

```bash
python3 tools/gerar_vetores.py ; python3 tools/gerar_vetores_cripto.py      # regenera os vetores
python3 tools/teste_bancada.py --no-a /dev/ttyUSB0 --no-b /dev/ttyUSB1 --usuario /dev/ttyUSB2
echo | openssl s_client -connect <servidor>:8883 -servername <servidor> -showcerts   # cadeia de certificados
openssl rand -hex 24                                         # gera um token aleatório
git log --oneline ; git status --short
```

## Geração deste guia

```bash
python3 -m venv /tmp/venv && /tmp/venv/bin/pip install weasyprint markdown pygments pymdown-extensions
cd docs/livro && /tmp/venv/bin/python construir.py            # gera docs/guia_completo_rede_lora.pdf
```
