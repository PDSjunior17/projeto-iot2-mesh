# Aplicativos Android (APK)

**Baixe os APKs na [release Entrega final](https://github.com/PDSjunior17/projeto-iot2-mesh/releases/tag/entrega-final)** (junto com o vídeo de apresentação). Eles não ficam mais nesta pasta.

| Arquivo (na release) | Aplicativo | Código-fonte |
|---|---|---|
| `App_Estacao_LoRa.apk` | App da estação: login (mesma conta do site), leituras, análise do período e comandos (`display`, `zerar`, `ler`, LED, `status`) | `flutter/estacao_app/` |
| `App_Mensagens_Rede_LoRa.apk` | App de mensagens da rede LoRa: conecta a um nó por Bluetooth, conversas e grupos com criptografia ponta a ponta, arquivos pelo IPFS | `flutter/rede_lora_v2/` |

Instalação: copie o APK para o celular e abra (permita instalar apps de fontes desconhecidas), ou
`adb install App_Estacao_LoRa.apk`. Android 8 ou mais novo, processador de 64 bits (arm64).
