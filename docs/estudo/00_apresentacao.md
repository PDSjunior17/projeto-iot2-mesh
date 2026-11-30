# Apresentação: como usar este livro

## Para quem é e o que entrega

O livro parte de quem **sabe lógica de programação** e **nunca estudou hardware**. O objetivo final é você conseguir **refazer sozinho** uma rede de mensagens por rádio LoRa com aplicativo de celular, servidor de arquivos, ponte pela internet e painel de monitoramento, e **expandi-la** (novos sensores, novas análises, novos protocolos).

Cada módulo trata de uma tecnologia. A teoria é **derivada dos primeiros princípios** (da física, da matemática ou da especificação), até o nível em que cada fórmula usada nos exercícios pode ser reconstruída por você. Para o texto principal não ficar pesado, as demonstrações longas e as tabelas de consulta estão nos **apêndices**.

O livro **não reproduz o código do projeto** nem credenciais, endereços ou tokens. Os exercícios usam exemplos genéricos e a documentação oficial pública. Simuladores e projetos são entregues só como **especificação**: o código é seu.

## Os dois arquivos

| Arquivo | Conteúdo |
|---|---|
| `livro_de_estudo_rede_lora.pdf` | enunciados, derivações com lacunas, dicas, projetos, referências |
| `livro_de_estudo_gabarito.pdf` | respostas, raciocínio e como conferir. **Não abra antes de tentar** |

## Estrutura de cada módulo

Todos os módulos seguem a mesma ordem:

1. Objetivos e critério de domínio
2. Pré-requisitos e diagnóstico (5 perguntas)
3. Leituras-fonte
4. Derivação guiada (passos iniciais demonstrados, o resto são lacunas)
5. Perguntas de reflexão (inclui "por que este passo vale?")
6. Exemplo resolvido
7. Problemas: nível A (moderado), B (difícil), C (desafio)
8. Simulador (especificação)
9. Projeto
10. Projetos semelhantes com outras tecnologias ou abordagens
11. Verificação sem consulta (quiz e reconstrução)
12. Registro (taxa de acerto, bloqueios, tempo)
13. Dicas em três níveis
14. Referências

## Modos de atividade

Cada atividade traz uma etiqueta:

- [GUIADO]: instruções explícitas, exemplos e andaimes. Predomina nos primeiros módulos.
- [EXPLORADOR]: só objetivo, restrições e critérios de aceitação. Predomina nos últimos módulos. Traz também marcos, limite de tempo por bloqueio e uma escada de dicas.
- [SEM CONSULTA]: resolvido só com o que você já sabe. Serve para consolidar depois de estudar, nunca para a primeira exposição.

## Como estudar cada módulo

1. Faça o **diagnóstico** (item 2). Se errar, estude a fonte indicada antes de seguir.
2. Leia as fontes (item 3) e acompanhe a derivação (item 4) com papel. Complete as lacunas **por escrito**.
3. Responda as perguntas de reflexão por escrito, antes de ver qualquer resposta.
4. Estude o exemplo resolvido, depois faça os problemas. O nível-base já exige esforço: errar faz parte. A meta de referência é acertar **cerca de 70 a 90%** sem consulta.
5. Trave? Use as dicas em ordem: **nível 1** (conceito), **nível 2** (estratégia), **nível 3** (primeiro passo). Só depois abra o gabarito.
6. Faça o simulador e o projeto no seu computador e na sua bancada.
7. Revise: refaça o quiz (item 11) depois de 1, 3, 7, 14 e 30 dias, se quiser fixar. O livro **não impõe calendário**.
8. Preencha o registro (item 12). Se acertou mais de 90% por nível, aumente a dificuldade; se menos de 60%, volte aos pré-requisitos.

Nos módulos a partir do segundo, parte dos problemas **mistura assuntos de módulos anteriores** (marcados como `intercalado`). Isso é proposital: recordar com contexto diferente fixa mais.

## Etiquetas de confiança

Afirmações importantes carregam uma classificação:

| Etiqueta | Significado |
|---|---|
| **fato** | resultado estabelecido em fonte consolidada |
| **convenção** | escolha de uma especificação ou do projeto (poderia ser outra) |
| **modelo** | aproximação com hipóteses explícitas; vale só dentro delas |
| **opinião** | juízo de engenharia do autor; discuta |
| `SEM_FONTE` | não consegui apontar fonte; confira antes de confiar |

Cada referência tem um status:

- <span class="badge v">VERIFICADO</span>: a URL foi acessada na construção do livro **e** o termo esperado apareceu no conteúdo. Isso mostra que a fonte existe e trata do assunto. **Não** garante que cada afirmação do livro esteja nela.
- <span class="badge nv">NÃO_VERIFICADO</span>: o acesso falhou, o termo não apareceu ou o formato não foi lido. Confira você.

## Segurança

- **Hardware:** use 3,3 V nos pinos da placa (nunca 5 V em pino de dado). Confira polaridade e curto com o **multímetro em continuidade antes de ligar** qualquer montagem. Nunca carregue bateria LiPo sem circuito de carga adequado, nem a perfure, nem a deixe sem supervisão carregando.
- **Radiofrequência:** transmita só nas faixas e potências permitidas no seu país, e **com antena conectada** antes de transmitir. Sem antena, a energia volta ao rádio e pode danificá-lo.
- **Software que altera o sistema** (Docker, regras de rede, certificados): execute em uma **máquina virtual** ou num computador de testes ao seguir os exercícios.
- **Segredos:** nunca coloque senhas, tokens ou chaves em repositório, em print ou em conversa. Se um segredo vazar, troque-o.

## Limites declarados

- O material é uma proposta baseada na literatura de ciência do aprendizado e **não foi testada como conjunto**. O que mostra se funciona é o seu desempenho sem material e sem IA, em tópicos novos, ao longo das semanas.
- O conteúdo foi gerado por um modelo de linguagem e **pode conter erros**, referências erradas e generalizações indevidas. A conferência humana faz parte do método.
- Os gabaritos numéricos foram **recalculados por programa** quando há conta; mesmo assim, resolva você e compare.
- Uso individual. Não redistribua o livro.

## Checklist de verificação humana

- [ ] Abri as referências do módulo e conferi que existem.
- [ ] Conferi na fonte 5 afirmações escolhidas ao acaso.
- [ ] Resolvi 2 problemas e comparei com o gabarito.
- [ ] Rodei os testes de validação do simulador no meu código.
- [ ] Perguntei a mim mesmo se algo importante ficou de fora (compare com o sumário de um livro-texto).
- [ ] As afirmações respeitam o escopo das fontes?

## Mapa de pré-requisitos

```
M1 Git ───────────────────────────────────────────────┐
M2 Eletrônica ─► M4 ESP32-S3 e Heltec V3 ─► M5 PlatformIO
M3 C++ ───────────┘            │                 │
                               ├─► M6 FreeRTOS ◄─┘
                               ├─► M7 LoRa
                               └─► M8 BLE ─► M15 Dart e Flutter
M9 Criptografia ─► M11 TLS ─► M10 MQTT ─► M16 Firebase
M12 Docker ─► M13 Rede e Cloudflare ─► M14 IPFS
M15 Dart e Flutter, M16 Firebase ─► M17 JavaScript e o painel
M1..M17 ─► M18 Projeto integrador
```

Ordem sugerida: 1 a 8, depois 9 a 11, depois 12 a 14, depois 15 a 17 e por fim o projeto integrador. Você pode pular módulos cujo diagnóstico você acerta por inteiro.

## Notação e convenções

- Números em hexadecimal levam `0x` (por exemplo `0xC1`). Bytes entram em ordem de transmissão.
- `LE` = *little-endian* (byte menos significativo primeiro); `BE` = *big-endian*.
- `dB` é razão logarítmica: 10·log₁₀ da razão de potências. `dBm` é dB relativo a 1 mW.
- Intervalos de bits: o bit 0 é o menos significativo.
- Logaritmos: log₂ na base 2, ln na base e, log₁₀ na base 10.
- ‖ é concatenação; ⊕ é XOR; ≪ é deslocamento à esquerda; ≫ é deslocamento à direita; mod é resto; ⌈x⌉ é o teto de x.

## O que você precisa ter

Um computador com Linux (os comandos do livro assumem Linux), uma ou duas placas Heltec WiFi LoRa 32 V3 com antena e cabo USB, um multímetro, um celular Android, uma conta gratuita no Firebase, e vontade de errar e corrigir.

## Referências desta apresentação

- {{ref:wiki_birthday|conceito citado nos módulos 1, 9 e 14}}
