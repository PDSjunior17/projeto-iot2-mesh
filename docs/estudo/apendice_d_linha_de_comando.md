# Linha de comando em Linux

Os comandos assumem uma distribuição Linux com bash ou zsh. Em caso de dúvida sobre um comando, use `man <comando>` ou `<comando> --help`.

## Navegação e arquivos

```bash
pwd                  # onde estou
ls -la               # lista com detalhes e arquivos ocultos
cd pasta ; cd .. ; cd ~     # entra, sobe, vai para a pasta pessoal
mkdir -p a/b ; cp -r origem destino ; mv a b ; rm arquivo ; rm -r pasta
cat arq ; less arq ; head -n 20 arq ; tail -f log     # ver arquivos e acompanhar um log
grep -rn "texto" pasta      # procurar texto
find . -name "*.md"         # procurar arquivos
```

O sinal `>` redireciona a saída para um arquivo (`echo oi > a.txt`); `>>` acrescenta; `|` liga a saída de um comando à entrada de outro.

## Permissões

```bash
ls -l                       # rwx para dono, grupo e outros
chmod +x script.sh          # torna executável
chmod 600 chave             # só o dono lê e grava
sudo comando                # executa como administrador (use com cuidado)
```

## Porta serial e placas

```bash
ls /dev/ttyUSB* /dev/ttyACM*       # portas das placas
groups                              # grupos do usuário
```

Para usar a porta sem `sudo`, o usuário precisa estar no grupo que a controla (em muitas distribuições `dialout`; em algumas, `uucp`): `sudo usermod -aG <grupo> $USER` e reabrir a sessão. Abrir a porta serial pode **reiniciar** a placa (a linha DTR). Use `pio device monitor` ou `screen /dev/ttyUSB0 115200` (sair: Ctrl+A, depois K).

## Rede

```bash
ping -c 4 exemplo.com
curl -v https://exemplo.com/saude                      # requisição com detalhes
curl -X POST -H "Authorization: Bearer $TOKEN" --data-binary @arq https://servidor/arquivos
dig exemplo.com ; getent hosts exemplo.com            # DNS
ss -tlnp                                               # portas em escuta
openssl s_client -connect exemplo.com:443 -servername exemplo.com -showcerts
openssl x509 -in cert.pem -noout -subject -issuer -dates -fingerprint -sha256
```

## Git

```bash
git status ; git add -A ; git commit -m "mensagem" ; git log --oneline --graph
git switch -c ramo ; git switch main ; git merge ramo ; git rebase main
git diff ; git restore arq ; git reflog ; git bisect start
```

## Docker

```bash
docker ps -a ; docker logs -f nome ; docker exec -it nome sh
docker compose up -d --build ; docker compose logs -f ; docker compose down
docker inspect nome ; docker stats --no-stream
```

## Python e ferramentas

```bash
python3 -m venv .venv && . .venv/bin/activate        # ambiente isolado
pip install pacote ; python3 -I script.py
pio run -e placa -t upload ; pio device monitor ; pio test -e native
```

## Boas práticas

- Nunca cole senhas ou tokens em comandos que ficam no histórico; use variáveis de ambiente lidas de arquivos protegidos.
- Teste comandos destrutivos (`rm -r`, `docker system prune`) em uma pasta de teste primeiro.
- Rode software que altera o sistema (Docker, regras de rede, certificados) em uma máquina virtual ou de testes.
