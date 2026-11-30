# Criptografia

Este capítulo explica o que é criptografia ponta a ponta e como o projeto a faz (nível 1). A especificação detalhada está em `docs/criptografia.md`; aqui entram os conceitos que a sustentam.

## Objetivos e ameaças

A segurança de uma mensagem tem três objetivos:

- **Confidencialidade:** só o destinatário lê.
- **Integridade:** ninguém altera a mensagem sem ser notado.
- **Autenticidade:** o destinatário sabe **quem** escreveu.

Numa rede de rádio qualquer um escuta. Os atacantes que o projeto considera: alguém com um receptor LoRa perto; o dono de um nó intermediário; o dono do servidor MQTT; quem invadir o servidor de arquivos. Todos veem **bytes**; a criptografia ponta a ponta faz esses bytes só terem sentido para o destinatário.

## Os blocos de construção

### Criptografia simétrica e AEAD

Na criptografia **simétrica** a mesma chave cifra e decifra. O projeto usa **XChaCha20-Poly1305**, um esquema **AEAD** (*Authenticated Encryption with Associated Data*): ele cifra o conteúdo (ChaCha20) e calcula um **código de autenticação** (**MAC**, Poly1305, 16 bytes) que cobre o conteúdo cifrado **e** os "dados associados" (AD), que viajam em claro mas não podem ser trocados. Se um único bit mudar, a verificação do MAC falha e a decifragem é recusada.

O **nonce** é um número que não pode se repetir com a mesma chave. O XChaCha20 usa 24 bytes, grande o bastante para ser **sorteado** sem risco de repetição.

### Troca de chaves: X25519

Para cifrar para alguém é preciso uma chave que só os dois conheçam. A criptografia **assimétrica** resolve: cada pessoa tem um par de chaves, uma **pública** (pode ser divulgada) e uma **privada** (nunca sai do aparelho). O **X25519** é um acordo de chaves de Diffie-Hellman sobre uma curva elíptica (Curve25519): quem tem a privada de A e a pública de B calcula **o mesmo segredo** que quem tem a privada de B e a pública de A. Um espião que vê só as públicas não consegue calculá-lo.

### Funções de hash e derivação de chaves: BLAKE2b

Uma **função de hash** transforma qualquer entrada numa saída de tamanho fixo, de forma que é inviável achar duas entradas iguais. O **BLAKE2b** é usado para (1) derivar a chave final misturando os segredos e os identificadores; (2) calcular o ID do usuário a partir da chave pública.

### Derivação a partir de senha: Argon2id

Senhas são fracas; para transformá-las em chave usa-se uma função **deliberadamente lenta e que consome memória**, para encarecer tentativas de adivinhar senhas. O projeto usa **Argon2id**, nos grupos privados (parâmetros modestos, para caber no ESP32: 32 kB de memória e 4 passadas).

## A identidade

- Cada usuário gera um par X25519 e guarda a privada no aparelho.
- O **ID do usuário** são os **4 primeiros bytes do BLAKE2b-256 da chave pública** (little-endian; se der 0, sorteia outro par). O ID deixa de ser escolhido: ele é derivado da chave.
- Para alguém lhe escrever cifrado, precisa da sua chave pública. Ela viaja no **código de contato**: `RL1:<chave pública em hexadecimal, 64 caracteres>[:<nome>]`, que cabe num QR code ou num copiar-e-colar. Os dois lados trocam o código **fora da rede**, de preferência pessoalmente.

## Mensagem individual

{{fig:cripto_individual|Cifragem de uma mensagem individual: o que entra na chave e o que sai}}

```
e, E   = par efêmero, sorteado para esta mensagem
K      = BLAKE2b-256("RedeLoRa-n1-msg" ‖ X25519(e, R) ‖ X25519(s, R) ‖ E ‖ S ‖ R)
AD     = remetente(4) ‖ destino(4) ‖ flags(1)
saída  = E(32) ‖ XChaCha20-Poly1305(K, nonce = 0, AD, conteúdo)   → cifrado ‖ mac(16)
```

`s, S` são as chaves do remetente e `R` é a chave pública do destinatário. O símbolo ‖ é concatenação.

| Propriedade | Como |
|---|---|
| Só o destinatário lê | `X25519(e, R)` só é calculável com a chave **privada** de R |
| O destinatário sabe quem escreveu | `X25519(s, R)` entra na chave: só quem tem a privada de S (ou a de R) gera um MAC válido |
| O cabeçalho não pode ser trocado | remetente, destino e flags entram como dados autenticados (AD) |
| Vazar a chave de S não abre o que S já enviou | a chave depende da efêmera `e`, descartada |
| A mesma mensagem nunca sai igual | efêmera nova a cada envio (por isso o nonce pode ser fixo) |

O **custo** é de 48 bytes por mensagem (32 da chave efêmera + 16 do MAC). Num pacote só (114 bytes) cabem então **66 bytes** de conteúdo já comprimido; acima disso a mensagem vai em blocos como qualquer outra.

Quem recebe precisa da chave pública **do remetente** para abrir (é isso que o autentica). Sem ela, a biblioteca entrega a mensagem como `ilegivel` e **a confirma ao nó** (tentar de novo não adiantaria).

## Grupo privado

```
sal    = BLAKE2b-128("RedeLoRa-grupo:" ‖ nome)
Kg     = Argon2id(senha, sal, memória 32 kB, 4 passadas, 1 via) → 32 bytes
ID     = 4 primeiros bytes de BLAKE2b-256("RedeLoRa-grupo-id" ‖ Kg)   (0 vira 1)
saída  = nonce(24, sorteado) ‖ XChaCha20-Poly1305(Kg, nonce, AD, conteúdo)
```

Quem sabe o **nome e a senha** chega à mesma chave e ao mesmo ID de grupo: não há servidor nem troca de chaves. O custo é de 40 bytes por mensagem. Um **grupo público** é só um ID combinado, sem senha: nível 0.

## Ordem das operações

No envio: **comprimir** (se ajudar), **cifrar**, **dividir em blocos**. No recebimento, o inverso. Comprime-se antes de cifrar porque dados cifrados parecem aleatórios e **não comprimem**. O bit "comprimido" fica no byte de controle e é protegido pelo AD.

## O que o nível 1 não protege

- **Metadados:** os IDs de remetente e destino, o tamanho e o horário ficam visíveis (os nós precisam deles para entregar).
- **Autoria dentro do grupo privado:** qualquer membro (quem tem a senha) pode escrever em nome de outro.
- **Senha fraca de grupo:** quem capturar uma mensagem pode tentar senhas; o Argon2id encarece, mas os parâmetros são modestos.
- **ID de 4 bytes:** o ID **identifica**, não **autentica**. A garantia vem da chave pública inteira guardada nos contatos; confira o código de contato por um canal confiável.
- **Chave privada roubada do aparelho:** permite ler o que o usuário recebeu e ainda receberá.
- **Repetição:** quem gravou uma mensagem cifrada pode reenviá-la; a rede a descarta pelo `msg_id` enquanto o registro existir (7 dias).

!!! aviso "Aviso: sem criptografia, o ID pode ser forjado"
    No nível 0 qualquer um pode escrever com o ID de outro. Uma estação que aceita comandos (`led on`) **não deve** aceitá-los em claro. Com `exigirCriptografia(true)` a biblioteca descarta o que chegar sem cifra (um impostor com o ID da central não consegue comandar a estação; há teste para isso).

## Implementação e verificação

| | C++ (nós e ESP32) | Dart (aplicativo, receptor) |
|---|---|---|
| Biblioteca | Monocypher 4.0.2 (domínio público, no repositório) | pacote `cryptography` |
| Sorteio | `esp_random()` | `Random.secure()` |

O firmware **do nó** não faz nada de criptografia: para ele é só uma mensagem com o bit "nível" ligado. Tudo ocorre no dispositivo do usuário.

A garantia de que as duas implementações são iguais vem dos **vetores de teste**: `test_vectors/cripto.json` é gerado com a **libsodium** (via PyNaCl), uma terceira implementação independente (`tools/gerar_vetores_cripto.py`). O C++ e o Dart têm de produzir **exatamente os mesmos bytes**, inclusive a chave do Argon2id. Os testes também conferem que nada abre com destinatário errado, remetente errado, cabeçalho trocado, qualquer bit alterado ou senha errada.

### Guardar a chave privada

No aplicativo, a chave privada fica no arquivo de dados, **sem senha**. É uma limitação conhecida: quem acessar o arquivo do aplicativo a lê. Proteger com o cofre do sistema (Keystore do Android) é uma melhoria possível.

!!! exercicio "Exercício 6.1"
    Alice envia uma mensagem a Bob. Um espião grava o pacote. Mais tarde, a chave privada de Alice vaza. O espião consegue ler a mensagem? Justifique com a fórmula de K.

!!! exercicio "Exercício 6.2"
    Por que se comprime antes de cifrar, e não o contrário?

!!! exercicio "Exercício 6.3"
    Quantos bytes de texto comprimido cabem num único pacote IDI 0 com criptografia individual? E com a de grupo privado?

!!! exercicio "Exercício 6.4"
    Um atacante troca, num pacote cifrado em trânsito, o campo `destino` por outro ID. O que acontece na decifragem e por quê?
