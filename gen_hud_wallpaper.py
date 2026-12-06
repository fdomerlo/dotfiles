#!/usr/bin/env python3
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

# Resolución del monitor (ajustar según tu pantalla)
WIDTH, HEIGHT = 2560, 1440
OUTPUT = Path.home() / "Imágenes" / "tactical_hud_wallpaper.png"

# Paleta Tactical Cyber-HUD
BG_ABYSS = (7, 16, 23, 255)        # #071017
GRID_MINOR = (16, 36, 48, 255)     # Micro-grilla sutil
GRID_MAJOR = (23, 55, 71, 255)     # Subdivisión mayor
CYAN_DIM = (27, 66, 84, 255)       # #1B4254 - marcas técnicas
CYAN_CORE = (45, 226, 230, 160)    # #2DE2E6 - acentos HUD con transparencia
AMBER_MARK = (255, 158, 44, 150)   # #FF9E2C - detalle mínimo de telemetría

def generate_wallpaper():
    # Lienzo RGBA para poder mezclar opacidades sin empastar
    base = Image.new("RGBA", (WIDTH, HEIGHT), BG_ABYSS)
    overlay = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    # 1. Micro-grilla menor (cada 32px) y mayor (cada 160px)
    minor_step = 32
    major_step = minor_step * 5

    for x in range(0, WIDTH, minor_step):
        color = GRID_MAJOR if x % major_step == 0 else GRID_MINOR
        draw.line([(x, 0), (x, HEIGHT)], fill=color, width=1)

    for y in range(0, HEIGHT, minor_step):
        color = GRID_MAJOR if y % major_step == 0 else GRID_MINOR
        draw.line([(0, y), (WIDTH, y)], fill=color, width=1)

    # 2. Cruces (+) en intersecciones de la grilla mayor
    cross_size = 4
    for x in range(major_step, WIDTH, major_step):
        for y in range(major_step, HEIGHT, major_step):
            draw.line([(x - cross_size, y), (x + cross_size, y)], fill=CYAN_DIM, width=1)
            draw.line([(x, y - cross_size), (x, y + cross_size)], fill=CYAN_DIM, width=1)

    # 3. Marco perimetral táctico (deja margen para Waybar arriba)
    m_top, m_bottom, m_side = 56, 36, 36
    bracket_len = 28

    # Esquinas estilo visor (L-brackets)
    corners = [
        # Superior izquierda
        ([(m_side, m_top + bracket_len), (m_side, m_top), (m_side + bracket_len, m_top)]),
        # Superior derecha
        ([(WIDTH - m_side - bracket_len, m_top), (WIDTH - m_side, m_top), (WIDTH - m_side, m_top + bracket_len)]),
        # Inferior izquierda
        ([(m_side, HEIGHT - m_bottom - bracket_len), (m_side, HEIGHT - m_bottom), (m_side + bracket_len, HEIGHT - m_bottom)]),
        # Inferior derecha
        ([(WIDTH - m_side - bracket_len, HEIGHT - m_bottom), (WIDTH - m_side, HEIGHT - m_bottom), (WIDTH - m_side, HEIGHT - m_bottom - bracket_len)]),
    ]
    for pts in corners:
        draw.line(pts, fill=CYAN_CORE, width=2)

    # 4. Ejes centrales y retícula de centro sutil (como en Trinity)
    cx, cy = WIDTH // 2, HEIGHT // 2
    # Marcas de regla en los bordes izquierdo y derecho
    for offset in range(-240, 241, 40):
        tick_w = 12 if offset == 0 else 6
        color = CYAN_CORE if offset == 0 else CYAN_DIM
        draw.line([(m_side, cy + offset), (m_side + tick_w, cy + offset)], fill=color, width=1)
        draw.line([(WIDTH - m_side - tick_w, cy + offset), (WIDTH - m_side, cy + offset)], fill=color, width=1)

    # Retícula central mínima (aro fino discontinuo + cruz)
    r_inner, r_outer = 140, 148
    for angle_start in range(0, 360, 30):
        draw.arc(
            [cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer],
            start=angle_start,
            end=angle_start + 12,
            fill=(27, 66, 84, 140),
            width=1,
        )
    draw.line([(cx - 18, cy), (cx + 18, cy)], fill=(45, 226, 230, 90), width=1)
    draw.line([(cx, cy - 18), (cx, cy + 18)], fill=(45, 226, 230, 90), width=1)

    # 5. Etiquetas técnicas de telemetría en esquinas
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Regular.ttf", 13)
    except OSError:
        font = ImageFont.load_default()

    draw.text((m_side + 12, m_top + 10), "SYS.HUD // HYPRLAND-CORE [0x01]", fill=(92, 130, 145, 200), font=font)
    draw.text((m_side + 12, HEIGHT - m_bottom - 24), f"GRID_RES :: {WIDTH}x{HEIGHT} // TELEMETRY NOMINAL", fill=(92, 130, 145, 180), font=font)
    # Pequeño indicador ámbar arriba a la derecha
    draw.rectangle([WIDTH - m_side - 86, m_top + 13, WIDTH - m_side - 80, m_top + 19], fill=AMBER_MARK)
    draw.text((WIDTH - m_side - 72, m_top + 10), "ACTIVE", fill=(255, 158, 44, 190), font=font)

    # Componer y guardar
    final = Image.alpha_composite(base, overlay).convert("RGB")
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    final.save(OUTPUT, "PNG", optimize=True)
    print(f"Wallpaper generado en: {OUTPUT}")

if __name__ == "__main__":
    generate_wallpaper()
