#!/usr/bin/env bash
# Monta a pasta de entrega na estrutura da apostila e o .zip:
#   entrega/Rede LoRa/{Diagrama Elétrico, Listagem dos Programas, Membros do Grupo,
#                      Metodologia Ágil (SCRUM), Relatório, Vídeo&Fotos}
#   ~/Downloads/Rede_LoRa_entrega.zip
#
# Precisa de: python3, node (docx em fontes/ferramentas: npm install), graphviz (dot),
# rsvg-convert, libreoffice (soffice) e chromium. Uso:  ./montar_entrega.sh
set -euo pipefail
cd "$(dirname "$0")"
F=fontes
S=saida
D="Rede LoRa"
mkdir -p "$S"

echo "== figuras"
(cd $F/fluxogramas && for f in *.dot; do dot -Tsvg "$f" -o "${f%.dot}.svg"; dot -Tpng -Gdpi=150 "$f" -o "${f%.dot}.png"; done)
(cd $F/diagramas && python3 diagramas_eletricos.py >/dev/null && for f in *.svg; do rsvg-convert -z 1.6 "$f" -o "${f%.svg}.png"; done)
(cd $F/scrum && python3 burndown.py >/dev/null && rsvg-convert -z 1.6 burndown.svg -o burndown.png)

echo "== documentos (.docx e .pdf)"
[ -d $F/ferramentas/node_modules/docx ] || (cd $F/ferramentas && npm install --no-audit --no-fund docx@9 >/dev/null)
for doc in relatorio:Relatorio_Final scrum:Metodologia_Agil_Scrum membros:Membros_do_Grupo roteiro_video:Roteiro_do_Video comparacao_lorawan:Comparacao_LoRaWAN; do
  md=${doc%%:*}; nome=${doc##*:}
  node $F/ferramentas/md_para_docx.js "$F/$md.md" "$S/$nome.docx" >/dev/null
  zip -d "$S/$nome.docx" '*/' >/dev/null 2>&1 || true
  (cd $S && soffice --headless --convert-to pdf "$nome.docx" >/dev/null 2>&1)
done

echo "== listagem dos programas"
python3 $F/listagem.py $S/listagem.html
chromium --headless --disable-gpu --no-sandbox --user-data-dir="$S/.chromium" --timeout=60000 --no-pdf-header-footer \
  --print-to-pdf="$S/Listagem_dos_Programas.pdf" "file://$PWD/$S/listagem.html" >/dev/null 2>&1
rm -rf "$S/.chromium"
# código-fonte (só arquivos versionados no git: .env e chaves ficam de fora pelo .gitignore)
(cd .. && git archive --format=zip -o "entrega/$S/codigo_fonte.zip" HEAD \
  firmware_no firmware_no_esp32 arduino estacao_display servidor/receptor servidor/ipfs servidor/anunciador \
  servidor/aws servidor/mqtt site flutter/estacao_app flutter/rede_lora/lib flutter/rede_lora/pubspec.yaml \
  flutter/rede_lora_v2/lib flutter/rede_lora_v2/pubspec.yaml docs/especificacao_protocolo.md docs/criptografia.md \
  docs/configuracao.md docs/testes.md README.md 2>/dev/null || git archive --format=zip -o "entrega/$S/codigo_fonte.zip" HEAD \
  firmware_no firmware_no_esp32 arduino estacao_display servidor site flutter/estacao_app)

echo "== pasta '$D'"
rm -rf "$D"
mkdir -p "$D/Diagrama Elétrico" "$D/Listagem dos Programas" "$D/Membros do Grupo" "$D/Metodologia Ágil (SCRUM)" "$D/Relatório/Fluxogramas" "$D/Vídeo&Fotos"
cp $F/diagramas/*.svg $F/diagramas/*.png "$D/Diagrama Elétrico/"
cp ../docs/pinagem.pdf "$D/Diagrama Elétrico/Pinagem_e_Hardware.pdf"
mkdir -p "$D/Documentação Técnica" && cp ../docs/pdf/*.pdf "$D/Documentação Técnica/"
cp $S/Listagem_dos_Programas.pdf $S/codigo_fonte.zip "$D/Listagem dos Programas/"
[ -f ~/Downloads/estacao-lora.apk ] && cp ~/Downloads/estacao-lora.apk "$D/Listagem dos Programas/App_Estacao_LoRa.apk"
cp $S/Membros_do_Grupo.docx $S/Membros_do_Grupo.pdf "$D/Membros do Grupo/"
cp $S/Metodologia_Agil_Scrum.docx $S/Metodologia_Agil_Scrum.pdf $F/scrum/burndown.png "$D/Metodologia Ágil (SCRUM)/"
cp $S/Relatorio_Final.docx $S/Relatorio_Final.pdf $S/Comparacao_LoRaWAN.docx $S/Comparacao_LoRaWAN.pdf "$D/Relatório/"
cp $F/fluxogramas/*.png $F/fluxogramas/*.svg "$D/Relatório/Fluxogramas/"
cp $S/Roteiro_do_Video.docx $S/Roteiro_do_Video.pdf "$D/Vídeo&Fotos/"
cat > "$D/Vídeo&Fotos/LEIA-ME.txt" <<'EOF'
Video_Rede_LoRa.mp4 - vídeo de apresentação (3 min 55 s).
01 a 06 - nó Heltec WiFi LoRa 32 V3 com antena, bateria e módulo de cartão SD (fotos de 14/12/2026).
07 e 08 - estação de monitoramento antes e depois do comando "display 7" (quadros do vídeo).
09 - aplicativo da estação; 10 a 12 - aplicativo de mensagens com o feed (capturas de tela).
Roteiro_do_Video - roteiro usado na gravação.
EOF
cp $F/fotos/* "$D/Vídeo&Fotos/" 2>/dev/null || true
[ -f ~/Downloads/Video_Rede_LoRa.mp4 ] && cp ~/Downloads/Video_Rede_LoRa.mp4 "$D/Vídeo&Fotos/Video_Rede_LoRa.mp4"

echo "== zip"
rm -f ~/Downloads/Rede_LoRa_entrega.zip
zip -qr ~/Downloads/Rede_LoRa_entrega.zip "$D"
du -sh "$D" ~/Downloads/Rede_LoRa_entrega.zip
