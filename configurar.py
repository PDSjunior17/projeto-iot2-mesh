#!/usr/bin/env python3
"""Prepara o ambiente do projeto Rede LoRa depois do `git clone`.

Faz, nesta ordem, só o que ainda não estiver feito (pode rodar de novo à vontade):

  1. confere git e Python;
  2. instala o PlatformIO (num ambiente próprio em .ferramentas/) se não houver;
  3. baixa o Flutter (em .ferramentas/flutter) se não houver;
  4. confere Docker, Node.js e Android SDK (só avisa: não dá para instalar sozinho);
  5. baixa a plataforma e as bibliotecas dos 4 firmwares (PlatformIO): nó Heltec,
     nó ESP32 + SX1276, estação com display e o firmware de usuário;
  6. roda `pub get` na biblioteca Dart, nos aplicativos (mensagens e estação),
     no receptor e no anunciador;
  7. cria os arquivos .env dos servidores (IPFS e anunciador com um TOKEN
     aleatório; receptor a partir do modelo, para você preencher);
  8. (opcional) gera os certificados do servidor MQTT;
  9. (opcional) roda os testes que não precisam de hardware: firmware no PC,
     biblioteca Dart, aplicativos, receptor, anunciador e análise do site.

Roteiros das contas externas: docs/roteiro_firebase.md e docs/roteiro_aws.md.

Use pelos atalhos configurar.sh (Linux/macOS) ou configurar.bat (Windows).
Só biblioteca padrão do Python: não precisa instalar nada antes.

Opções:
  --verificar            só mostra o que falta, sem instalar ou alterar nada
  --testar               ao final, roda os testes (firmware no PC e biblioteca Dart)
  --compilar             ao final, compila os dois firmwares (demora alguns minutos)
  --sem-flutter          não baixa o Flutter (pula as etapas que dependem dele)
  --mqtt-servidor END    gera os certificados MQTT para esse endereço (precisa de sh e openssl)
"""
import argparse
import os
import platform
import secrets
import shutil
import subprocess
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
FERR = RAIZ / ".ferramentas"
VENV = FERR / "pio-venv"
FLUTTER_DIR = FERR / "flutter"
FLUTTER_URL = "https://github.com/flutter/flutter.git"
WINDOWS = platform.system() == "Windows"

# (pasta, ambiente do platformio.ini)
PROJETOS_PIO = [
    ("firmware_no", "no_lora"),               # nó Heltec WiFi LoRa 32 V3
    ("firmware_no_esp32", "no_esp32"),        # nó ESP32 + SX1276
    ("estacao_display", "esp32"),             # estação: botão, LDR e display
    ("firmware_usuario", "usuario_esp32"),    # exemplos da biblioteca Arduino
]
PROJETOS_FLUTTER = [
    "flutter/rede_lora",
    "flutter/rede_lora/example",
    "flutter/rede_lora/feed",
    "flutter/rede_lora_v2",
    "flutter/estacao_app",
]
PROJETOS_DART = ["servidor/receptor", "servidor/anunciador"]
# Testes sem hardware: (pasta, "flutter" ou "dart")
TESTES_DART = [
    ("flutter/rede_lora", "flutter"),
    ("flutter/rede_lora_v2", "flutter"),
    ("flutter/estacao_app", "flutter"),
    ("servidor/receptor", "dart"),
    ("servidor/anunciador", "dart"),
]

resultado = []  # (nivel, texto); nivel: ok, aviso, erro


def ok(t):
    resultado.append(("ok", t)); print(f"  [ok]    {t}")


def aviso(t):
    resultado.append(("aviso", t)); print(f"  [aviso] {t}")


def erro(t):
    resultado.append(("erro", t)); print(f"  [ERRO]  {t}")


def etapa(t):
    print(f"\n== {t}")


def rodar(cmd, cwd=None, env=None):
    """Executa mostrando a saída. Devolve True se terminou com código 0."""
    print("  $ " + " ".join(str(c) for c in cmd))
    try:
        return subprocess.run([str(c) for c in cmd], cwd=cwd, env=env).returncode == 0
    except OSError as e:
        print(f"  falhou ao executar: {e}")
        return False


def achar(*nomes):
    for n in nomes:
        p = shutil.which(n)
        if p:
            return p
    return None


def pio_exe():
    bin_venv = VENV / ("Scripts" if WINDOWS else "bin")
    for n in ("pio", "platformio"):
        for ext in (".exe", "") if WINDOWS else ("",):
            p = bin_venv / (n + ext)
            if p.exists():
                return str(p)
    return achar("pio", "platformio")


def flutter_bin():
    return FLUTTER_DIR / "bin"


def flutter_exe():
    local = flutter_bin() / ("flutter.bat" if WINDOWS else "flutter")
    if local.exists():
        return str(local)
    return achar("flutter")


def dart_exe():
    local = flutter_bin() / ("dart.bat" if WINDOWS else "dart")
    if local.exists():
        return str(local)
    p = achar("dart")
    if p:
        return p
    f = flutter_exe()  # o Dart vem dentro do Flutter
    if f:
        cand = Path(f).resolve().parent / ("dart.bat" if WINDOWS else "dart")
        if cand.exists():
            return str(cand)
    return None


# ----------------------------------------------------------------- etapas ----

def checar_basico():
    etapa("1. Git e Python")
    if sys.version_info < (3, 8):
        erro(f"Python {platform.python_version()} é antigo; use 3.8 ou mais novo")
    else:
        ok(f"Python {platform.python_version()}")
    if achar("git"):
        ok("git encontrado")
    else:
        erro("git não encontrado. Instale em https://git-scm.com/downloads")


def garantir_pio(so_verificar):
    etapa("2. PlatformIO")
    p = pio_exe()
    if p:
        ok(f"PlatformIO: {p}")
        return p
    if so_verificar:
        aviso("PlatformIO não instalado (será instalado em .ferramentas/pio-venv)")
        return None
    print("  PlatformIO não encontrado; instalando num ambiente próprio.")
    FERR.mkdir(exist_ok=True)
    if not VENV.exists() and not rodar([sys.executable, "-m", "venv", VENV]):
        erro("não consegui criar o ambiente virtual (no Debian/Ubuntu: sudo apt install python3-venv)")
        return None
    py = VENV / ("Scripts/python.exe" if WINDOWS else "bin/python")
    if not rodar([py, "-m", "pip", "install", "--upgrade", "platformio"]):
        erro("falha ao instalar o PlatformIO com pip (confira a internet)")
        return None
    p = pio_exe()
    if p:
        ok(f"PlatformIO instalado: {p}")
    else:
        erro("PlatformIO instalado, mas o executável não foi encontrado")
    return p


def garantir_flutter(so_verificar, sem_flutter):
    etapa("3. Flutter (inclui o Dart)")
    f = flutter_exe()
    if f:
        ok(f"Flutter: {f}")
        return f
    if sem_flutter:
        aviso("Flutter ausente e --sem-flutter usado: etapas Dart/Flutter puladas")
        return None
    if so_verificar:
        aviso("Flutter não instalado (será baixado para .ferramentas/flutter, cerca de 1 GB)")
        return None
    if not achar("git"):
        erro("sem git não dá para baixar o Flutter")
        return None
    print("  Flutter não encontrado; baixando o canal stable (pode demorar).")
    FERR.mkdir(exist_ok=True)
    if not FLUTTER_DIR.exists() and not rodar(
        ["git", "clone", "--depth", "1", "-b", "stable", FLUTTER_URL, FLUTTER_DIR]
    ):
        erro("falha ao baixar o Flutter")
        return None
    f = flutter_exe()
    if not f:
        erro("Flutter baixado, mas o executável não foi encontrado")
        return None
    print("  Preparando o Flutter pela primeira vez (baixa o Dart e o engine).")
    if rodar([f, "--version"]) and rodar([f, "precache", "--android"]):
        ok("Flutter instalado em .ferramentas/flutter")
    else:
        aviso("Flutter baixado, mas a preparação inicial falhou; rode `flutter doctor` depois")
    return f


def checar_extras():
    etapa("4. Docker, Node.js e Android SDK (só conferência)")
    if achar("docker"):
        ok("Docker encontrado")
    else:
        aviso("Docker não encontrado: necessário só para os servidores (receptor, IPFS, anunciador). "
              "Instale em https://docs.docker.com/get-docker/")
    if achar("g++", "clang++"):
        ok("compilador C++ encontrado (testes do firmware no PC)")
    else:
        aviso("compilador C++ não encontrado: necessário só para os testes do firmware no PC. "
              "Debian/Ubuntu: sudo apt install build-essential zlib1g-dev | macOS: xcode-select --install | "
              "Windows: MSYS2 (pacman -S mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-zlib)")
    if achar("node"):
        ok("Node.js encontrado")
    else:
        aviso("Node.js não encontrado: necessário para os testes do site e para publicá-lo no Firebase "
              "(npx firebase-tools). Instale em https://nodejs.org")
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if sdk and Path(sdk).exists():
        ok(f"Android SDK: {sdk}")
    else:
        aviso("Android SDK não encontrado: necessário só para gerar o APK. "
              "Instale o Android Studio e rode `flutter doctor`")


def preparar_pio(pio, so_verificar, compilar):
    etapa("5. Firmwares (PlatformIO)")
    if not pio:
        aviso("sem PlatformIO: etapa pulada")
        return
    if so_verificar:
        aviso("ambiente PlatformIO dos firmwares seria baixado agora")
        return
    for proj, ambiente in PROJETOS_PIO:
        d = RAIZ / proj
        if not (d / "platformio.ini").exists():
            aviso(f"{proj}: platformio.ini não encontrado")
            continue
        env = ["-e", ambiente]
        if rodar([pio, "pkg", "install", "-d", d] + env):
            ok(f"{proj}: plataforma e bibliotecas baixadas")
        else:
            erro(f"{proj}: falha ao baixar dependências")
            continue
        if compilar:
            if rodar([pio, "run", "-d", d] + env):
                ok(f"{proj}: compilou")
            else:
                erro(f"{proj}: erro de compilação")


def preparar_dart(flutter, so_verificar):
    etapa("6. Dependências Dart/Flutter")
    if not flutter:
        aviso("sem Flutter: etapa pulada")
        return
    if so_verificar:
        aviso("`pub get` seria executado agora")
        return
    for proj in PROJETOS_FLUTTER:
        d = RAIZ / proj
        if not (d / "pubspec.yaml").exists():
            continue
        if rodar([flutter, "pub", "get"], cwd=d):
            ok(f"{proj}: pub get")
        else:
            erro(f"{proj}: pub get falhou")
    dart = dart_exe()
    for proj in PROJETOS_DART:
        d = RAIZ / proj
        if not (d / "pubspec.yaml").exists():
            continue
        if dart and rodar([dart, "pub", "get"], cwd=d):
            ok(f"{proj}: pub get")
        else:
            erro(f"{proj}: pub get falhou")


def preparar_env(so_verificar):
    etapa("7. Arquivos .env dos servidores")
    ipfs = RAIZ / "servidor/ipfs"
    anun = RAIZ / "servidor/anunciador"
    rec = RAIZ / "servidor/receptor"
    if (rec / ".env").exists():
        ok("servidor/receptor/.env já existe (não alterado)")
    elif (rec / "exemplo.env").exists():
        if so_verificar:
            aviso("servidor/receptor/.env seria criado a partir do modelo")
        else:
            shutil.copy(rec / "exemplo.env", rec / ".env")
            try:
                (rec / ".env").chmod(0o600)
            except OSError:
                pass
            aviso("servidor/receptor/.env criado: preencha MQTT_*, FIREBASE_CHAVE e FIREBASE_BANCO "
                  "(docs/roteiro_firebase.md)")
    token = None
    for pasta in (ipfs, anun):
        env = pasta / ".env"
        modelo = pasta / "exemplo.env"
        nome = pasta.relative_to(RAIZ)
        if env.exists():
            ok(f"{nome}/.env já existe (não alterado)")
            continue
        if not modelo.exists():
            aviso(f"{nome}/exemplo.env não encontrado")
            continue
        if so_verificar:
            aviso(f"{nome}/.env seria criado")
            continue
        if token is None:
            token = ler_token(ipfs / ".env") or ler_token(anun / ".env") or secrets.token_urlsafe(24)
        texto = modelo.read_text(encoding="utf-8").replace("troque-este-token", token)
        env.write_text(texto, encoding="utf-8")
        try:
            env.chmod(0o600)
        except OSError:
            pass
        ok(f"{nome}/.env criado com TOKEN aleatório (o mesmo nos dois servidores)")
    if (anun / ".env").exists():
        aviso("edite servidor/anunciador/.env: MQTT_SERVIDOR, MQTT_USUARIO e MQTT_SENHA são do seu servidor")


def ler_token(arq):
    if not arq.exists():
        return None
    for linha in arq.read_text(encoding="utf-8").splitlines():
        if linha.startswith("TOKEN=") and "troque" not in linha:
            return linha.split("=", 1)[1].strip()
    return None


def preparar_mqtt(endereco, so_verificar):
    etapa("8. Certificados do servidor MQTT")
    if not endereco:
        print("  (pulado: use --mqtt-servidor ENDERECO para gerar)")
        return
    if (RAIZ / "servidor/mqtt/dados/certs/ca.pem").exists():
        ok("certificados já existem (não alterados)")
        return
    if so_verificar:
        aviso("certificados seriam gerados agora")
        return
    sh, openssl = achar("sh", "bash"), achar("openssl")
    if not sh or not openssl:
        erro("precisa de sh e openssl (no Windows, use o Git Bash ou o WSL e rode servidor/mqtt/preparar.sh)")
        return
    if rodar([sh, "preparar.sh", endereco], cwd=RAIZ / "servidor/mqtt"):
        ok("certificados gerados em servidor/mqtt/dados/certs (copie ca.pem para o cartão SD dos nós)")
    else:
        erro("preparar.sh falhou")


def testar(pio, flutter):
    etapa("9. Testes (sem hardware)")
    if pio and not achar("g++", "clang++"):
        aviso("firmware_no: sem compilador C++, testes do protocolo no PC pulados (ver etapa 4)")
    elif pio:
        if rodar([pio, "test", "-d", RAIZ / "firmware_no", "-e", "native"]):
            ok("firmware_no: testes do protocolo no PC passaram")
        else:
            erro("firmware_no: testes do protocolo falharam")
    dart = dart_exe()
    for proj, ferramenta in TESTES_DART:
        d = RAIZ / proj
        if not (d / "test").exists():
            continue
        exe = flutter if ferramenta == "flutter" else dart
        if not exe:
            aviso(f"{proj}: sem {ferramenta}, testes pulados")
            continue
        if rodar([exe, "test"], cwd=d):
            ok(f"{proj}: testes passaram")
        else:
            erro(f"{proj}: testes falharam")
    node = achar("node")
    teste_site = RAIZ / "site/tool/analise.test.mjs"
    if node and teste_site.exists():
        if rodar([node, "--test", teste_site]):
            ok("site: testes da análise de dados passaram")
        else:
            erro("site: testes da análise de dados falharam")
    elif teste_site.exists():
        aviso("site: sem Node.js, testes pulados")


def resumo():
    print("\n" + "=" * 60 + "\nResumo")
    for nivel, texto in resultado:
        marca = {"ok": "[ok]   ", "aviso": "[aviso]", "erro": "[ERRO] "}[nivel]
        if nivel != "ok":
            print(f"  {marca} {texto}")
    n = {k: sum(1 for x in resultado if x[0] == k) for k in ("ok", "aviso", "erro")}
    print(f"\n  {n['ok']} ok, {n['aviso']} avisos, {n['erro']} erros")
    print("""
Próximos passos (manuais, dependem das suas contas e do hardware):
  - Cartão SD do nó: copie cartao_sd/config.ini, preencha [wifi] e [internet] (docs/configuracao.md).
  - Firebase (banco, login e site): docs/roteiro_firebase.md
  - AWS (receptor, servidor de arquivos e anunciador): docs/roteiro_aws.md
  - Gravar um nó Heltec:   cd firmware_no && pio run -e no_lora -t upload
  - Gravar a estação:      cd estacao_display && pio run -e esp32 -t upload
  - Aplicativos:           cd flutter/rede_lora_v2 && flutter build apk   (ou os APKs da release)
  - Guia completo: docs/guia_implantacao.md
""")
    if FERR.exists():
        extra = [str(VENV / ("Scripts" if WINDOWS else "bin")), str(flutter_bin())]
        print("Ferramentas instaladas em .ferramentas/. Para usar `pio` e `flutter` no terminal, adicione ao PATH:")
        for e in extra:
            print("    " + e)


def main():
    ap = argparse.ArgumentParser(description="Configura o ambiente do projeto Rede LoRa.")
    ap.add_argument("--verificar", action="store_true")
    ap.add_argument("--testar", action="store_true")
    ap.add_argument("--compilar", action="store_true")
    ap.add_argument("--sem-flutter", action="store_true")
    ap.add_argument("--mqtt-servidor", metavar="ENDERECO")
    a = ap.parse_args()

    # Sem isto, ao redirecionar para um arquivo, as mensagens do script saem fora de
    # ordem em relação à saída dos programas que ele chama.
    try:
        sys.stdout.reconfigure(line_buffering=True)
    except AttributeError:
        pass
    os.chdir(RAIZ)
    print(f"Projeto: {RAIZ}\nSistema: {platform.system()} {platform.release()}")
    if a.verificar:
        print("Modo --verificar: nada será instalado nem alterado.")

    checar_basico()
    pio = garantir_pio(a.verificar)
    flutter = garantir_flutter(a.verificar, a.sem_flutter)
    checar_extras()
    preparar_pio(pio, a.verificar, a.compilar)
    preparar_dart(flutter, a.verificar)
    preparar_env(a.verificar)
    preparar_mqtt(a.mqtt_servidor, a.verificar)
    if a.testar and not a.verificar:
        testar(pio, flutter)
    resumo()
    sys.exit(1 if any(n == "erro" for n, _ in resultado) else 0)


if __name__ == "__main__":
    main()
