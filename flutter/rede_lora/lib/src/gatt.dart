/// Interface BLE do nó (igual a arduino/RedeLoRa/src/ble_gatt.h).
abstract final class Gatt {
  static const servico = '6e4c0001-7b3a-4c8e-9f2a-1a2b3c4d5e6f';
  static const pacoteEntrada = '6e4c0002-7b3a-4c8e-9f2a-1a2b3c4d5e6f'; // dispositivo -> nó
  static const pacoteSaida = '6e4c0003-7b3a-4c8e-9f2a-1a2b3c4d5e6f'; // nó -> dispositivo
  static const controle = '6e4c0004-7b3a-4c8e-9f2a-1a2b3c4d5e6f';
  static const prefixoNome = 'RL-'; // nome curto para caber no anúncio BLE
  static const mtu = 185;
  static const maxGrupos = 8;

  static const cmdRegistrar = 0x01; // id(4) n(1) grupos(4n)
  static const cmdConfirmar = 0x02; // msgId(4)

  static const evtRegistrado = 0x81; // pendentes(1)
  static const evtAceita = 0x82; // msgId(4)
  static const evtEntregue = 0x83; // msgId(4)
  static const evtErro = 0x8F; // codigo(1) msgId(4)

  static const erroNaoRegistrado = 1;
  static const erroPacoteInvalido = 2;
  static const erroSemEspaco = 3;
}
