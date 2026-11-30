"""API de arquivos da rede LoRa, na frente de um nó IPFS (kubo).

  POST /arquivos            corpo = bytes do arquivo (já cifrado pelo cliente)
                            cabeçalho Authorization: Bearer <TOKEN>
                            resposta {"cid": "Qm...", "mh": "<multihash em hex>", "tamanho": n}
  GET  /arquivos/<mh|cid>   devolve os bytes (sem token: quem tem o identificador
                            só obtém bytes cifrados)
  GET  /saude               {"ok": true}

O arquivo é fixado (pin) no IPFS. Um índice guarda quando cada arquivo entrou;
os mais velhos que RETENCAO_DIAS são despinados e coletados.
Só biblioteca padrão do Python.
"""
import hashlib
import hmac
import json
import os
import re
import threading
import tempfile
import time
import http.client
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KUBO = os.environ.get("KUBO", "http://ipfs:5001")
TOKEN = os.environ.get("TOKEN", "")
MAX_BYTES = int(float(os.environ.get("MAX_MB", "200")) * 1024 * 1024)
RETENCAO_S = float(os.environ.get("RETENCAO_DIAS", "30")) * 86400
INDICE = os.environ.get("INDICE", "/indice/arquivos.json")
ALFABETO = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
trava = threading.Lock()


def b58(b):
    n = int.from_bytes(b, "big")
    s = ""
    while n:
        n, r = divmod(n, 58)
        s = ALFABETO[r] + s
    return "1" * (len(b) - len(b.lstrip(b"\0"))) + s


def b58_ler(s):
    n = 0
    for ch in s:
        n = n * 58 + ALFABETO.index(ch)
    corpo = n.to_bytes((n.bit_length() + 7) // 8, "big")
    return b"\0" * (len(s) - len(s.lstrip("1"))) + corpo


def para_cid(ident):
    """Aceita o multihash em hex (68 caracteres) ou o CID v0 (Qm...)."""
    if re.fullmatch(r"1220[0-9a-fA-F]{64}", ident):
        return b58(bytes.fromhex(ident))
    if re.fullmatch(r"Qm[1-9A-HJ-NP-Za-km-z]{44}", ident):
        return ident
    return None


def kubo(caminho, dados=None, tipo=None, tempo=120):
    req = urllib.request.Request(KUBO + caminho, data=dados if dados is not None else b"", method="POST")
    if tipo:
        req.add_header("Content-Type", tipo)
    with urllib.request.urlopen(req, timeout=tempo) as r:
        return r.read()


def ler_indice():
    try:
        with open(INDICE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def gravar_indice(ind):
    os.makedirs(os.path.dirname(INDICE), exist_ok=True)
    tmp = INDICE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(ind, f)
    os.replace(tmp, INDICE)


BLOCO = 1024 * 1024
SOBRA_CIFRA = 16


def adicionar(arq, tam):
    """Manda o arquivo temporário [arq] ao kubo aos poucos (sem carregar tudo na memória)."""
    arq.seek(0)
    limite = "----redelora" + hashlib.sha256(arq.read(64) + os.urandom(8)).hexdigest()[:24]
    arq.seek(0)
    ini = ("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a\"\r\n"
           "Content-Type: application/octet-stream\r\n\r\n" % limite).encode()
    fim = ("\r\n--%s--\r\n" % limite).encode()
    host, _, porta = urllib.parse.urlparse(KUBO).netloc.partition(":")
    con = http.client.HTTPConnection(host, int(porta or 80), timeout=1800)
    try:
        con.putrequest("POST", "/api/v0/add?pin=true&cid-version=0&quieter=true")
        con.putheader("Content-Type", "multipart/form-data; boundary=" + limite)
        con.putheader("Content-Length", str(len(ini) + tam + len(fim)))
        con.endheaders()
        con.send(ini)
        while True:
            bloco = arq.read(BLOCO)
            if not bloco:
                break
            con.send(bloco)
        con.send(fim)
        resp = con.getresponse()
        r = resp.read()
        if resp.status != 200:
            raise ValueError("kubo %d" % resp.status)
    except OSError as e:
        raise urllib.error.URLError(e)
    finally:
        con.close()
    cid = json.loads(r.decode().strip().splitlines()[-1])["Hash"]
    with trava:
        ind = ler_indice()
        ind[cid] = time.time()
        gravar_indice(ind)
    return cid


def limpar():
    """Despina o que passou da retenção e manda o kubo coletar."""
    if RETENCAO_S <= 0:
        return 0
    with trava:
        ind = ler_indice()
        velhos = [c for c, t in ind.items() if time.time() - t > RETENCAO_S]
        for cid in velhos:
            try:
                kubo("/api/v0/pin/rm?arg=" + cid)
            except urllib.error.URLError:
                pass
            ind.pop(cid, None)
        if velhos:
            gravar_indice(ind)
    if velhos:
        try:
            kubo("/api/v0/repo/gc", tempo=600)
        except urllib.error.URLError:
            pass
    return len(velhos)


class Pedido(BaseHTTPRequestHandler):
    server_version = "RedeLoRaArquivos/1"

    def responder(self, codigo, corpo, tipo="application/json"):
        if isinstance(corpo, (dict, list)):
            corpo = json.dumps(corpo).encode()
        self.send_response(codigo)
        self.send_header("Content-Type", tipo)
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def log_message(self, fmt, *args):
        print("%s %s" % (self.address_string(), fmt % args))

    def do_GET(self):
        if self.path == "/saude":
            return self.responder(200, {"ok": True})
        m = re.fullmatch(r"/arquivos/([0-9A-Za-z]+)", self.path)
        cid = para_cid(m.group(1)) if m else None
        if not cid:
            return self.responder(404, {"erro": "identificador invalido"})
        with trava:
            conhecido = cid in ler_indice()
        if not conhecido:  # não vira um gateway aberto para o IPFS inteiro
            return self.responder(404, {"erro": "arquivo nao encontrado"})
        try:
            tam = json.loads(kubo("/api/v0/files/stat?arg=/ipfs/" + cid))["Size"]
            req = urllib.request.Request(KUBO + "/api/v0/cat?arg=" + cid, data=b"", method="POST")
            origem = urllib.request.urlopen(req, timeout=1800)
        except (urllib.error.URLError, ValueError, KeyError):
            return self.responder(502, {"erro": "IPFS indisponivel"})
        with origem:
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(tam))
            self.end_headers()
            while True:
                bloco = origem.read(BLOCO)
                if not bloco:
                    break
                self.wfile.write(bloco)

    def do_POST(self):
        if self.path != "/arquivos":
            return self.responder(404, {"erro": "caminho invalido"})
        dado = self.headers.get("Authorization", "")
        if not TOKEN or not hmac.compare_digest(dado.encode(), ("Bearer " + TOKEN).encode()):
            return self.responder(401, {"erro": "token invalido"})
        try:
            tam = int(self.headers.get("Content-Length", ""))
        except ValueError:
            return self.responder(411, {"erro": "falta Content-Length"})
        if tam <= 0:
            return self.responder(400, {"erro": "arquivo vazio"})
        if tam > MAX_BYTES + SOBRA_CIFRA:  # o aplicativo cifra: 16 bytes a mais que o arquivo
            return self.responder(413, {"erro": "arquivo maior que %d bytes" % MAX_BYTES})
        with tempfile.TemporaryFile() as arq:
            falta = tam
            while falta:
                bloco = self.rfile.read(min(BLOCO, falta))
                if not bloco:
                    return self.responder(400, {"erro": "corpo incompleto"})
                arq.write(bloco)
                falta -= len(bloco)
            try:
                cid = adicionar(arq, tam)
            except (urllib.error.URLError, ValueError, KeyError):
                return self.responder(502, {"erro": "IPFS indisponivel"})
        self.responder(201, {"cid": cid, "mh": b58_ler(cid).hex(), "tamanho": tam})


def faxina():
    while True:
        time.sleep(3600)
        try:
            n = limpar()
            if n:
                print("retencao: %d arquivo(s) removido(s)" % n)
        except Exception as e:  # a faxina nunca derruba o servidor
            print("retencao: erro", e)


if __name__ == "__main__":
    threading.Thread(target=faxina, daemon=True).start()
    print("API de arquivos na porta 8090; limite %d bytes; retencao %.0f dias" % (MAX_BYTES, RETENCAO_S / 86400))
    ThreadingHTTPServer(("0.0.0.0", 8090), Pedido).serve_forever()
