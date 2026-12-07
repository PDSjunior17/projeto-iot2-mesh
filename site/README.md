# Painel Web RedeLoRa

Aplicação estática em JavaScript (ES modules, sem etapa de compilação) para
monitoramento das estações gravadas no Firestore pelo receptor
(`servidor/receptor`). Publicada em https://rede-lora.web.app.
Documentação completa: `docs/estacao_monitoramento.md`, seções 3 a 5.

## Recursos
- Login por Firebase Authentication (E-mail/Senha); leitura só para quem tem `/admins/{uid}`.
- Lista de estações com estado: ativa, sem sinal (mais de 30 min) ou em alerta.
- Leituras em tempo real (`onSnapshot`) filtradas por período no próprio Firestore: 6 h, 24 h, 7 e 30 dias (até 1500 por estação).
- Gráficos SVG com eixo de tempo real, linha quebrada quando a estação fica calada, mira e dica (mouse, toque e teclado: ← → Home End Esc). Em "Todas as estações", uma linha por estação.
- **Configurar estação:** nome amigável e limites mínimo/máximo por variável. Fora do limite, o alerta aparece no topo e a faixa tracejada no gráfico.
- **Comandos:** no mesmo diálogo, Status, Ler agora, LED e intervalo. O site cria o pedido em `comandos` e o receptor envia pela rede; o estado (na fila, enviado, entregue, respondido, erro) e a resposta aparecem na hora.
- **Hora da medição:** usa `medidoEm` se existir; senão `recebidoEm − _idade` (segundos) quando a leitura trouxer `_idade`. Chaves com `_` não viram gráfico.
- Modo demonstração em `?demo`, sem login e sem gravações. Layout para celular e tema claro/escuro.

## Arquivos
| Arquivo | Papel |
|---|---|
| `public/config.js` | app web do Firebase (projeto `rede-lora`) e ID do banco (`default`) |
| `public/dados.js` | Firebase: login, estações, leituras, gravação de nome/limites |
| `public/app.js` | telas, `VARIAVEIS` (nome, unidade, cor), alertas, configuração |
| `public/grafico.js` | gráfico de linha em SVG, sem biblioteca |
| `public/index.html`, `public/estilo.css` | página e estilos |
| `firestore.rules` | leitura para administradores; o site só pode mudar `nome` e `limites` e criar comandos pendentes |

## Teste local
```bash
cd site/public
python3 -m http.server 8765
# http://localhost:8765/?demo   (dados inventados, sem login)
# http://localhost:8765/        (login real no projeto rede-lora)
```

## Publicar
Com o seu login do Firebase (conta com acesso ao projeto `rede-lora`):
```bash
cd site
npx firebase-tools login
npx firebase-tools@15.36.0 deploy --only hosting,firestore:rules --project rede-lora
```
Publique as **regras junto**: sem elas, o botão "Salvar" da configuração dá
"sem permissão". Com a chave de serviço do receptor, as regras saem por
`cd ../servidor/receptor && dart run tool/publicar_regras.dart`.

Autorizar uma conta a ver o painel: `cd servidor/receptor && dart run tool/autorizar.dart <uid>`.

## Modelo esperado no Firestore
- `estacoes/{ID}`: `vistoEm`, `ultima{…}`, `ultimaEm`, `ultimaMensagem`, `nome` (site), `limites` (site).
- `estacoes/{ID}/leituras/{msgId}`: `recebidoEm` (Timestamp), `texto`, `cifrada`, `valores{…}`, `medidoEm` (opcional, futuro).
- `comandos/{id}`: `estacao`, `texto`, `estado` e, gravados pelo receptor, `msgId`, `enviadoEm`, `entregueEm`, `resposta`, `respondidoEm`.
- `admins/{uid}`: autorização.

O receptor deve gravar o resumo `estacoes/{ID}` com *merge*, para não apagar `nome` e `limites`.
