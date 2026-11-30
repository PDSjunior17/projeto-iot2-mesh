/// Cliente da rede de mensagens assíncronas LoRa.
///
/// - [Pacote]: monta e interpreta os pacotes da rede (docs/especificacao_protocolo.md)
/// - [fragmentar] / [Remontador]: divide e junta mensagens em blocos
/// - [comprimir] / [descomprimir]: deflate cru, compatível com o ESP32
/// - [ClienteRedeLoRa]: conexão BLE com um nó
library;

export 'src/arquivo.dart';
export 'src/cliente_ble.dart';
export 'src/compressao.dart';
export 'src/cripto.dart';
export 'src/fragmentacao.dart';
export 'src/gatt.dart';
export 'src/protocolo.dart';
