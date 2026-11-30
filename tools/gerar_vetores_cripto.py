#!/usr/bin/env python3
"""Gera os vetores de teste da criptografia nível 1 (docs/criptografia.md).

Usa a libsodium (PyNaCl), uma terceira implementação independente do
Monocypher (C++) e do pacote `cryptography` (Dart): as três têm que concordar.

    pip install pynacl
    python3 tools/gerar_vetores_cripto.py
"""
import hashlib
import json
import struct
from pathlib import Path

import nacl.bindings as sodium

RAIZ = Path(__file__).resolve().parent.parent
NIVEL1, GRUPO, COMPRIMIDO = 0x10, 0x08, 0x04


def h256(*partes):
    return hashlib.blake2b(b"".join(partes), digest_size=32).digest()


def u32(b):
    return struct.unpack("<I", b[:4])[0]


def id_da_chave(pub):
    return u32(h256(pub))


def ad(remetente, destino, flags):
    return struct.pack("<IIB", remetente, destino, flags & (NIVEL1 | GRUPO | COMPRIMIDO))


def cifrar(priv_rem, pub_dest, remetente, destino, flags, dados, efemera):
    E = sodium.crypto_scalarmult_base(efemera)
    S = sodium.crypto_scalarmult_base(priv_rem)
    dh_e = sodium.crypto_scalarmult(efemera, pub_dest)
    dh_s = sodium.crypto_scalarmult(priv_rem, pub_dest)
    k = h256(b"RedeLoRa-n1-msg", dh_e, dh_s, E, S, pub_dest)
    return E + sodium.crypto_aead_xchacha20poly1305_ietf_encrypt(dados, ad(remetente, destino, flags), bytes(24), k)


def chave_de_grupo(nome, senha):
    sal = hashlib.blake2b(b"RedeLoRa-grupo:" + nome.encode(), digest_size=16).digest()
    return sodium.crypto_pwhash_alg(32, senha.encode(), sal, 4, 32 * 1024, sodium.crypto_pwhash_ALG_ARGON2ID13)


def id_do_grupo(chave):
    return u32(h256(b"RedeLoRa-grupo-id", chave)) or 1


def cifrar_grupo(chave, remetente, grupo, flags, dados, nonce):
    return nonce + sodium.crypto_aead_xchacha20poly1305_ietf_encrypt(dados, ad(remetente, grupo, flags), nonce, chave)


def seq(inicio, n=32):
    return bytes((inicio + 7 * i) & 0xFF for i in range(n))


priv_a, priv_b = seq(0x11), seq(0x80)
pub_a, pub_b = sodium.crypto_scalarmult_base(priv_a), sodium.crypto_scalarmult_base(priv_b)
id_a, id_b = id_da_chave(pub_a), id_da_chave(pub_b)

individuais = []
for nome, flags, texto, efemera in [
    ("curta", NIVEL1, "Ola, so voce le isto.".encode(), seq(0x33)),
    ("vazia", NIVEL1, b"", seq(0x44)),
    ("comprimida", NIVEL1 | COMPRIMIDO, bytes.fromhex("f348cd"), seq(0x55)),
    ("longa", NIVEL1, bytes(range(256)) * 3, seq(0x66)),
]:
    individuais.append({
        "nome": nome, "remetente": id_a, "destino": id_b, "flags": flags,
        "efemera": efemera.hex(), "claro": texto.hex(),
        "cifrado": cifrar(priv_a, pub_b, id_a, id_b, flags, texto, efemera).hex(),
    })

grupos = []
for nome, senha, texto, nonce in [
    ("familia", "senha do grupo", "Mensagem do grupo privado".encode(), seq(0x21, 24)),
    ("Turma 2026", "çãé-acentos", b"", seq(0x9A, 24)),
]:
    k = chave_de_grupo(nome, senha)
    g = id_do_grupo(k)
    flags = NIVEL1 | GRUPO
    grupos.append({
        "nome": nome, "senha": senha, "chave": k.hex(), "id": g, "remetente": id_a, "flags": flags,
        "nonce": nonce.hex(), "claro": texto.hex(),
        "cifrado": cifrar_grupo(k, id_a, g, flags, texto, nonce).hex(),
    })

# Arquivos (docs/arquivos_ipfs.md): chave = BLAKE2b-256("RedeLoRa-arquivo" + semente), nonce 0, sem AD.
arquivos = []
for nome, conteudo, semente in [
    ("foto.jpg", bytes(range(256)) * 20, seq(0x05, 16)),
    ("", b"x", seq(0xC0, 16)),
    ("nome-comprido-demais.txt"[:15], b"", seq(0x77, 16)),
]:
    chave = h256(b"RedeLoRa-arquivo", semente)
    cif = sodium.crypto_aead_xchacha20poly1305_ietf_encrypt(conteudo, None, bytes(24), chave)
    mh = b"\x12\x20" + hashlib.sha256(cif).digest()  # nos testes: um multihash qualquer com o formato certo
    arquivos.append({
        "nome": nome, "semente": semente.hex(), "multihash": mh.hex(), "claro": conteudo.hex(), "cifrado": cif.hex(),
        "referencia": (b"\x01" + mh + semente + nome.encode()).hex(),
    })

saida = {
    "versao": 1,
    "arquivos": arquivos,
    "usuarios": [
        {"nome": "A", "privada": priv_a.hex(), "publica": pub_a.hex(), "id": id_a,
         "codigo": "RL1:" + pub_a.hex() + ":Ana"},
        {"nome": "B", "privada": priv_b.hex(), "publica": pub_b.hex(), "id": id_b,
         "codigo": "RL1:" + pub_b.hex()},
    ],
    "individuais": individuais,
    "grupos": grupos,
}
(RAIZ / "test_vectors" / "cripto.json").write_text(json.dumps(saida, indent=2, ensure_ascii=False) + "\n")


def c_str(s):
    return '"' + "".join("\\x%02x" % b for b in s.encode()) + '"'


L = ["// GERADO por tools/gerar_vetores_cripto.py - não edite à mão.", "#pragma once", "",
     "struct UsuarioCripto { const char* privada; const char* publica; unsigned long id; const char* codigo; };",
     "struct VetorIndividual { const char* nome; unsigned long remetente, destino; int flags;",
     "  const char* efemera; const char* claro; const char* cifrado; };",
     "struct VetorGrupo { const char* nome; const char* senha; const char* chave; unsigned long id, remetente; int flags;",
     "  const char* nonce; const char* claro; const char* cifrado; };", "",
     "static const UsuarioCripto USUARIOS_CRIPTO[] = {"]
for u in saida["usuarios"]:
    L.append('  {"%s", "%s", 0x%08XUL, "%s"},' % (u["privada"], u["publica"], u["id"], u["codigo"]))
L += ["};", "", "static const VetorIndividual VETORES_INDIVIDUAIS[] = {"]
for v in individuais:
    L.append('  {"%s", 0x%08XUL, 0x%08XUL, %d, "%s", "%s", "%s"},' % (
        v["nome"], v["remetente"], v["destino"], v["flags"], v["efemera"], v["claro"], v["cifrado"]))
L += ["};", "", "static const VetorGrupo VETORES_GRUPO[] = {"]
for v in grupos:
    L.append('  {%s, %s, "%s", 0x%08XUL, 0x%08XUL, %d, "%s", "%s", "%s"},' % (
        c_str(v["nome"]), c_str(v["senha"]), v["chave"], v["id"], v["remetente"], v["flags"],
        v["nonce"], v["claro"], v["cifrado"]))
L += ["};", "", "struct VetorArquivo { const char* nome; const char* semente; const char* multihash;",
      "  const char* claro; const char* cifrado; const char* referencia; };", "",
      "static const VetorArquivo VETORES_ARQUIVO[] = {"]
for v in arquivos:
    L.append('  {"%s", "%s", "%s", "%s", "%s", "%s"},' % (
        v["nome"], v["semente"], v["multihash"], v["claro"], v["cifrado"], v["referencia"]))
L += ["};", ""]
destino = RAIZ / "firmware_no" / "test" / "test_cripto" / "vetores_cripto.h"
destino.parent.mkdir(parents=True, exist_ok=True)
destino.write_text("\n".join(L))
print("ok: ids %08X %08X, %d individuais, %d grupos" % (id_a, id_b, len(individuais), len(grupos)))
