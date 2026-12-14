#!/usr/bin/env python3
"""Gera a caixa do nó LoRa (Heltec WiFi LoRa 32 V3 + bateria LiPo 603450) em STL.

  python3 caixa_no.py            # cria base.stl, tampa.stl e gabarito_encaixe.stl nesta pasta
Dependências: pip install trimesh manifold3d numpy

Todas as medidas estão em milímetros e nos PARÂMETROS abaixo: se a peça impressa
não encaixar, mude o número, rode de novo e imprima outra vez. As medidas da placa
vêm do datasheet da Heltec (docs/datasheets/Heltec_WiFi_LoRa_32_V3.2_datasheet.pdf, página 14):
placa 50,2 x 25,5 mm, janela visível do display 27,28 x 18,56 mm. A posição da
janela, do USB-C e da antena foi lida do desenho do datasheet e NÃO foi conferida
com uma placa de verdade: imprima primeiro o gabarito_encaixe.stl.

Bateria conferida pela foto da peça comprada (2026-12-13): "Li-Po 3.7V 1000mAh", corpo de
cerca de 34 x 50 mm, fios saindo pelo lado curto (formato 603450). A espessura não aparece na
foto: meça com régua ou paquímetro e ajuste BAT_Z se não for 6 mm.

Orientação (visto de cima): USB-C na esquerda (x = 0), antena na direita, display
para cima. A bateria fica embaixo da placa. Eixos: x = comprimento, y = largura, z = altura.
"""
import sys
from pathlib import Path

import numpy as np
import trimesh

# ------------------------------------------------------------- PARÂMETROS ----
# Placa (datasheet Heltec V3)
PLACA_X, PLACA_Y, PLACA_ESP = 50.2, 25.5, 1.6      # comprimento, largura, espessura do PCB
ABAIXO_PLACA = 5.0      # folga para os componentes do verso e as pontas de solda
ACIMA_PLACA = 3.6       # folga acima do PCB (datasheet: espessura total 10,2 mm)
JANELA_X, JANELA_Y = 26.5, 15.5    # abertura da tampa (a parte visível do display é 27,28 x 18,56)
JANELA_CENTRO_X = 31.4  # distância da borda do USB-C ao centro do display (lida do desenho)

# Bateria Li-Po 603450 (6 x 34 x 50 mm), 3,7 V 1000 mAh
BAT_X, BAT_Y, BAT_Z = 50.0, 34.0, 6.0
BAT_CABO_X = 4.0        # espaço no comprimento para os fios que saem do lado curto da bateria
BAT_TOLERANCIA = 1.0    # o corpo real varia ~±0,5 mm (fita do circuito de proteção)
BAT_FOLGA_Z = 1.0       # espaço para a bateria inchar um pouco e para a fita dupla-face

# Caixa
FOLGA = 0.6             # folga total ao redor da placa/bateria (0,3 de cada lado)
PAREDE = 2.0
PISO = 1.6
TAMPA_ESP = 1.6
BORDA_APOIO = 0.7       # quanto a prateleira entra por baixo do PCB (as pontas dos pinos ficam fora)
PRATELEIRA_ESP = 1.5
LABIO_ALT, LABIO_ESP, LABIO_FOLGA = 2.0, 1.2, 0.25   # encaixe da tampa
USB_LARG, USB_ALT = 11.0, 8.0       # abertura do cabo USB-C (parede esquerda)
ANTENA_D = 6.8          # furo para conector SMA de painel (parede direita)
CABO_LARG, CABO_COMP = 4.0, 10.0    # passagem do cabo da bateria na prateleira

# ------------------------------------------------------------ derivados -----
INT_X = max(PLACA_X, BAT_X + BAT_TOLERANCIA + BAT_CABO_X) + FOLGA   # interior da caixa
INT_Y = max(BAT_Y + BAT_TOLERANCIA, PLACA_Y) + FOLGA + 0.6
Z_BAT = BAT_Z + BAT_FOLGA_Z
Z_PLACA = Z_BAT + 1.0 + ABAIXO_PLACA           # face de baixo do PCB (topo da prateleira)
INT_Z = Z_PLACA + PLACA_ESP + ACIMA_PLACA
EXT_X, EXT_Y = INT_X + 2 * PAREDE, INT_Y + 2 * PAREDE
ALT_BASE = PISO + INT_Z
PLACA_X0 = PAREDE + FOLGA / 2                  # a placa fica encostada na parede do USB-C


def caixa(x0, y0, z0, x1, y1, z1):
    m = trimesh.creation.box(extents=[x1 - x0, y1 - y0, z1 - z0])
    m.apply_translation([(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2])
    return m


def cilindro_x(x0, x1, y, z, d):
    c = trimesh.creation.cylinder(radius=d / 2, height=x1 - x0, sections=48)
    c.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0]))
    c.apply_translation([(x0 + x1) / 2, y, z])
    return c


def uniao(*p):
    return trimesh.boolean.union(list(p), engine="manifold")


def diferenca(a, *b):
    return trimesh.boolean.difference([a, *b], engine="manifold")


def base():
    corpo = caixa(0, 0, 0, EXT_X, EXT_Y, ALT_BASE)
    cavidade = caixa(PAREDE, PAREDE, PISO, EXT_X - PAREDE, EXT_Y - PAREDE, ALT_BASE + 1)
    peca = diferenca(corpo, cavidade)

    # prateleiras onde o PCB se apoia (nas duas bordas compridas)
    z_top = PISO + Z_PLACA
    larg = (INT_Y - PLACA_Y) / 2 + BORDA_APOIO
    pr_a = caixa(PAREDE, PAREDE, z_top - PRATELEIRA_ESP, EXT_X - PAREDE, PAREDE + larg, z_top)
    pr_b = caixa(PAREDE, EXT_Y - PAREDE - larg, z_top - PRATELEIRA_ESP, EXT_X - PAREDE, EXT_Y - PAREDE, z_top)
    # passagem do cabo da bateria: dois recortes na prateleira de baixo (perto de cada ponta)
    for xi in (PAREDE + 2, EXT_X - PAREDE - 2 - CABO_COMP):
        pr_a = diferenca(pr_a, caixa(xi, 0, z_top - 3, xi + CABO_COMP, PAREDE + CABO_LARG, z_top + 1))
    # batentes no fim das prateleiras: a placa não escorrega para longe do USB-C
    x_bat = PLACA_X0 + PLACA_X + 0.3
    bat_a = caixa(x_bat, PAREDE, z_top, EXT_X - PAREDE, PAREDE + larg, z_top + PLACA_ESP)
    bat_b = caixa(x_bat, EXT_Y - PAREDE - larg, z_top, EXT_X - PAREDE, EXT_Y - PAREDE, z_top + PLACA_ESP)
    peca = uniao(peca, pr_a, pr_b, bat_a, bat_b)

    # abertura do USB-C (parede esquerda) e furo da antena (parede direita)
    yc = EXT_Y / 2
    peca = diferenca(
        peca,
        caixa(-1, yc - USB_LARG / 2, z_top - 0.5, PAREDE + 1, yc + USB_LARG / 2, z_top - 0.5 + USB_ALT),
        cilindro_x(EXT_X - PAREDE - 1, EXT_X + 1, yc, z_top + 0.8, ANTENA_D),
    )
    return peca


def tampa():
    placa = caixa(0, 0, 0, EXT_X, EXT_Y, TAMPA_ESP)
    # lábio que entra na caixa
    lx0, ly0 = PAREDE + LABIO_FOLGA, PAREDE + LABIO_FOLGA
    lx1, ly1 = EXT_X - PAREDE - LABIO_FOLGA, EXT_Y - PAREDE - LABIO_FOLGA
    anel = diferenca(
        caixa(lx0, ly0, TAMPA_ESP - 0.01, lx1, ly1, TAMPA_ESP + LABIO_ALT),
        caixa(lx0 + LABIO_ESP, ly0 + LABIO_ESP, TAMPA_ESP - 1, lx1 - LABIO_ESP, ly1 - LABIO_ESP, TAMPA_ESP + LABIO_ALT + 1),
    )
    peca = uniao(placa, anel)
    cx = PLACA_X0 + JANELA_CENTRO_X
    cy = EXT_Y / 2
    return diferenca(peca, caixa(cx - JANELA_X / 2, cy - JANELA_Y / 2, -1, cx + JANELA_X / 2, cy + JANELA_Y / 2, TAMPA_ESP + 1))


def gabarito():
    """Peça fina de 8 minutos de impressão: confira se a placa, o USB-C e a bateria cabem."""
    h = 5.0
    corpo = caixa(0, 0, 0, EXT_X, EXT_Y, h)
    return diferenca(
        corpo,
        caixa(PAREDE, PAREDE, 1.2, EXT_X - PAREDE, EXT_Y - PAREDE, h + 1),
    )


def salvar(malha, nome):
    malha.apply_translation(-malha.bounds[0] * np.array([0, 0, 1]))
    malha.export(Path(__file__).with_name(nome))
    ex = malha.extents
    print(f"{nome:24s} {ex[0]:.1f} x {ex[1]:.1f} x {ex[2]:.1f} mm   volume {malha.volume / 1000:.1f} cm3   "
          f"{'estanque' if malha.is_watertight else 'ATENÇÃO: malha aberta'}")


if __name__ == "__main__":
    print(f"interior {INT_X:.1f} x {INT_Y:.1f} x {INT_Z:.1f} mm; externo {EXT_X:.1f} x {EXT_Y:.1f} x {ALT_BASE + TAMPA_ESP:.1f} mm")
    salvar(base(), "base.stl")
    salvar(tampa(), "tampa.stl")
    salvar(gabarito(), "gabarito_encaixe.stl")
