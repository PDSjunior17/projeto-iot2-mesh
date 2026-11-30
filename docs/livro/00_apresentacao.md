# Como usar este guia

Este guia reúne, em um só lugar, o que é preciso saber para **entender**, **montar**, **configurar** e **desenvolver mais** a Rede LoRa de mensagens assíncronas. Ele foi escrito junto com o código do projeto e descreve o que existe no repositório em 2026-11-17, incluindo o que ainda não foi testado.

## Para quem é

Para quem vai continuar o projeto (você, um colega, quem avaliar o trabalho) e conhece programação, mas não necessariamente conhece rádio, Bluetooth Low Energy, criptografia, MQTT, Firebase ou Flutter. Cada tecnologia é explicada a partir do que ela resolve **neste** projeto, com os números reais do código.

## Como o guia está organizado

| Parte | Capítulos | Pergunta que responde |
|---|---|---|
| I. A rede | 1 a 5 | O que é a rede, como o rádio e o protocolo funcionam? |
| II. Segurança e dados | 6 e 7 | Como a mensagem é protegida, comprimida e dividida? |
| III. Software | 8 a 10 | Como o firmware, as bibliotecas, o aplicativo e os testes são feitos? |
| IV. Internet e nuvem | 11 a 14 | Como as redes se ligam pela internet e como os dados chegam ao site? |
| V. Montar e operar | 15 e 16 | Como refazer o projeto do zero e mantê-lo funcionando? |
| VI. Evoluir | 17 | Como acrescentar sensores, regras, energia e novos recursos? |
| Apêndices | A a F | Glossário, comandos, fórmulas, mapa do repositório, respostas dos exercícios, referências |

Os capítulos 14 e 15 são os mesmos documentos do repositório (`docs/estacao_monitoramento.md` e `docs/guia_implantacao.md`), incluídos aqui para que o PDF seja completo.

## Convenções

- **Fato do projeto** (um número, um nome de arquivo, um comando) vem do código e dos testes do repositório. Se o texto e o código divergirem, **vale o código**.
- **Fato geral** (como o LoRa funciona, o que é um certificado) vem de padrões e documentação públicos. As fontes estão no Apêndice F, cada uma marcada como `VERIFICADO` ou `NÃO_VERIFICADO`.
- **Estimativa ou aproximação** é dita como tal.
- Blocos coloridos:

!!! aviso "Aviso"
    Algo que pode dar errado, custar dinheiro ou comprometer a segurança.

!!! dica "Dica"
    Um atalho ou um hábito que evita um problema que já aconteceu neste projeto.

!!! exercicio "Exercício"
    Perguntas para fixar. As respostas estão no Apêndice E; tente antes de ler.

!!! perigo "Perigo"
    Risco de danificar o equipamento. Hardware: tensão, polaridade e antena.

## Limites do material

- O texto pode conter erros. Confira números e comandos nos testes e no código antes de depender deles.
- As referências do Apêndice F **não foram abertas** durante a escrita (sem acesso à rede neste ambiente); confira-as antes de citar em trabalhos.
- A análise legal (Anatel) é uma leitura técnica da norma, não parecer jurídico.
- Valores de planos gratuitos (cotas, preços) mudam: confira na página do serviço no dia.
- Segurança de hardware: faça as ligações elétricas **desligado**, confira 3,3 V com multímetro e nunca transmita sem antena em potência alta.

## Como estudar

Uma sugestão para quem está começando: leia os capítulos 1, 3 e 4 sem pressa, faça os exercícios, depois grave os nós (capítulo 15, etapas 1 a 3) e observe os logs com o capítulo 4 aberto. Cada pacote que aparece no log tem uma explicação no capítulo. Só então passe para criptografia, internet e nuvem.
