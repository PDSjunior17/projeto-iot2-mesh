# Criptografia ponta a ponta (segurança nível 1)

Com o nível 1, **só o destinatário lê a mensagem**. Os nós, o nó de internet,
o servidor MQTT e quem escuta o rádio veem apenas bytes cifrados. Tudo é
feito no dispositivo do usuário (bibliotecas C++ e Dart); **o firmware do nó
não muda**: para ele é só uma mensagem com o bit "Nível" ligado.

O nível 0 (sem criptografia) continua existindo: é o que sai quando o
remetente não tem a chave do destinatário, e é como funcionam os grupos
públicos.

## Identidade

- Cada usuário gera um par de chaves **X25519** e guarda a privada no aparelho.
- **ID do usuário = 4 primeiros bytes do BLAKE2b-256 da chave pública**
  (little-endian; se der 0, sorteia outro par). O ID deixa de ser escolhido.
- Para alguém me escrever cifrado precisa da minha chave pública. Ela vai no
  **código de contato**, que cabe num QR code ou num copiar-e-colar:

  ```
  RL1:<chave pública em hexadecimal, 64 caracteres>[:<nome>]
  ```

## Mensagem individual

```
e, E   = par efêmero, sorteado para esta mensagem
K      = BLAKE2b-256("RedeLoRa-n1-msg" ‖ X25519(e, R) ‖ X25519(s, R) ‖ E ‖ S ‖ R)
AD     = remetente(4) ‖ destino(4) ‖ flags(1)
saída  = E(32) ‖ XChaCha20-Poly1305(K, nonce = 0, AD, conteúdo)   → cifrado ‖ mac(16)
```
`s, S` = chaves do remetente; `R` = chave pública do destinatário.

| Propriedade | Como |
|---|---|
| Só o destinatário lê | `X25519(e, R)` só é calculável com a chave privada de R |
| O destinatário sabe quem escreveu | `X25519(s, R)` entra na chave: só quem tem a privada de S (ou de R) gera um `mac` válido |
| Cabeçalho não pode ser trocado | remetente, destino e flags entram como dados autenticados (AD) |
| Vazar a chave de S não abre o que S enviou | a chave depende da efêmera `e`, que é descartada |
| Mesma mensagem nunca sai igual | efêmera nova a cada envio (por isso o nonce pode ser fixo) |

Custo: **48 bytes** por mensagem (efêmera + mac). Num pacote só (114 B) cabem
66 B de conteúdo já comprimido; acima disso a mensagem vai em blocos, como
qualquer outra.

Quem recebe precisa da chave pública **do remetente** para abrir (é o que
autentica o remetente). Sem ela, a biblioteca entrega a mensagem marcada como
`ilegivel` e a confirma ao nó (tentar de novo não adiantaria). Na prática: os
dois lados trocam o código de contato antes de conversar.

## Grupo privado

```
sal    = BLAKE2b-128("RedeLoRa-grupo:" ‖ nome)
Kg     = Argon2id(senha, sal, memória 32 kB, 4 passadas, 1 via) → 32 bytes
ID     = 4 primeiros bytes de BLAKE2b-256("RedeLoRa-grupo-id" ‖ Kg)   (0 vira 1)
saída  = nonce(24, sorteado) ‖ XChaCha20-Poly1305(Kg, nonce, AD, conteúdo)
```

- Quem sabe o **nome e a senha** chega à mesma chave e ao mesmo ID de grupo:
  não há servidor nem troca de chaves.
- Custo: 40 bytes por mensagem.
- O Argon2id é lento de propósito (dificulta testar senhas). Calcula-se uma
  vez ao entrar no grupo e guarda-se a chave.
- **Grupo público** = só um ID combinado entre as pessoas, sem senha: nível 0.

## Ordem das operações

Envio: comprimir (se ajudar) → cifrar → dividir em blocos. Recebimento: o
inverso. A flag Comprimido fica no cabeçalho e é protegida pelo AD.

## O que o nível 1 **não** protege

- **Metadados**: IDs de remetente e destino, tamanho e horário ficam visíveis
  (os nós precisam deles para entregar).
- **Autoria dentro do grupo privado**: qualquer membro (quem tem a senha)
  pode escrever em nome de outro.
- **Senha fraca de grupo**: quem capturar uma mensagem pode tentar senhas; o
  Argon2id encarece, mas os parâmetros são modestos para caber no ESP32.
- **ID de 4 bytes**: o ID identifica, não autentica. A garantia vem da chave
  pública inteira guardada nos contatos — confira o código de contato por um
  canal confiável (pessoalmente, pelo QR).
- **Chave privada roubada do aparelho**: permite ler o que esse usuário
  recebeu e ainda receberá.
- **Repetição**: quem gravou uma mensagem cifrada pode reenviá-la; a rede
  descarta pelo ID da mensagem enquanto o registro existir (7 dias).

## Uso nas bibliotecas

C++ (ESP32):
```cpp
redelora::cripto::ParDeChaves chaves;
redelora::cripto::gerarPar(chaves);              // uma vez; guarde chaves.privada
rede.nucleo().definirIdentidade(chaves);         // o ID passa a ser o da chave
uint8_t pub[32]; std::string nome;
redelora::cripto::lerCodigoDeContato("RL1:...", pub, nome);
uint32_t idDela = rede.nucleo().adicionarContato(pub);
rede.enviarTexto(idDela, "so ela le");           // cifra sozinho
uint32_t g = rede.nucleo().entrarEmGrupoPrivado("familia", "senha");
```

Dart:
```dart
final chaves = await ParDeChaves.gerar();        // guarde chaves.privada
await cliente.definirIdentidade(chaves);
final idDela = await cliente.adicionarContato(lerCodigoDeContato('RL1:...')!.publica);
await cliente.enviarTexto(idDela, 'só ela lê');
await cliente.entrarEmGrupoPrivado(await GrupoPrivado.entrar('familia', 'senha'));
```

`MensagemRecebida.cifrada` diz se veio cifrada; `ilegivel`, se não abriu.
`exigirCriptografia` faz o envio falhar em vez de sair em claro.

## Primitivas e testes

| | C++ | Dart |
|---|---|---|
| Biblioteca | Monocypher 4.0.2 (incluída em `arduino/RedeLoRa/src`, domínio público) | pacote `cryptography` |
| Sorteio | `esp_random()` (com o rádio BLE ligado) | `Random.secure()` |

- `test_vectors/cripto.json` é gerado com a **libsodium** (PyNaCl), uma
  terceira implementação (`tools/gerar_vetores_cripto.py`). C++
  (`firmware_no/test/test_cripto`) e Dart (`test/cripto_test.dart`) têm que
  produzir **exatamente os mesmos bytes**, inclusive a chave do Argon2id.
- Os dois testes também conferem que nada abre com destinatário errado,
  remetente errado, cabeçalho trocado, qualquer bit alterado ou senha errada.
- Simulador (`test_nivel1_*`): ponta a ponta por 3 nós, com os nós guardando
  só bytes cifrados; remetente desconhecido; grupo privado.
- Hardware, 2026-11-14 (`teste_ble.dart`, 2 nós): cifrada curta, cifrada em
  blocos, resposta, remetente sem chave (ilegível) e grupo privado.
