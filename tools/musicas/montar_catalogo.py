#!/usr/bin/env python3
"""Monta as entradas das faixas novas em data/hit_music_songs.json e
desenha a capa de cada uma (images/capas/<id>.jpg).

Pode rodar quantas vezes quiser: as entradas geradas aqui (ids ls_*,
hm_* e os slots) sao removidas e recriadas; as musicas de fabrica
antigas nao sao tocadas, so ganham a classificacao etaria se faltar.

Uso: montar_catalogo.py   (a partir de qualquer pasta)
"""
import colorsys, json, math, os, random, unicodedata
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CATALOGO = os.path.join(RAIZ, "data", "hit_music_songs.json")
CAPAS = os.path.join(RAIZ, "images", "capas")
FONTE = os.path.join(RAIZ, "fonts", "Bungee-Regular.ttf")

UNIVERSOS = ["blade_shards", "ki_aura", "breath_waves", "rune_swarm", "spiral_seal", "portal_lab", "moon_hive", "prism_field"]
CEUS = ["deep_space", "constellation", "spiral_galaxy", "aurora", "meteor", "planetary", "supernova", "wormhole", "solar_crown"]
SHOWS = ["barras", "onda", "petalas", "raios", "pontos", "prisma"]

# (arquivo sem extensao, titulo, categoria, bpm)
PACOTE = [
    ("01_danca_dos_robozinhos", "DANÇA DOS ROBOZINHOS", "ELETRONICA", 128),
    ("02_festa_de_neon", "FESTA DE NEON", "ELETRONICA", 132),
    ("03_planeta_colorido", "PLANETA COLORIDO", "ELETRONICA", 124),
    ("04_pula_pula_digital", "PULA PULA DIGITAL", "ELETRONICA", 138),
    ("05_balada_do_astronauta", "BALADA DO ASTRONAUTA", "ELETRONICA", 120),
    ("06_circuito_de_estrelas", "CIRCUITO DE ESTRELAS", "ELETRONICA", 135),
    ("07_rock_do_recreio", "ROCK DO RECREIO", "ROCK", 142),
    ("08_guitarras_no_parque", "GUITARRAS NO PARQUE", "ROCK", 150),
    ("09_super_herois_em_acao", "SUPER-HERÓIS EM AÇÃO", "ROCK", 148),
    ("10_corrida_maluca", "CORRIDA MALUCA", "ROCK", 158),
    ("11_banda_dos_monstrinhos", "BANDA DOS MONSTRINHOS", "ROCK", 136),
    ("12_pipoca_arco_iris", "PIPOCA ARCO-ÍRIS", "INFANTIL", 116),
    ("13_passeio_no_carrossel", "PASSEIO NO CARROSSEL", "INFANTIL", 108),
    ("14_o_trenzinho_feliz", "O TRENZINHO FELIZ", "INFANTIL", 122),
    ("15_brincadeira_no_jardim", "BRINCADEIRA NO JARDIM", "INFANTIL", 112),
    ("16_dancinha_dos_bichinhos", "DANCINHA DOS BICHINHOS", "INFANTIL", 124),
    ("17_castelo_de_baloes", "CASTELO DE BALÕES", "INFANTIL", 104),
    ("18_pixel_aventura", "PIXEL AVENTURA", "ARCADE", 156),
    ("19_moedas_no_espaco", "MOEDAS NO ESPAÇO", "ARCADE", 164),
    ("20_fase_secreta", "FASE SECRETA", "ARCADE", 150),
    ("21_turbo_game", "TURBO GAME", "ARCADE", 172),
    ("22_labirinto_de_luz", "LABIRINTO DE LUZ", "ARCADE", 160),
    ("23_disco_dos_dinossauros", "DISCO DOS DINOSSAUROS", "DISCO", 118),
    ("24_groove_da_galera", "GROOVE DA GALERA", "DISCO", 116),
    ("25_patins_na_pista", "PATINS NA PISTA", "DISCO", 122),
    ("26_funk_dos_robos", "FUNK DOS ROBÔS", "DISCO", 110),
    ("27_carnaval_das_cores", "CARNAVAL DAS CORES", "BRASIL", 136),
    ("28_tropical_kids", "TROPICAL KIDS", "BRASIL", 128),
    ("29_samba_dos_brinquedos", "SAMBA DOS BRINQUEDOS", "BRASIL", 140),
    ("30_alegria_na_praca", "ALEGRIA NA PRAÇA", "BRASIL", 132),
]
ORIGINAIS = [
    ("hm_turbina_neon", "TURBINA NEON", "ELETRONICA", 160),
    ("hm_drift_galactico", "DRIFT GALÁCTICO", "ELETRONICA", 174),
    ("hm_rei_do_combo", "REI DO COMBO", "ELETRONICA", 184),
    ("hm_pista_laser", "PISTA LASER", "ELETRONICA", 140),
    ("hm_onda_synth", "ONDA SYNTH", "ELETRONICA", 124),
    ("hm_hiper_arcade", "HIPER ARCADE", "ARCADE", 170),
    ("hm_chefao_final", "CHEFÃO FINAL", "ARCADE", 190),
    ("hm_rock_da_ficha", "ROCK DA FICHA", "ROCK", 176),
    ("hm_k_dance_estelar", "K-DANCE ESTELAR", "POP", 128),
    ("hm_batidao_robo", "BATIDÃO ROBÔ", "FUNK", 150),
    ("hm_forro_do_fliperama", "FORRÓ DO FLIPERAMA", "BRASIL", 152),
    ("hm_frevo_eletrico", "FREVO ELÉTRICO", "BRASIL", 156),
]
# matiz base por categoria (0..1)
MATIZ = {"ELETRONICA": 0.50, "ROCK": 0.04, "INFANTIL": 0.14, "ARCADE": 0.78, "DISCO": 0.88, "BRASIL": 0.33, "POP": 0.92, "FUNK": 0.72}

# Classificacao indicativa das musicas que ja estavam no jogo. Sao
# ESTIMATIVAS baseadas na obra de origem; o operador confere e ajusta.
CLASSIFICACAO_ANTIGAS = {
    "carmine": ("12", ["Violência fantasiosa"]),
    "dragon_ball": ("10", ["Violência fantasiosa"]),
    "demon": ("16", ["Violência", "Sangue"]),
    "fairy": ("12", ["Violência fantasiosa"]),
    "naruto": ("12", ["Violência fantasiosa"]),
    "rick_morty": ("16", ["Linguagem imprópria", "Violência", "Drogas lícitas"]),
    "patinho_colorido": ("L", []),
    "soul": ("14", ["Violência", "Temas sensíveis"]),
}

# Slots: a entrada ja existe, mas so aparece no jogo quando o arquivo de
# audio estiver na pasta. Basta subir os arquivos com estes nomes.
SLOTS = [
    dict(id="vinland_saga", title="VINLAND SAGA", category="ANIME", bpm=150.0, chart_start=4.0, seed=9901,
         audio="res://songs/vinland_saga.mp3", cover="res://images/vinland_saga.jpg", video="res://medias/vinland_saga.ogv",
         colors=dict(primary="#C8102E", secondary="#F2E9DC", accent="#E0A526", dark="#0A0507"),
         universe_style="blade_shards", cosmic_style="aurora", show_style="raios",
         rating=dict(age="16", descriptors=["Violência", "Sangue", "Temas sensíveis"])),
    dict(id="paradox", title="PARADOX", category="ANIME", bpm=150.0, chart_start=4.0, seed=9902,
         audio="res://songs/paradox.mp3", cover="res://images/paradox.jpg", video="res://medias/paradox.ogv",
         colors=dict(primary="#7B5CFF", secondary="#FFFFFF", accent="#21E6C1", dark="#06041A"),
         universe_style="portal_lab", cosmic_style="wormhole", show_style="prisma",
         rating=dict(age="12", descriptors=[])),
]

def hexa(rgb):
    return "#%02X%02X%02X" % tuple(int(max(0, min(1, c)) * 255) for c in rgb)

def paleta(categoria, indice):
    h = (MATIZ[categoria] + (indice % 6 - 2.5) * 0.028) % 1.0
    acento = (h + (0.42 if indice % 2 else 0.58)) % 1.0
    return dict(primary=hexa(colorsys.hsv_to_rgb(h, 0.86, 1.0)), secondary="#FFFFFF",
                accent=hexa(colorsys.hsv_to_rgb(acento, 0.80, 1.0)), dark=hexa(colorsys.hsv_to_rgb(h, 0.75, 0.085)))

def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))

def capa(destino, titulo, categoria, cores, semente, selo):
    S = 1200
    rnd = random.Random(semente)
    p, a, d = rgb(cores["primary"]), rgb(cores["accent"]), rgb(cores["dark"])
    img = Image.new("RGB", (S, S), d)
    px = ImageDraw.Draw(img, "RGBA")
    for y in range(0, S, 4):
        t = y / S
        px.rectangle([0, y, S, y + 4], fill=tuple(int(d[i] + (p[i] * 0.42 - d[i]) * t ** 1.6) for i in range(3)) + (255,))
    cx, cy = S * rnd.uniform(0.3, 0.7), S * rnd.uniform(0.28, 0.5)
    tipo = semente % 5
    if tipo == 0:      # raios
        n = rnd.randint(14, 26)
        for i in range(n):
            ang = i * 2 * math.pi / n + rnd.uniform(0, 0.1)
            w = math.pi / n * rnd.uniform(0.3, 0.8)
            cor = (a if i % 3 == 0 else p) + (rnd.randint(50, 130),)
            px.polygon([(cx, cy), (cx + math.cos(ang - w) * S * 2, cy + math.sin(ang - w) * S * 2),
                        (cx + math.cos(ang + w) * S * 2, cy + math.sin(ang + w) * S * 2)], fill=cor)
    elif tipo == 1:    # aneis
        for i in range(11, 0, -1):
            r = i * S * 0.075
            px.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(a if i % 2 else p) + (200,), width=rnd.randint(6, 22))
    elif tipo == 2:    # grade em perspectiva
        hz = S * 0.52
        for i in range(-14, 15):
            px.line([(S / 2 + i * 26, hz), (S / 2 + i * 240, S)], fill=p + (190,), width=5)
        for i in range(12):
            y = hz + (i / 11) ** 2.2 * (S - hz)
            px.line([(0, y), (S, y)], fill=p + (190,), width=5)
        r = S * 0.24
        px.ellipse([S / 2 - r, hz - r * 1.5, S / 2 + r, hz + r * 0.5], fill=a + (235,))
        px.rectangle([0, hz, S, hz + 4], fill=p + (255,))
    elif tipo == 3:    # confete de formas
        for i in range(70):
            x, y, r = rnd.uniform(0, S), rnd.uniform(0, S), rnd.uniform(18, 95)
            cor = (a if rnd.random() < 0.4 else p) + (rnd.randint(70, 190),)
            f = rnd.randint(0, 2)
            if f == 0:
                px.ellipse([x - r, y - r, x + r, y + r], fill=cor)
            elif f == 1:
                px.regular_polygon((x, y, r), rnd.choice([3, 4, 6]), rotation=rnd.uniform(0, 90), fill=cor)
            else:
                px.ellipse([x - r, y - r, x + r, y + r], outline=cor, width=12)
    else:              # equalizador
        n = 18
        larg = S / n
        for i in range(n):
            alt = S * (0.18 + 0.5 * abs(math.sin(i * 0.7 + semente)) * rnd.uniform(0.5, 1.0))
            for k in range(int(alt // 34)):
                cor = (a if k > alt // 34 * 0.7 else p) + (215,)
                px.rectangle([i * larg + 8, S * 0.86 - k * 34 - 26, (i + 1) * larg - 8, S * 0.86 - k * 34], fill=cor)
    img = Image.alpha_composite(img.convert("RGBA"), img.filter(ImageFilter.GaussianBlur(26)).convert("RGBA").point(lambda v: int(v * 0.55)))
    px = ImageDraw.Draw(img, "RGBA")
    # faixa do titulo
    px.rectangle([0, S * 0.60, S, S * 0.93], fill=d + (212,))
    px.rectangle([0, S * 0.60, S, S * 0.612], fill=a + (255,))
    px.rectangle([0, S * 0.918, S, S * 0.93], fill=p + (255,))
    palavras, linhas = titulo.split(), []
    for w in palavras:
        if linhas and len(linhas[-1]) + len(w) + 1 <= 13:
            linhas[-1] += " " + w
        else:
            linhas.append(w)
    tam = 150
    while tam > 40:
        f = ImageFont.truetype(FONTE, tam)
        if max(px.textlength(l, font=f) for l in linhas) <= S * 0.9 and len(linhas) * tam * 1.02 <= S * 0.27:
            break
        tam -= 4
    y = S * 0.765 - len(linhas) * tam * 1.02 / 2
    for l in linhas:
        w = px.textlength(l, font=f)
        px.text(((S - w) / 2 + 5, y + 6), l, font=f, fill=(0, 0, 0, 200))
        px.text(((S - w) / 2, y), l, font=f, fill=(255, 255, 255, 255))
        y += tam * 1.02
    fp = ImageFont.truetype(FONTE, 40)
    px.rounded_rectangle([40, 40, 40 + px.textlength(categoria, font=fp) + 48, 112], 22, fill=a + (255,))
    px.text((64, 52), categoria, font=fp, fill=d + (255,))
    w = px.textlength(selo, font=fp)
    px.text((S - w - 48, 52), selo, font=fp, fill=(255, 255, 255, 235))
    img.convert("RGB").resize((600, 600), Image.LANCZOS).save(destino, quality=88)

def main():
    os.makedirs(CAPAS, exist_ok=True)
    with open(CATALOGO, encoding="utf-8") as f:
        dados = json.load(f)
    gerados = {s["id"] for s in SLOTS}
    antigas = [s for s in dados["songs"] if not (s["id"].startswith(("ls_", "hm_")) or s["id"] in gerados)]
    for s in antigas:
        if s["id"] in CLASSIFICACAO_ANTIGAS and "rating" not in s:
            idade, desc = CLASSIFICACAO_ANTIGAS[s["id"]]
            s["rating"] = dict(age=idade, descriptors=desc)
    novas = []
    lista = [("ls_" + a, t, c, b, "res://songs/pacote/ls_%s.mp3" % a, "LAZER & SPORT") for a, t, c, b in PACOTE]
    lista += [(a, t, c, b, "res://songs/originais/%s.mp3" % a, "HIT MUSIC") for a, t, c, b in ORIGINAIS]
    for i, (ident, titulo, cat, bpm, audio, selo) in enumerate(lista):
        cores = paleta(cat, i)
        capa(os.path.join(CAPAS, ident + ".jpg"), titulo, cat, cores, 7000 + i * 13, selo)
        compasso = 240.0 / bpm
        novas.append(dict(
            id=ident, title=titulo, category=cat, scene="res://scenes/user_song.tscn",
            audio=audio, video="", cover="res://images/capas/%s.jpg" % ident,
            bpm=float(bpm), chart_start=round(compasso * 2, 3), seed=12000 + i * 37,
            colors=cores, universe_style=UNIVERSOS[(i * 3 + 1) % len(UNIVERSOS)],
            cosmic_style=CEUS[(i * 4 + 2) % len(CEUS)], show_style=SHOWS[i % len(SHOWS)],
            rating=dict(age="L", descriptors=[])))
    for s in SLOTS:
        e = dict(s)
        e["scene"] = "res://scenes/user_song.tscn"
        e["slot"] = True
        novas.append(e)
    dados["songs"] = antigas + novas
    with open(CATALOGO, "w", encoding="utf-8") as f:
        json.dump(dados, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("catalogo: %d antigas + %d novas (%d slots)" % (len(antigas), len(novas), len(SLOTS)))

if __name__ == "__main__":
    main()
