# Biblioteca Dart/Flutter da rede LoRa (`flutter/rede_lora`)

Pacote usado pelos aplicativos de mensagens (`flutter/rede_lora_v2`, `example/` e `feed/`) e, numa cópia sincronizada, pelo receptor (`servidor/receptor/lib/rede`). Implementa o mesmo protocolo dos nós e da biblioteca Arduino, byte a byte.

| Arquivo (`lib/src/`) | Conteúdo |
|---|---|
| `protocolo.dart` | classe `Pacote`: monta e interpreta os pacotes da rede ([especificacao_protocolo.md](../../docs/especificacao_protocolo.md)) |
| `fragmentacao.dart` | `fragmentar` e `Remontador`: divide mensagens em blocos e junta fora de ordem |
| `compressao.dart` | `comprimir` / `descomprimir`: deflate cru, compatível com o ESP32 |
| `cripto.dart` | criptografia nível 1: identidade X25519, XChaCha20-Poly1305, chaves de grupo, código de contato `RL1:` ([criptografia.md](../../docs/criptografia.md)) |
| `arquivo.dart` | referência de arquivo grande (IDI 3): envio cifrado ao servidor IPFS e download ([arquivos_ipfs.md](../../docs/arquivos_ipfs.md)) |
| `gatt.dart` | UUIDs e formato do serviço Bluetooth dos nós |
| `cliente_ble.dart` | `ClienteRedeLoRa`: procura nós, conecta, registra o usuário, envia e recebe mensagens |

## Uso

```dart
import 'package:rede_lora/rede_lora.dart';

final cliente = ClienteRedeLoRa(id: meuId);      // ID de 32 bits do usuário (derivado da chave pública)
cliente.mensagens.listen((m) => print(m));         // mensagens recebidas
cliente.entregues.listen((id) => print('entregue $id'));   // ACK do destinatário
final nos = await ClienteRedeLoRa.procurarNos(); // nós por perto (anunciam como RL-<nome>)
await cliente.conectar(nos.first);
await cliente.registrar();                          // o nó passa a guardar as mensagens deste usuário
final id = await cliente.enviar(destino, utf8.encode('olá'));
await cliente.desconectar();
```

Exemplo completo: `example/` (aplicativo de conversas) e `flutter/rede_lora_v2` (aplicativo final, com conversas, grupos e feed).

## Testes

```bash
cd flutter/rede_lora
flutter test          # protocolo, fragmentação, compressão, criptografia e arquivos
```

Os testes conferem a compatibilidade com os nós usando os vetores de `test_vectors/` (gerados por `tools/gerar_vetores*.py`), os mesmos usados nos testes do firmware.

Ferramenta de teste do servidor de arquivos: `dart run tool/teste_ipfs.dart https://<endereço> <token>`.
