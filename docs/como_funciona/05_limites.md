# Limites e cuidados

## O que o sistema garante e o que não garante

| Tema | Situação |
|---|---|
| Entrega individual | confirmada por ACK; se o destino sumiu, a mensagem fica guardada por até 72 h |
| Grupos e feed | sem ACK: quem estiver fora de alcance na hora pode não receber, e não há sincronização de histórico |
| Confidencialidade | só com a chave do destinatário (nível 1). Em claro, qualquer um que ouça o rádio lê |
| Metadados | remetente, destinatário, tamanho e horário aparecem mesmo nas mensagens cifradas |
| Autoria em grupos e feed | o remetente de uma mensagem em claro pode ser falsificado; a moderação por isso usa assinatura |
| Arquivos grandes | precisam de internet na hora de enviar; o destinatário baixa quando tiver |

## Pontos fracos conhecidos

- O **servidor de arquivos** está num notebook por meio de um túnel gratuito. Ele só funciona com o computador ligado, e o endereço muda. Uma máquina na nuvem com IP fixo resolveria.
- O **servidor MQTT** é um plano gratuito, sujeito à continuidade do plano.
- O **bloqueio de usuário** é por ID do app; reinstalar o app dá outro ID.
- A **moderação** perde quem estava sem rádio quando o comando saiu; o painel do moderador tem "Reenviar".
- O **token de envio** ao servidor de arquivos viaja no anúncio MQTT: quem tiver o usuário MQTT de leitura consegue enviar arquivos.
- A senha MQTT do feed é de teste e deve ser trocada.
- **Regulamentação:** o uso de 915–928 MHz com SF10 e BW 500 kHz segue as regras da Anatel conforme a leitura feita no projeto, mas o texto precisa ser conferido (Ato 14.448 e Resolução 680) antes de uso em campo.
- **Não testado:** estação real com sensores (falta a placa), Wi-Fi que cai no meio de uma conversa, alcance em campo e longa duração.

## Como continuar

O arquivo `docs/proximos_passos.md` lista o que falta, em ordem. As melhorias mais valiosas: servidor com endereço fixo, deep sleep configurável e bateria no display, análise de dados e alertas no painel, e sincronização do histórico do feed.
