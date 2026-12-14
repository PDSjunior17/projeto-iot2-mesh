# App da estação (`flutter/estacao_app`)

Aplicativo Android que mostra as leituras das estações de monitoramento e manda comandos a elas. Usa **a mesma conta, o mesmo banco e as mesmas regras** do site https://rede-lora.web.app.

```
estação ──BLE──▶ nó ══LoRa/MQTT══▶ receptor (AWS) ──▶ Firestore ◀──▶ este app
```

APK pronto: `App_Estacao_LoRa.apk`, na release **Entrega final** do GitHub.

## Telas

- **Entrar:** e-mail e senha de uma conta do Firebase Authentication **autorizada** (documento `/admins/<uid>`; ver `docs/roteiro_firebase.md`). A sessão fica guardada no aparelho.
- **Estações:** lista com a última leitura e o horário de cada uma.
- **Painel da estação:**
  - última leitura com nome e unidade de cada variável: `cont` (cliques no botão), `luz` (%), `disp` (número no display), `T` (°C), `U` (%), `bat` (%); as outras aparecem pelo nome;
  - **análise do período** (1 h, 6 h, 24 h ou 7 dias): mínimo, máximo, média e tendência de cada variável;
  - **comandos:** número no display (0 a 9), zerar cliques (com confirmação), ler agora, LED ligar/desligar e status. Cada comando mostra o andamento (`pendente → enviado → entregue → respondido`) e a resposta da estação. Em geral chega à estação em 15 a 25 s;
  - últimas leituras.

## Como funciona por dentro

- **Sem o SDK do Firebase:** `lib/firebase_rest.dart` fala com as APIs REST do Firebase Authentication (login e renovação do token) e do Firestore (leituras e gravação em `comandos`). O app fica pequeno e não precisa do `google-services.json`.
- `ConfigFirebase` (`apiKey`, `projeto`, `banco`) identifica o projeto. A `apiKey` não é segredo; quem protege os dados são as regras do Firestore.
- `lib/analise.dart`: estatísticas do período (mínimo, máximo, média, tendência), testadas sem rede.
- O app só **grava** na coleção `comandos`, o que as regras permitem a contas autorizadas. Quem executa é o receptor, que lê a fila a cada 15 s e manda o comando pela rede LoRa.

## Compilar e testar

```bash
cd flutter/estacao_app
flutter pub get
flutter test                        # análise e conversão de dados (o teste de integração é pulado)
flutter build apk --release         # build/app/outputs/flutter-apk/app-release.apk
```

Teste de integração contra o Firebase real (login, estações, leituras, análise e comando):

```bash
ESTACAO_EMAIL=<conta autorizada> ESTACAO_SENHA=<senha> flutter test test/integracao_test.dart
```

Para usar outro projeto Firebase, troque os valores de `ConfigFirebase` em `lib/firebase_rest.dart` (passo 7 do roteiro do Firebase).
