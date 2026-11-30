# Gabarito do módulo 5: PlatformIO

!!! gab "Não leia antes de tentar"
    Tente cada item por escrito. Use as dicas do livro antes. Só então compare.

## Derivação guiada

**D1.**
(a) `.data` guarda variáveis globais com valor inicial: ocupa **flash** (os valores iniciais) e **RAM** (a cópia usada em execução). `.bss` guarda globais zeradas: ocupa só RAM e **nada** na flash (o ligador só registra o tamanho).
(b) Erro de ligação: *undefined reference*. A compilação de cada arquivo passa (a declaração basta), mas o ligador não acha a definição.
(c) 1 310 720·10 / 921 600 = **14,2 s** (e 113,8 s a 115 200). O esptool comprime a imagem com zlib e envia menos bytes, então o tempo real costuma ser menor.

**D2.**
(a) Graus de entrada: `main.cpp`, `util.cpp`, `util.h` = 0; `main.o` = 2; `util.o` = 2; `firmware.elf` = 2; `firmware.bin` = 1. Uma ordem: `main.cpp, util.cpp, util.h, main.o, util.o, firmware.elf, firmware.bin`. Outra: `util.h, util.cpp, main.cpp, util.o, main.o, firmware.elf, firmware.bin`.
(b) Se só `util.h` mudou: `main.o`, `util.o`, `firmware.elf` e `firmware.bin` (**4** alvos). Se só `main.cpp`: `main.o`, `firmware.elf`, `firmware.bin` (**3** alvos).
(c) Suponha um ciclo v₁ → v₂ → … → v_k → v₁ e uma ordem em que cada aresta aponta para frente. Então pos(v₁) < pos(v₂) < … < pos(v_k) < pos(v₁), contradição. No algoritmo de Kahn, nenhum nó do ciclo chega a grau 0, porque cada um depende de outro do mesmo ciclo.
(d) A hora de modificação muda com cópias, `checkout` e relógios desajustados e pode acusar mudança sem mudança de conteúdo. O hash do conteúdo só muda se o conteúdo mudar, e permite reaproveitar resultados idênticos (como os objetos do Git).

**D3.**
(a) `^1.4.2` aceita 1.4.2 até 1.x.y mais recente (< 2.0.0). `~1.4.2` aceita ≥ 1.4.2 e < 1.5.0. `1.4.2` aceita só ela mesma.
(b) Sem fixar, uma atualização silenciosa pode mudar o comportamento ou a API e quebrar a compilação ou, pior, o comportamento.
(c) Direta é a que você declara; transitiva é a que a sua dependência traz. Uma mudança em uma transitiva altera o resultado sem você tocar nada; por isso um arquivo de bloqueio ou versões fixas também para elas.

**D4.**
(a)

| Nome | Offset | Tamanho |
|---|---|---|
| nvs | 0x9000 | 0x5000 |
| otadata | 0xE000 | 0x2000 |
| app0 | 0x10000 | 0x300000 |
| app1 | 0x310000 | 0x300000 |
| arquivos | 0x610000 | 0x1F0000 |

(b) 0x9000 + 0x5000 = 0xE000; 0xE000 + 0x2000 = 0x10000; 0x10000 + 0x300000 = 0x310000; 0x310000 + 0x300000 = 0x610000; 0x610000 + 0x1F0000 = **0x800000** ✓. Os aplicativos começam em múltiplos de 0x10000 ✓ e todos os tamanhos são múltiplos de 0x1000 ✓.
(c) 1 232 456 / 3 145 728 = **39,2%**.

## Reflexão (referência)

1. O núcleo só depende de tipos e funções padrão; o custo é desenhar interfaces para o hardware e escrever mais código de ligação.
2. Pode haver várias ordens válidas; mas um sistema de build correto produz o mesmo binário em qualquer ordem válida, porque as dependências garantem os insumos de cada alvo. Se o resultado muda com a ordem, falta uma dependência declarada.
3. Defeitos de temporização (atrasos reais, interrupções), de periféricos (conflito de pinos, barramento SPI mal configurado), de energia e de memória específica da placa.
4. Versões novas podem mudar a API ou o comportamento.
5. A pasta de bibliotecas baixadas é regenerada: sua edição some. Copie para `lib/` e versione.
6. Para atualizar pela rede (OTA) escrevendo na partição inativa e só trocar se a imagem nova estiver íntegra.
7. Artefatos de build são derivados e grandes; o `platformio.ini` é fonte e define o projeto.
8. Muda a seção da placa; o `platformio.ini` isola a plataforma, a placa e as *flags* do código-fonte.

## Problemas

**A1.** Ordens do D2(a). Quando só `util.h` muda, reconstroem-se 4 alvos.

**A2.** 115 200 baud: 1 310 720·10/115 200 = **113,8 s**; 921 600: **14,2 s**; economia de **99,6 s** (fator 8).

**A3.** Tabela do D4(a), todos os alinhamentos conferem.

**A4.** (1) `{00 00 00 00}` → 0. (2) `{78 56 34 12}` → 0x12345678. (3) `{00 00 00 80}` → 0x80000000 (sem extensão de sinal; um erro típico devolveria 0xFFFFFFFF80000000 ou negativo).

**B1.** Interfaces: `Radio` (enviar, receber), `Relogio` (agora), `Armazenamento` (ler e gravar). O protocolo recebe referências a essas interfaces e nada de `digitalWrite`. Nos testes, implementações falsas (*fakes*) controlam o tempo e as perdas.

**B2.** `.gitignore` com `.pio/`. Se já foi commitado, `git rm -r --cached .pio` e, para limpar o histórico, a ferramenta de reescrita de histórico do módulo 1, com cópia de segurança antes. Regra para o futuro: nunca versionar artefatos derivados.

**B3.** Qualquer ordem válida do grafo dado. Para detectar ciclo ao incluir u → v: o ciclo existe se v alcança u; ou rode Kahn de novo: se sobrarem nós, há ciclo.

**C1.** Uma boa resposta fixa a plataforma e todas as bibliotecas por versão exata; atualiza em um ramo próprio, roda os testes `native` e a compilação para a placa antes de mesclar; marca *tags* a cada versão testada em hardware; registra um *changelog*.

**C2.** Os dois lados precisam ficar dentro de ≈ 5,26% do módulo 4; com 5% está no limite. O tempo total muda na mesma proporção: 14,2 s nominal, de **13,5 s** (relógio 5% mais rápido) a **15,0 s** (5% mais lento).

## Quiz

1. Pré-processamento, compilação, ligação, geração da imagem, gravação.
2. Junta objetos e bibliotecas, resolve símbolos e posiciona seções.
3. Calcule graus de entrada; fila com os de grau 0; retire, emita e decremente sucessores; repita.
4. Versões ≥ 1.4.2 e < 2.0.0.
5. Em 0x8000; aplicativos alinhados a 0x10000 (64 KiB).
6. Temporização real, periféricos, pinos, consumo.
7. Bytes·10/baud (8N1).
8. Para reproduzir o mesmo binário no futuro.

**Reconstrução.** O `platformio.ini` deve ter `[env:placa]` com plataforma, placa, framework e versões fixas, e `[env:native]` com `platform = native` e `test_framework = unity`; comando `pio test -e native`.
