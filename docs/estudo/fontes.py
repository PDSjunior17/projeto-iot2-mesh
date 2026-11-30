#!/usr/bin/env python3
"""Registro das referências do livro de estudo e verificação por acesso.

  python3 fontes.py        # acessa cada URL e grava fontes_status.json

VERIFICADO = a URL respondeu HTTP 200 nesta execução E o termo esperado aparece
no conteúdo. Isso confirma que a fonte existe e trata do assunto; NÃO confirma
cada afirmação do livro (por isso o checklist de conferência humana continua).
NÃO_VERIFICADO = falhou o acesso, o termo não apareceu ou o formato não foi lido.
"""
import json, subprocess, sys, concurrent.futures as cf
from pathlib import Path

AQUI = Path(__file__).resolve().parent

# id: (título, url, termo esperado no conteúdo)
F = {
 'progit': ('Pro Git (Chacon e Straub)', 'https://git-scm.com/book/en/v2/Git-Internals-Git-Objects', 'blob'),
 'gitdocs': ('Git Reference Manual', 'https://git-scm.com/docs/gittutorial', 'commit'),
 'arduino': ('Arduino Language Reference', 'https://docs.arduino.cc/language-reference/', 'digitalWrite'),
 'cppref': ('cppreference: C++ reference', 'https://en.cppreference.com/w/cpp/language/types', 'integer'),
 'esp32s3ds': ('ESP32-S3 Series Datasheet (Espressif)', 'https://www.espressif.com/sites/default/files/documentation/esp32-s3_datasheet_en.pdf', 'Xtensa'),
 'espidf': ('ESP-IDF Programming Guide, ESP32-S3', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/peripherals/spi_master.html', 'SPI'),
 'espidf_sleep': ('ESP-IDF: Sleep Modes', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/system/sleep_modes.html', 'Deep-sleep'),
 'espidf_adc': ('ESP-IDF: ADC Oneshot Mode Driver', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-reference/peripherals/adc_oneshot.html', 'ADC'),
 'heltec_v3': ('Heltec WiFi LoRa 32 V3: documentação', 'https://docs.heltec.org/en/node/esp32/wifi_lora_32/index.html', 'V3'),
 'platformio': ('PlatformIO Documentation', 'https://docs.platformio.org/en/latest/projectconf/index.html', 'platformio.ini'),
 'pio_test': ('PlatformIO: Unit Testing', 'https://docs.platformio.org/en/latest/advanced/unit-testing/index.html', 'Unit'),
 'freertos': ('FreeRTOS Kernel Developer Docs', 'https://www.freertos.org/Documentation/02-Kernel/02-Kernel-features/01-Tasks-and-co-routines/00-Tasks-and-co-routines', 'task'),
 'freertos_queue': ('FreeRTOS: Queues', 'https://www.freertos.org/Documentation/02-Kernel/02-Kernel-features/02-Queues-mutexes-and-semaphores/01-Queues', 'queue'),
 'sx1262': ('Semtech SX1262: página do produto', 'https://www.semtech.com/products/wireless-rf/lora-connect/sx1262', 'SX1262'),
 'lora_basics': ('Semtech: LoRa and LoRaWAN, a technical overview', 'https://lora-developers.semtech.com/documentation/tech-papers-and-guides/lora-and-lorawan/', 'LoRa'),
 'lora_airtime': ('Semtech: LoRa Modem Calculator / time on air', 'https://lora-developers.semtech.com/documentation/tech-papers-and-guides/lora-and-lorawan/', 'LoRa'),
 'lorawan_spec': ('LoRa Alliance: LoRaWAN specification', 'https://lora-alliance.org/about-lorawan/', 'LoRaWAN'),
 'btcore': ('Bluetooth Core Specification', 'https://www.bluetooth.com/specifications/specs/core-specification-5-4/', 'Core'),
 'nimble': ('NimBLE-Arduino (h2zero)', 'https://github.com/h2zero/NimBLE-Arduino', 'NimBLE'),
 'rfc7748': ('RFC 7748: Elliptic Curves for Security (X25519)', 'https://www.rfc-editor.org/rfc/rfc7748.txt', 'X25519'),
 'rfc8439': ('RFC 8439: ChaCha20 and Poly1305 for IETF Protocols', 'https://www.rfc-editor.org/rfc/rfc8439.txt', 'ChaCha20'),
 'xchacha': ('draft-irtf-cfrg-xchacha: XChaCha20-Poly1305', 'https://datatracker.ietf.org/doc/html/draft-irtf-cfrg-xchacha', 'XChaCha20'),
 'rfc7693': ('RFC 7693: BLAKE2', 'https://www.rfc-editor.org/rfc/rfc7693.txt', 'BLAKE2'),
 'rfc9106': ('RFC 9106: Argon2', 'https://www.rfc-editor.org/rfc/rfc9106.txt', 'Argon2'),
 'rfc5869': ('RFC 5869: HKDF', 'https://www.rfc-editor.org/rfc/rfc5869.txt', 'HKDF'),
 'rfc8032': ('RFC 8032: EdDSA (Ed25519)', 'https://www.rfc-editor.org/rfc/rfc8032.txt', 'Ed25519'),
 'monocypher': ('Monocypher manual', 'https://monocypher.org/manual/', 'crypto_'),
 'mqtt311': ('OASIS MQTT Version 3.1.1', 'https://docs.oasis-open.org/mqtt/mqtt/v3.1.1/os/mqtt-v3.1.1-os.html', 'Remaining Length'),
 'mqtt5': ('OASIS MQTT Version 5.0', 'https://docs.oasis-open.org/mqtt/mqtt/v5.0/mqtt-v5.0.html', 'Remaining Length'),
 'emqx': ('EMQX Cloud documentation', 'https://docs.emqx.com/en/cloud/latest/', 'EMQX'),
 'mosquitto': ('Eclipse Mosquitto documentation', 'https://mosquitto.org/documentation/', 'Mosquitto'),
 'rfc8446': ('RFC 8446: TLS 1.3', 'https://www.rfc-editor.org/rfc/rfc8446.txt', 'key_share'),
 'rfc5280': ('RFC 5280: X.509 PKI Certificate and CRL Profile', 'https://www.rfc-editor.org/rfc/rfc5280.txt', 'certification path'),
 'rfc2104': ('RFC 2104: HMAC', 'https://www.rfc-editor.org/rfc/rfc2104.txt', 'HMAC'),
 'docker': ('Docker Docs: Get started', 'https://docs.docker.com/get-started/docker-overview/', 'container'),
 'dockerfile': ('Dockerfile reference', 'https://docs.docker.com/reference/dockerfile/', 'FROM'),
 'compose': ('Docker Compose file reference', 'https://docs.docker.com/reference/compose-file/', 'services'),
 'cgroups': ('Linux kernel: Control Group v2', 'https://docs.kernel.org/admin-guide/cgroup-v2.html', 'cgroup'),
 'cftunnel': ('Cloudflare Tunnel documentation', 'https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/', 'tunnel'),
 'cfquick': ('Cloudflare: Quick Tunnels', 'https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/do-more-with-tunnels/trycloudflare/', 'trycloudflare'),
 'rfc9110': ('RFC 9110: HTTP Semantics', 'https://www.rfc-editor.org/rfc/rfc9110.txt', 'Content-Length'),
 'rfc1035': ('RFC 1035: Domain Names', 'https://www.rfc-editor.org/rfc/rfc1035.txt', 'TTL'),
 'rfc6598': ('RFC 6598: Shared Address Space (CGNAT)', 'https://www.rfc-editor.org/rfc/rfc6598.txt', '100.64.0.0/10'),
 'ipfs': ('IPFS Docs', 'https://docs.ipfs.tech/concepts/content-addressing/', 'CID'),
 'kubo_rpc': ('Kubo RPC API', 'https://docs.ipfs.tech/reference/kubo/rpc/', 'api/v0'),
 'multihash': ('Multihash (Multiformats)', 'https://multiformats.io/multihash/', 'multihash'),
 'kademlia': ('Maymounkov e Mazières: Kademlia (2002)', 'https://pdos.csail.mit.edu/~petar/papers/maymounkov-kademlia-lncs.pdf', 'XOR'),
 'dart': ('Dart language documentation', 'https://dart.dev/language', 'Dart'),
 'dart_async': ('Dart: Asynchronous programming', 'https://dart.dev/libraries/async/async-await', 'async'),
 'flutter': ('Flutter documentation', 'https://docs.flutter.dev/ui/widgets-intro', 'widget'),
 'flutter_perf': ('Flutter performance best practices', 'https://docs.flutter.dev/perf/best-practices', 'frame'),
 'fbp': ('flutter_blue_plus (pub.dev)', 'https://pub.dev/packages/flutter_blue_plus', 'flutter_blue_plus'),
 'firestore': ('Cloud Firestore documentation', 'https://firebase.google.com/docs/firestore/data-model', 'document'),
 'fsrules': ('Firebase: Security Rules', 'https://firebase.google.com/docs/firestore/security/get-started', 'rules'),
 'fbauth': ('Firebase Authentication', 'https://firebase.google.com/docs/auth', 'Authentication'),
 'fbhosting': ('Firebase Hosting', 'https://firebase.google.com/docs/hosting', 'Hosting'),
 'rfc7519': ('RFC 7519: JSON Web Token', 'https://www.rfc-editor.org/rfc/rfc7519.txt', 'JWT'),
 'mdn_js': ('MDN: JavaScript', 'https://developer.mozilla.org/en-US/docs/Web/JavaScript', 'JavaScript'),
 'mdn_svg': ('MDN: SVG', 'https://developer.mozilla.org/en-US/docs/Web/SVG', 'SVG'),
 'mdn_dom': ('MDN: Document Object Model', 'https://developer.mozilla.org/en-US/docs/Web/API/Document_Object_Model', 'DOM'),
 'pyhttp': ('Python: http.server', 'https://docs.python.org/3/library/http.server.html', 'BaseHTTPRequestHandler'),
 # projetos semelhantes
 'meshtastic': ('Meshtastic: documentação', 'https://meshtastic.org/docs/overview/', 'Meshtastic'),
 'reticulum': ('Reticulum Network Stack: manual', 'https://reticulum.network/manual/', 'Reticulum'),
 'meshcore': ('MeshCore (repositório)', 'https://github.com/meshcore-dev/MeshCore', 'MeshCore'),
 'ttn': ('The Things Network: documentação', 'https://www.thethingsnetwork.org/docs/', 'LoRaWAN'),
 'signal': ('Signal: documentação técnica (protocolos)', 'https://signal.org/docs/', 'Double Ratchet'),
 'noise': ('The Noise Protocol Framework', 'https://noiseprotocol.org/noise.html', 'Noise'),
 'supabase': ('Supabase: documentação', 'https://supabase.com/docs', 'Supabase'),
 'pocketbase': ('PocketBase: documentação', 'https://pocketbase.io/docs/', 'PocketBase'),
 'syncthing': ('Syncthing: documentação', 'https://docs.syncthing.net/', 'Syncthing'),
 'tailscale': ('Tailscale: documentação', 'https://tailscale.com/kb', 'Tailscale'),
 'espnow': ('ESP-IDF: ESP-NOW', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/network/esp_now.html', 'ESP-NOW'),
 'podman': ('Podman: documentação', 'https://docs.podman.io/en/latest/', 'Podman'),
 'rn': ('React Native: documentação', 'https://reactnative.dev/docs/getting-started', 'React Native'),
 'rfc7252': ('RFC 7252: CoAP', 'https://www.rfc-editor.org/rfc/rfc7252.txt', 'CoAP'),
 'rfc3629': ('RFC 3629: UTF-8', 'https://www.rfc-editor.org/rfc/rfc3629.txt', 'UTF-8'),
 'ieee754': ('IEEE 754 (resumo na Wikipédia)', 'https://en.wikipedia.org/wiki/IEEE_754', 'binary32'),
 'wiki_lora': ('LoRa (Wikipédia)', 'https://en.wikipedia.org/wiki/LoRa', 'chirp'),
 'wiki_aloha': ('ALOHAnet (Wikipédia)', 'https://en.wikipedia.org/wiki/ALOHAnet', 'throughput'),
 'wiki_birthday': ('Birthday problem (Wikipédia)', 'https://en.wikipedia.org/wiki/Birthday_problem', 'birthday'),
 'wiki_curve25519': ('Curve25519 (Wikipédia)', 'https://en.wikipedia.org/wiki/Curve25519', 'Montgomery'),
 'wiki_rm': ('Rate-monotonic scheduling (Wikipédia)', 'https://en.wikipedia.org/wiki/Rate-monotonic_scheduling', 'utilization'),
 'wiki_friis': ('Friis transmission equation (Wikipédia)', 'https://en.wikipedia.org/wiki/Friis_transmission_equation', 'Friis'),
 'mercurial': ('Mercurial SCM', 'https://www.mercurial-scm.org/', 'Mercurial'),
 'fossil': ('Fossil SCM', 'https://fossil-scm.org/home/doc/trunk/www/index.wiki', 'Fossil'),
 'pijul': ('Pijul: manual', 'https://pijul.org/manual/', 'Pijul'),
 'ocw6002': ('MIT OpenCourseWare 6.002: Circuits and Electronics', 'https://ocw.mit.edu/courses/6-002-circuits-and-electronics-spring-2007/', 'Circuits'),
 'aac': ('All About Circuits: Lessons in Electric Circuits', 'https://www.allaboutcircuits.com/textbook/', 'Circuits'),
 'ngspice': ('ngspice: simulador de circuitos', 'https://ngspice.sourceforge.io/docs.html', 'ngspice'),
 'rpipico': ('Raspberry Pi Pico: documentação', 'https://www.raspberrypi.com/documentation/microcontrollers/pico-series.html', 'Pico'),
 'rak': ('RAKwireless: documentação', 'https://docs.rakwireless.com/', 'RAK'),
 'arduino_cli': ('Arduino CLI', 'https://arduino.github.io/arduino-cli/latest/', 'Arduino CLI'),
 'espidf_build': ('ESP-IDF: Build System', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-guides/build-system.html', 'CMake'),
 'zephyr': ('Zephyr Project documentation', 'https://docs.zephyrproject.org/latest/', 'Zephyr'),
 'cmake': ('CMake documentation', 'https://cmake.org/cmake/help/latest/', 'CMake'),
 'unity': ('Unity (ThrowTheSwitch)', 'https://github.com/ThrowTheSwitch/Unity', 'Unity'),
 'semver': ('Semantic Versioning 2.0.0', 'https://semver.org/', 'Semantic'),
 'espidf_part': ('ESP-IDF: Partition Tables', 'https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-guides/partition-tables.html', 'Partition'),
 'esptool': ('esptool documentation', 'https://docs.espressif.com/projects/esptool/en/latest/', 'esptool'),
 'nats': ('NATS documentation', 'https://docs.nats.io/', 'NATS'),
 'openssl_sclient': ('OpenSSL: s_client', 'https://docs.openssl.org/master/man1/openssl-s_client/', 's_client'),
 'letsencrypt': ("Let's Encrypt documentation", 'https://letsencrypt.org/docs/', 'Encrypt'),
 'mbedtls': ('Mbed TLS documentation', 'https://mbed-tls.readthedocs.io/en/latest/', 'Mbed'),
 'wireguard': ('WireGuard', 'https://www.wireguard.com/', 'WireGuard'),
 'ngrok': ('ngrok documentation', 'https://ngrok.com/docs/', 'ngrok'),
 'rfc4632': ('RFC 4632: CIDR', 'https://www.rfc-editor.org/rfc/rfc4632.txt', 'CIDR'),
 'rfc1918': ('RFC 1918: Address Allocation for Private Internets', 'https://www.rfc-editor.org/rfc/rfc1918.txt', 'Private'),
 'oci': ('OCI Image Format Specification', 'https://github.com/opencontainers/image-spec', 'image'),
 'kubernetes': ('Kubernetes: visão geral', 'https://kubernetes.io/docs/concepts/overview/', 'Kubernetes'),
 'systemd': ('systemd.service', 'https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html', 'Restart'),
 'namespaces': ('Linux man-pages: namespaces(7)', 'https://man7.org/linux/man-pages/man7/namespaces.7.html', 'namespace'),
 'cid_spec': ('CID specification (multiformats)', 'https://github.com/multiformats/cid', 'CID'),
 'wiki_base58': ('Base58 (Wikipédia)', 'https://en.wikipedia.org/wiki/Binary-to-text_encoding', 'Base58'),
 'wiki_merkle': ('Merkle tree (Wikipédia)', 'https://en.wikipedia.org/wiki/Merkle_tree', 'Merkle'),
 'bittorrent': ('BitTorrent BEP 3', 'https://www.bittorrent.org/beps/bep_0003.html', 'BitTorrent'),
 'minio': ('MinIO documentation', 'https://min.io/docs/minio/linux/index.html', 'MinIO'),
 'dart_isolates': ('Dart: Concurrency and isolates', 'https://dart.dev/language/concurrency', 'isolate'),
 'flutter_arch': ('Flutter: architectural overview', 'https://docs.flutter.dev/resources/architectural-overview', 'widget'),
 'kotlin': ('Android: Kotlin', 'https://developer.android.com/kotlin', 'Kotlin'),
 'android_ble': ('Android: Bluetooth Low Energy', 'https://developer.android.com/develop/connectivity/bluetooth/ble/ble-overview', 'GATT'),
 'flutter_test': ('Flutter: testing overview', 'https://docs.flutter.dev/testing/overview', 'test'),
 'fsquota': ('Firestore: quotas e limites', 'https://firebase.google.com/docs/firestore/quotas', 'quota'),
 'fsbilling': ('Firestore: entenda a cobrança', 'https://firebase.google.com/docs/firestore/pricing', 'read'),
 'adminsdk': ('Firebase Admin SDK', 'https://firebase.google.com/docs/admin/setup', 'Admin'),
 'mdn_fetch': ('MDN: Fetch API', 'https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API', 'fetch'),
 'mdn_modules': ('MDN: JavaScript modules', 'https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide/Modules', 'module'),
 'd3': ('D3.js', 'https://d3js.org/', 'D3'),
 'chartjs': ('Chart.js', 'https://www.chartjs.org/docs/latest/', 'Chart'),
 'wiki_ls': ('Simple linear regression (Wikipédia)', 'https://en.wikipedia.org/wiki/Simple_linear_regression', 'slope'),
 'wiki_welford': ('Algorithms for calculating variance (Wikipédia)', 'https://en.wikipedia.org/wiki/Algorithms_for_calculating_variance', 'Welford'),
 'owasp_xss': ('OWASP: Cross Site Scripting', 'https://owasp.org/www-community/attacks/xss/', 'XSS'),

}


def checar(item):
    k, (t, url, termo) = item
    for _ in range(3):
        res = _tenta(k, t, url, termo)
        if not res[2].startswith('HTTP 0') and not res[2].startswith('erro'):
            return res
    return res


def _tenta(k, t, url, termo):
    try:
        r = subprocess.run(['curl', '-sL', '-m', '40', '-A', 'Mozilla/5.0 (X11; Linux x86_64) estudo', '-o', '-', '-w', '\n%{http_code}', url],
                           capture_output=True, timeout=60)
        corpo, _, cod = r.stdout.rpartition(b'\n')
        cod = int(cod or 0)
        if cod != 200:
            return k, 'NÃO_VERIFICADO', f'HTTP {cod}'
        if url.endswith('.pdf'):
            tmp = AQUI / f'.tmp_{k}.pdf'
            tmp.write_bytes(corpo)
            corpo = subprocess.run(['pdftotext', str(tmp), '-'], capture_output=True).stdout
            tmp.unlink()
        if termo.lower().encode() in corpo.lower():
            return k, 'VERIFICADO', f'HTTP 200; termo "{termo}" encontrado'
        return k, 'NÃO_VERIFICADO', f'HTTP 200 mas o termo "{termo}" não apareceu (página dinâmica ou mudou)'
    except Exception as e:  # noqa
        return k, 'NÃO_VERIFICADO', f'erro: {type(e).__name__}'


if __name__ == '__main__':
    with cf.ThreadPoolExecutor(8) as ex:
        res = list(ex.map(checar, F.items()))
    out = {k: {'status': s, 'nota': n} for k, s, n in res}
    (AQUI / 'fontes_status.json').write_text(json.dumps(out, ensure_ascii=False, indent=1))
    ok = sum(1 for v in out.values() if v['status'] == 'VERIFICADO')
    print(f'{ok} de {len(out)} verificadas')
    for k, s, n in res:
        if s != 'VERIFICADO':
            print('  ', k, '->', n)
