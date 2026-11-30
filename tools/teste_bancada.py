#!/usr/bin/env python3
"""Teste de bancada ponta a ponta com 2 nós Heltec e 1 ESP32 de usuário.

Uso: python3 tools/teste_bancada.py --no-a /dev/ttyUSB0 --no-b /dev/ttyUSB1 --usuario /dev/ttyUSB2

Cenário (o mesmo ESP32 faz o papel dos dois usuários, trocando de ID e de nó):
  1. usuário 1 conecta no nó A e envia uma mensagem curta e uma longa (em blocos) para o usuário 2
  2. o nó B recebe as duas pelo LoRa e guarda (usuário 2 não está conectado)
  3. o ESP32 vira usuário 2, conecta no nó B e recebe as mensagens guardadas
  4. o nó B gera o ACK, o nó A recebe e marca como entregue
  5. entrega local: usuário 2 manda para ele mesmo pelo nó B
"""
import argparse
import re
import sys
import threading
import time

import serial


class Porta:
    def __init__(self, nome, dispositivo):
        self.nome = nome
        self.s = serial.Serial(dispositivo, 115200, timeout=0.1)
        self.linhas = []
        self.lidas = 0
        self.trava = threading.Lock()
        threading.Thread(target=self._ler, daemon=True).start()

    def reiniciar(self):
        self.s.dtr = False
        self.s.rts = True
        time.sleep(0.1)
        self.s.rts = False

    def _ler(self):
        buf = b""
        while True:
            buf += self.s.read(256)
            while b"\n" in buf:
                linha, buf = buf.split(b"\n", 1)
                texto = linha.decode(errors="replace").rstrip()
                if texto:
                    print(f"{self.nome:>8} | {texto}", flush=True)
                    with self.trava:
                        self.linhas.append(texto)

    def enviar(self, cmd):
        print(f"{self.nome:>8} < {cmd}", flush=True)
        self.s.write((cmd + "\n").encode())

    def esperar(self, padrao, timeout=30):
        """Espera uma linha nova que case com `padrao`; retorna o match."""
        fim = time.time() + timeout
        rx = re.compile(padrao)
        while time.time() < fim:
            with self.trava:
                while self.lidas < len(self.linhas):
                    m = rx.search(self.linhas[self.lidas])
                    self.lidas += 1
                    if m:
                        return m
            time.sleep(0.05)
        raise TimeoutError(f"{self.nome}: não apareceu /{padrao}/ em {timeout}s")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-a", default="/dev/ttyUSB0")
    ap.add_argument("--no-b", default="/dev/ttyUSB1")
    ap.add_argument("--usuario", default="/dev/ttyUSB2")
    ap.add_argument("--tamanho-longa", type=int, default=1500)
    a = ap.parse_args()

    no_a, no_b, u = Porta("NO_A", a.no_a), Porta("NO_B", a.no_b), Porta("USUARIO", a.usuario)
    for p in (no_a, no_b, u):
        p.reiniciar()
    nome_a = no_a.esperar(r"BLE (RL-\w+)", 20).group(1)
    nome_b = no_b.esperar(r"BLE (RL-\w+)", 20).group(1)
    u.esperar(r"Comandos", 20)
    resultados = []

    def etapa(nome, fn):
        t = time.time()
        try:
            fn()
            resultados.append((nome, "OK", time.time() - t))
        except TimeoutError as e:
            resultados.append((nome, f"FALHOU: {e}", time.time() - t))
            raise

    def conectar_como(uid, no_nome):
        u.enviar(f"id {uid}")
        u.esperar(r"ID = ")
        u.enviar(f"conectar {no_nome}")
        u.esperar(r"CONECTADO", 30)
        return u.esperar(r"REGISTRADO \((\d+) pendentes\)", 10)

    try:
        etapa("usuário 1 conecta no nó A", lambda: conectar_como("1", nome_a))

        def curta():
            u.enviar("msg 2 Ola usuario 2, aqui e o usuario 1")
            msg = u.esperar(r"ENVIADA (\w+)").group(1)
            u.esperar(rf"ACEITA {msg}")
            no_a.esperar(r"TX MSG")
            no_b.esperar(r"OK \w+ 1>2", 20)
        etapa("mensagem curta A -> B (LoRa)", curta)

        def longa():
            no_b.enviar("perder 1")  # força a recuperação por NACK
            no_b.esperar("TESTE: perder 1")
            u.enviar(f"longa 2 {a.tamanho_longa}")
            msg = u.esperar(r"ENVIADA (\w+)", 60).group(1)
            u.esperar(rf"ACEITA {msg}", 30)
            no_b.esperar(r"TESTE descartei BLK", 60)
            no_b.esperar(r"NACK \w+ falta \d+", 30)
            no_a.esperar(r"NACK \w+: envio \d+", 30)
            no_b.esperar(r"OK \w+ 1>2", 60)
        etapa(f"mensagem longa ({a.tamanho_longa} B) em blocos + bloco perdido (NACK)", longa)

        def entrega():
            u.enviar("sair")
            u.esperar("DESCONECTADO")
            m = conectar_como("2", nome_b)
            if int(m.group(1)) != 2:
                raise TimeoutError(f"esperava 2 pendentes, veio {m.group(1)}")
            # O nó entrega as guardadas em qualquer ordem.
            vistas = set()
            fim = time.time() + 20
            while len(vistas) < 2:
                m = u.esperar(r"RECEBIDA \w+ de 00000001 \((\d+) bytes\): (Ola usuario 2|Linha 0)", max(1, fim - time.time()))
                vistas.add(m.group(2))
        etapa("usuário 2 conecta no nó B e recebe as guardadas", entrega)

        def ack():
            no_b.esperar(r"ENTREGUE", 20)
            no_a.esperar(r"RX ACK", 30)
            no_a.esperar(r"ENTREGUE", 10)
        etapa("ACK volta do nó B ao nó A", ack)

        def local():
            u.enviar("msg 2 mensagem para mim mesmo")
            msg = u.esperar(r"ENVIADA (\w+)").group(1)
            u.esperar(rf"RECEBIDA {msg}", 15)
            u.esperar(rf"ENTREGUE {msg}", 15)
        etapa("entrega local no mesmo nó", local)
    except TimeoutError:
        pass

    print("\n===== RESULTADO =====")
    for nome, status, dur in resultados:
        print(f"{status:<8} {nome} ({dur:.1f}s)" if status == "OK" else f"{nome}: {status}")
    ok = len(resultados) == 6 and all(s == "OK" for _, s, _ in resultados)
    print("TUDO OK" if ok else "HOUVE FALHAS")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
