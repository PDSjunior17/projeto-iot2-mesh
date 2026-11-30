#!/usr/bin/env python3
"""Implementação de referência (independente) do formato dos pacotes.

Gera test_vectors/vetores.json, usado pelos testes do C++ e do Dart,
e arduino/RedeLoRa/test_vectors.h (o mesmo conteúdo para o teste nativo C++).
Uso: python3 tools/gerar_vetores.py
"""
import json
import struct
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent

NIVEL1, GRUPO, COMPRIMIDO = 0x10, 0x08, 0x04


def ctrl(idi, flags=0):
    return (idi << 5) | flags


def msg(idi, flags, ttl, msg_id, dest, rem, dados):
    return struct.pack("<BBIII", ctrl(idi, flags), ttl, msg_id, dest, rem) + dados


def bloco(flags, ttl, msg_id, n, dados):
    return struct.pack("<BBIB", ctrl(1, flags), ttl, msg_id, n) + dados


def cabecalho(flags, ttl, msg_id, dest, rem, n):
    return struct.pack("<BBIIIB", ctrl(2, flags), ttl, msg_id, dest, rem, n)


def ack(ttl, msg_id):
    return struct.pack("<BBI", ctrl(4), ttl, msg_id)


def nack(ttl, msg_id, faltando):
    bm = bytearray(32)
    for i in faltando:
        bm[i // 8] |= 1 << (i % 8)
    return struct.pack("<BBI", ctrl(5), ttl, msg_id) + bytes(bm)


def campos_bitmap(faltando):
    return sorted(faltando)


vetores = [
    {"nome": "mensagem_texto_nivel0", "idi": 0, "flags": 0, "ttl": 7,
     "msg_id": 0x12345678, "destino": 0x00000002, "remetente": 0x00000001,
     "dados": "Ola rede".encode().hex(),
     "hex": msg(0, 0, 7, 0x12345678, 2, 1, b"Ola rede").hex()},
    {"nome": "mensagem_grupo_comprimida", "idi": 0, "flags": GRUPO | COMPRIMIDO, "ttl": 3,
     "msg_id": 0xA1B2C3D4, "destino": 0xCAFEBABE, "remetente": 0x0000BEEF,
     "dados": "f348cd",
     "hex": msg(0, GRUPO | COMPRIMIDO, 3, 0xA1B2C3D4, 0xCAFEBABE, 0xBEEF, bytes.fromhex("f348cd")).hex()},
    {"nome": "bloco", "idi": 1, "flags": 0, "ttl": 7, "msg_id": 0x01020304, "bloco": 2,
     "dados": "000102030405",
     "hex": bloco(0, 7, 0x01020304, 2, bytes(range(6))).hex()},
    {"nome": "cabecalho_nivel1", "idi": 2, "flags": NIVEL1, "ttl": 7, "msg_id": 0x01020304,
     "destino": 0x00000010, "remetente": 0x00000020, "n_blocos": 3,
     "hex": cabecalho(NIVEL1, 7, 0x01020304, 0x10, 0x20, 3).hex()},
    {"nome": "ipfs", "idi": 3, "flags": NIVEL1, "ttl": 7, "msg_id": 0x0000FFFF,
     "destino": 0x00000002, "remetente": 0x00000001,
     "dados": "1220" + "ab" * 32,
     "hex": msg(3, NIVEL1, 7, 0xFFFF, 2, 1, bytes.fromhex("1220" + "ab" * 32)).hex()},
    {"nome": "ack", "idi": 4, "flags": 0, "ttl": 7, "msg_id": 0x12345678,
     "hex": ack(7, 0x12345678).hex()},
    {"nome": "nack", "idi": 5, "flags": 0, "ttl": 1, "msg_id": 0x01020304,
     "faltando": campos_bitmap([0, 9, 254, 255]),
     "hex": nack(1, 0x01020304, [0, 9, 254, 255]).hex()},
    # Presença (IDI 6): mesmo formato do ACK; o campo msg_id leva o ID do nó.
    {"nome": "presenca", "idi": 6, "flags": 0, "ttl": 1, "msg_id": 0xA1B2C3D4,
     "hex": struct.pack("<BBI", ctrl(6), 1, 0xA1B2C3D4).hex()},
    # Resumo (IDI 7): parte 1 de 3 (índice 0), 2 pendentes e 1 entregue.
    {"nome": "resumo", "idi": 7, "flags": 0, "ttl": 1, "msg_id": 0xA1B2C3D4,
     "parte": 0, "total_partes": 3, "n_pendentes": 2,
     "dados": struct.pack("<III", 0x11111111, 0x22222222, 0x33333333).hex(),
     "hex": (struct.pack("<BBIBB", ctrl(7), 1, 0xA1B2C3D4, 0x02, 2)
             + struct.pack("<III", 0x11111111, 0x22222222, 0x33333333)).hex()},
    {"nome": "resumo_vazio", "idi": 7, "flags": 0, "ttl": 1, "msg_id": 0x00000009,
     "parte": 0, "total_partes": 1, "n_pendentes": 0,
     "hex": struct.pack("<BBIBB", ctrl(7), 1, 9, 0x00, 0).hex()},
]

invalidos = [
    {"nome": "vazio", "hex": ""},
    {"nome": "resumo_curto", "hex": (bytes([0xE0, 1]) + b"\x01\0\0\0").hex()},
    {"nome": "resumo_id_cortado", "hex": (struct.pack("<BBIBB", ctrl(7), 1, 5, 0, 0) + b"\x01\x02").hex()},
    {"nome": "resumo_pendentes_demais", "hex": (struct.pack("<BBIBB", ctrl(7), 1, 5, 0, 2) + b"\x01\0\0\0").hex()},
    {"nome": "resumo_parte_fora", "hex": struct.pack("<BBIBB", ctrl(7), 1, 5, 0x31, 0).hex()},
    {"nome": "ack_curto", "hex": ack(7, 1)[:-1].hex()},
    {"nome": "ack_id_zero", "hex": ack(7, 0).hex()},
    {"nome": "presenca_longa", "hex": (struct.pack("<BBI", ctrl(6), 1, 5) + b"\0").hex()},
    {"nome": "cabecalho_zero_blocos", "hex": cabecalho(0, 7, 5, 1, 2, 0).hex()},
    {"nome": "bloco_sem_dados", "hex": bloco(0, 7, 5, 0, b"").hex()},
    {"nome": "pacote_grande", "hex": msg(0, 0, 7, 5, 1, 2, bytes(115)).hex()},
    {"nome": "nack_curto", "hex": nack(1, 5, [1])[:-1].hex()},
]

import zlib
texto = ("A rede LoRa entrega mensagens assincronas. " * 8).encode()
comp = zlib.compressobj(9, zlib.DEFLATED, -15)
compressao = [{"nome": "texto_repetido", "texto": texto.decode(),
               "deflate_cru": (comp.compress(texto) + comp.flush()).hex()}]

saida = {"versao": 1, "validos": vetores, "invalidos": invalidos, "compressao": compressao}
(RAIZ / "test_vectors").mkdir(exist_ok=True)
(RAIZ / "test_vectors" / "vetores.json").write_text(json.dumps(saida, indent=2) + "\n")

# Cabeçalho C++ para o teste nativo (sem parser JSON no microcontrolador).
linhas = ["// GERADO por tools/gerar_vetores.py - não edite à mão.", "#pragma once", "",
          "struct VetorValido { const char* nome; const char* hex; int idi; int flags; int ttl;",
          "  unsigned long msgId; unsigned long destino; unsigned long remetente;",
          "  int nBlocos; int bloco; const char* dados; };", "",
          "static const VetorValido VETORES_VALIDOS[] = {"]
for v in vetores:
    linhas.append('  {"%s", "%s", %d, %d, %d, 0x%08XUL, 0x%08XUL, 0x%08XUL, %d, %d, "%s"},' % (
        v["nome"], v["hex"], v["idi"], v["flags"], v["ttl"], v["msg_id"],
        v.get("destino", 0), v.get("remetente", 0), v.get("n_blocos", 0), v.get("bloco", 0),
        v.get("dados", "")))
linhas += ["};", "", "static const char* const VETORES_INVALIDOS[] = {"]
for v in invalidos:
    linhas.append('  "%s",  // %s' % (v["hex"], v["nome"]))
linhas += ["};", ""]
destino_h = RAIZ / "firmware_no" / "test" / "test_protocolo" / "test_vectors.h"
destino_h.parent.mkdir(parents=True, exist_ok=True)
destino_h.write_text("\n".join(linhas))
print("ok:", len(vetores), "válidos,", len(invalidos), "inválidos")
