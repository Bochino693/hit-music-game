#!/usr/bin/env python3
"""Compositor procedural das faixas originais do Hit Music.

Gera musicas instrumentais 100% sintetizadas (sem samples, sem
soundfont, sem melodia de terceiros): bateria, baixo, base, arpejo e
solo saem de osciladores de tabela limitados em banda, e a composicao
(progressao, motivos e estrutura) e sorteada a partir da semente de
cada faixa. Toda faixa comeca exatamente em t=0 na grade do BPM, que e
o que o gerador de fases do jogo precisa.

Uso: gerar_musicas.py <pasta_saida> [id ...]
Grava <id>.mp3 e um faixas.json com bpm/duracao de cada uma.
"""
import json, os, subprocess, sys
import numpy as np

SR = 44100
TAB = 2048

# ---------------------------------------------------------------- osciladores
_tabelas = {}

def tabela(forma, harmonicos):
    chave = (forma, harmonicos)
    if chave in _tabelas:
        return _tabelas[chave]
    fase = np.arange(TAB) * (2 * np.pi / TAB)
    onda = np.zeros(TAB)
    for n in range(1, harmonicos + 1):
        if forma == "saw":
            amp = 1.0 / n
        elif forma == "square":
            amp = (1.0 / n) if n % 2 else 0.0
        elif forma == "pulse":      # pulso 25%: timbre de chip
            amp = np.sin(np.pi * n * 0.25) / n * 1.6
        elif forma == "tri":
            amp = ((-1) ** ((n - 1) // 2)) / (n * n) if n % 2 else 0.0
        elif forma == "organ":
            amp = {1: 1.0, 2: 0.6, 3: 0.35, 4: 0.25, 6: 0.15, 8: 0.1}.get(n, 0.0)
        else:                       # sine
            amp = 1.0 if n == 1 else 0.0
        if amp:
            onda += amp * np.sin(n * fase)
    onda /= max(1e-9, np.abs(onda).max())
    _tabelas[chave] = np.append(onda, onda[0])
    return _tabelas[chave]

def osc(freq, n, forma="saw", brilho=6000.0, vibrato=0.0, fase0=0.0):
    """Oscilador de tabela. brilho = frequencia do ultimo harmonico."""
    harm = int(max(1, min(48, brilho // max(freq, 20.0))))
    harm = max(1, min(harm, int(16000 // max(freq, 20.0))))
    tab = tabela(forma, harm)
    t = np.arange(n) / SR
    fase = freq * t + fase0
    if vibrato:
        fase = fase + vibrato * freq * 0.0045 * np.sin(2 * np.pi * 5.6 * t) / 5.6 * 2 * np.pi * 0.16
    pos = (fase % 1.0) * TAB
    i = pos.astype(np.int64)
    f = pos - i
    return tab[i] * (1 - f) + tab[i + 1] * f

def env(n, ataque=0.004, decai=0.25, sustenta=0.6, solta=0.05):
    t = np.arange(n) / SR
    dur = n / SR
    e = sustenta + (1 - sustenta) * np.exp(-t / max(decai, 1e-4))
    e *= np.minimum(1.0, t / max(ataque, 1e-5))
    e *= np.clip((dur - t) / max(solta, 1e-5), 0.0, 1.0)
    return e

def midi(nota):
    return 440.0 * 2 ** ((nota - 69) / 12.0)

def filtro(x, baixo=None, alto=None):
    """Passa-faixa suave no dominio da frequencia (usado so em ruido curto)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if baixo:
        g *= 1 / np.sqrt(1 + (baixo / np.maximum(f, 1.0)) ** 6)
    if alto:
        g *= 1 / np.sqrt(1 + (f / alto) ** 6)
    return np.fft.irfft(X * g, len(x))

# -------------------------------------------------------------------- bateria
class Kit:
    def __init__(self, rng, estilo):
        t = lambda d: np.arange(int(SR * d)) / SR
        duro = estilo in ("hardcore", "boss")
        # bumbo
        tk = t(0.34)
        f = 46 + (190 if duro else 150) * np.exp(-tk / 0.035)
        k = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tk / (0.16 if duro else 0.13))
        k += 0.35 * filtro(rng.standard_normal(len(tk)), 1500, 7000) * np.exp(-tk / 0.004)
        if duro:
            k = np.tanh(k * 2.6) * 0.8
        self.kick = k * np.clip((0.34 - tk) / 0.02, 0, 1)
        # caixa
        ts = t(0.26)
        s = filtro(rng.standard_normal(len(ts)), 900, 9000) * np.exp(-ts / 0.075)
        s += 0.55 * np.sin(2 * np.pi * (185 + 60 * np.exp(-ts / 0.02)) * ts) * np.exp(-ts / 0.05)
        self.snare = np.tanh(s * 1.5) * 0.75
        # palma
        tc = t(0.22)
        c = filtro(rng.standard_normal(len(tc)), 900, 4200)
        e = np.zeros(len(tc))
        for d in (0.0, 0.011, 0.023):
            e += np.where(tc >= d, np.exp(-(tc - d) / 0.012), 0.0)
        e += np.where(tc >= 0.03, np.exp(-(tc - 0.03) / 0.07), 0.0)
        self.clap = c * e * 0.55
        # chimbais
        th = t(0.07)
        self.hat = filtro(rng.standard_normal(len(th)), 7500, None) * np.exp(-th / 0.016) * 0.42
        to = t(0.28)
        self.ohat = filtro(rng.standard_normal(len(to)), 6500, None) * np.exp(-to / 0.085) * 0.36
        # prato
        tcr = t(1.6)
        self.crash = filtro(rng.standard_normal(len(tcr)), 4500, None) * np.exp(-tcr / 0.5) * 0.4
        # tom / percussao
        tt = t(0.2)
        self.tom = np.sin(2 * np.pi * np.cumsum(110 + 90 * np.exp(-tt / 0.05)) / SR) * np.exp(-tt / 0.08) * 0.7
        self.tom_hi = np.sin(2 * np.pi * np.cumsum(190 + 120 * np.exp(-tt / 0.04)) / SR) * np.exp(-tt / 0.06) * 0.6
        tr = t(0.05)
        self.rim = (np.sin(2 * np.pi * 820 * tr) + 0.5 * np.sin(2 * np.pi * 1740 * tr)) * np.exp(-tr / 0.012) * 0.5
        self.shaker = filtro(rng.standard_normal(len(th)), 5000, 11000) * np.exp(-th / 0.022) * 0.3

PADROES = {
    # 16 passos por compasso: K bumbo, S caixa, C palma, H chimbal, O aberto, T tom, R aro, X shaker
    "four":     dict(K=[0, 4, 8, 12], C=[4, 12], H=[0, 2, 4, 6, 8, 10, 12, 14], O=[2, 6, 10, 14]),
    "euro":     dict(K=[0, 4, 8, 12], S=[4, 12], C=[4, 12], H=range(16), O=[2, 6, 10, 14]),
    "dnb":      dict(K=[0, 10], S=[4, 12], H=[0, 2, 4, 6, 8, 10, 12, 14], R=[7, 9, 15], X=[3, 11]),
    "rock":     dict(K=[0, 6, 8], S=[4, 12], H=[0, 2, 4, 6, 8, 10, 12, 14]),
    "speed":    dict(K=[0, 2, 6, 8, 10, 14], S=[4, 12], H=[0, 2, 4, 6, 8, 10, 12, 14]),
    "hardcore": dict(K=[0, 4, 8, 12], S=[4, 12], O=[2, 6, 10, 14], H=range(16)),
    "funk":     dict(K=[0, 3, 6, 10], C=[4, 12], T=[7, 11], R=[14, 15], X=range(0, 16, 2)),
    "baiao":    dict(K=[0, 3, 8, 11], R=[6, 14], X=range(16), T=[7, 15]),
    "frevo":    dict(K=[0, 4, 8, 12], S=[0, 3, 6, 8, 10, 12, 14, 15], H=[2, 6, 10, 14], T=[11]),
    "pop":      dict(K=[0, 7, 8], C=[4, 12], H=[0, 2, 4, 6, 8, 10, 12, 14], O=[14], X=[3, 11]),
    "synth":    dict(K=[0, 4, 8, 12], S=[4, 12], H=[2, 6, 10, 14], T=[15]),
}

BAIXOS = {
    # (passo, oitava relativa, duracao em passos)
    "offbeat": [(2, 0, 2), (6, 0, 2), (10, 0, 2), (14, 0, 2)],
    "rolling": [(1, 0, 1), (2, 0, 1), (3, 0, 1), (5, 0, 1), (6, 0, 1), (7, 0, 1), (9, 0, 1), (10, 0, 1), (11, 0, 1), (13, 0, 1), (14, 0, 1), (15, 0, 1)],
    "oitavas": [(0, 0, 2), (2, 0, 2), (4, 0, 2), (6, 0, 2), (8, 0, 2), (10, 0, 2), (12, 0, 2), (14, 0, 2)],
    "dnb":     [(0, 0, 5), (6, 0, 3), (10, 12, 2), (12, 0, 3)],
    "funk":    [(0, 0, 2), (3, 0, 2), (6, 12, 1), (8, 0, 2), (11, 0, 2), (14, 12, 1), (15, 12, 1)],
    "baiao":   [(0, 0, 3), (3, 0, 3), (6, 7, 2), (8, 0, 3), (11, 0, 3), (14, 7, 2)],
    "octave":  [(0, 0, 2), (2, 12, 2), (4, 0, 2), (6, 12, 2), (8, 0, 2), (10, 12, 2), (12, 0, 2), (14, 12, 2)],
    "pop":     [(0, 0, 3), (3, 0, 1), (6, 0, 2), (8, 0, 3), (11, 12, 1), (14, 0, 2)],
}

RITMOS_SOLO = [
    [0, 2, 4, 6, 8, 12], [0, 3, 6, 8, 10, 12, 14], [0, 4, 6, 8, 12, 14],
    [0, 2, 3, 6, 8, 10, 11, 14], [0, 6, 8, 14], [0, 2, 4, 8, 10, 12],
    [0, 3, 6, 9, 12, 14], [0, 1, 2, 4, 8, 9, 10, 12], [2, 4, 6, 10, 12, 14],
]

PROGRESSOES_MAIOR = [[0, 4, 5, 3], [0, 5, 3, 4], [5, 3, 0, 4], [0, 3, 4, 3], [3, 4, 5, 0], [0, 2, 3, 4]]
PROGRESSOES_MENOR = [[0, 5, 2, 6], [0, 5, 6, 4], [0, 3, 6, 5], [0, 6, 5, 6], [0, 2, 5, 4], [5, 6, 0, 0]]
MAIOR = [0, 2, 4, 5, 7, 9, 11]
MENOR = [0, 2, 3, 5, 7, 8, 10]

# ------------------------------------------------------------------ composicao
class Faixa:
    def __init__(self, cfg):
        self.cfg = cfg
        self.rng = np.random.default_rng(cfg["seed"])
        self.bpm = cfg["bpm"]
        self.passo = 60.0 / self.bpm / 4.0
        self.escala = MENOR if cfg.get("menor") else MAIOR
        self.tom = cfg["tom"]
        prog = PROGRESSOES_MENOR if cfg.get("menor") else PROGRESSOES_MAIOR
        self.prog = prog[self.rng.integers(len(prog))]
        self.prog_b = prog[self.rng.integers(len(prog))]
        self.secoes = self._estrutura()
        self.compassos = sum(s[1] for s in self.secoes)
        self.n = int(SR * (self.compassos * 16 * self.passo + 2.5))
        self.trilhas = {k: np.zeros((self.n, 2)) for k in ("drums", "kick", "bass", "pad", "arp", "lead", "fx")}
        self.kit = Kit(self.rng, cfg["estilo"])

    def _estrutura(self):
        # (nome, compassos, energia 0..1)
        alvo = self.cfg.get("duracao", 88.0)
        base = [("intro", 4, 0.35), ("verso", 8, 0.6), ("subida", 4, 0.75), ("refrao", 8, 1.0),
                ("pausa", 4, 0.4), ("verso2", 8, 0.7), ("subida", 4, 0.8), ("refrao2", 8, 1.0),
                ("refrao3", 8, 1.0), ("final", 2, 0.5)]
        compasso = 240.0 / self.bpm
        while sum(s[1] for s in base) * compasso > alvo + 4 and len(base) > 6:
            for nome in ("refrao3", "pausa", "verso2"):
                idx = [i for i, s in enumerate(base) if s[0] == nome]
                if idx:
                    base.pop(idx[0])
                    break
            else:
                break
        return base

    def grau(self, g, oitava=0):
        g = int(g)
        return self.tom + self.escala[g % 7] + 12 * (g // 7 + oitava)

    def acorde(self, compasso, secao):
        prog = self.prog_b if secao.startswith("verso") else self.prog
        return prog[compasso % len(prog)]

    def poe(self, trilha, som, inicio, ganho=1.0, pan=0.0):
        i = int(inicio * SR)
        if i >= self.n or i < 0:
            return
        som = som[: self.n - i]
        esq = ganho * np.sqrt(0.5 * (1 - pan)) * 1.414
        dir_ = ganho * np.sqrt(0.5 * (1 + pan)) * 1.414
        self.trilhas[trilha][i:i + len(som), 0] += som * esq
        self.trilhas[trilha][i:i + len(som), 1] += som * dir_

    def nota(self, trilha, nota, inicio, dur, forma, brilho, ganho, pan=0.0, vib=0.0, decai=0.2, sus=0.5, desafina=0.0, ataque=0.004):
        n = max(64, int(dur * SR))
        f = midi(nota)
        s = osc(f, n, forma, brilho, vib)
        if desafina:
            s = (s + osc(f * (1 + desafina), n, forma, brilho, vib, 0.33) + osc(f * (1 - desafina), n, forma, brilho, vib, 0.71)) / 2.2
        s *= env(n, ataque, decai, sus, min(0.06, dur * 0.3))
        self.poe(trilha, s, inicio, ganho, pan)

    # --- motivos melodicos -------------------------------------------------
    def motivo(self, densidade):
        ritmo = list(RITMOS_SOLO[self.rng.integers(len(RITMOS_SOLO))])
        if densidade < 0.5:
            ritmo = ritmo[::2] or [0]
        passos = self.rng.choice([-2, -1, -1, 0, 1, 1, 2, 3], size=len(ritmo))
        return ritmo, list(passos)

    def frase(self, compassos, densidade, registro):
        """Lista de (compasso, passo, grau, duracao_em_passos)."""
        m1, m2, m3 = self.motivo(densidade), self.motivo(densidade), self.motivo(densidade)
        ordem = [m1, m2, m1, m3]
        notas = []
        grau = registro
        for c in range(compassos):
            ritmo, saltos = ordem[c % 4]
            for k, passo in enumerate(ritmo):
                grau = int(np.clip(grau + saltos[k], registro - 4, registro + 7))
                prox = ritmo[k + 1] if k + 1 < len(ritmo) else 16
                notas.append([c, passo, grau, max(1, min(prox - passo, 4))])
            if c % 4 == 3 and notas:
                notas[-1][3] = 16 - notas[-1][1]   # nota longa fecha a frase
        return notas

    def encaixa(self, grau, acorde, forte):
        """Em tempo forte, puxa a nota para o acorde do compasso."""
        if not forte:
            return grau
        alvos = [acorde, acorde + 2, acorde + 4]
        melhor = min(((abs(((grau - a) % 7 + 3) % 7 - 3), a) for a in alvos))[1]
        delta = ((melhor - grau) % 7 + 3) % 7 - 3
        return grau + delta

    # --- render -----------------------------------------------------------
    def compor(self):
        cfg, rng = self.cfg, self.rng
        padrao = PADROES[cfg["bateria"]]
        baixo = BAIXOS[cfg["baixo"]]
        swing = cfg.get("swing", 0.0)
        c0 = 0
        frases = {}
        for nome, comp, energia in self.secoes:
            chave = nome.rstrip("23")
            if chave not in frases:
                frases[chave] = self.frase(8, 0.9 if chave == "refrao" else 0.45, 7 if chave == "refrao" else 5)
            for c in range(comp):
                t0 = (c0 + c) * 16 * self.passo
                acorde = self.acorde(c, nome)
                tempo = lambda p: t0 + p * self.passo + (swing * self.passo if p % 2 else 0.0)
                cheio = energia >= 0.95
                ultimo = c == comp - 1
                # ---------- bateria
                if nome not in ("pausa", "final") or c >= comp - 1:
                    if nome == "intro" and c < 2:
                        fontes = {"H": padrao.get("H", []), "X": padrao.get("X", [])}
                    elif nome == "subida":
                        fontes = {"K": [0, 4, 8, 12], "S": list(range(0, 16, 4 if c < comp - 2 else (2 if c < comp - 1 else 1)))}
                    else:
                        fontes = padrao
                    for letra, passos in fontes.items():
                        for p in passos:
                            if letra == "K":
                                self.poe("kick", self.kit.kick, tempo(p), 0.95)
                            elif letra == "S":
                                g = 0.8 if nome != "subida" else 0.35 + 0.5 * (c * 16 + p) / (comp * 16)
                                self.poe("drums", self.kit.snare, tempo(p), g, 0.05)
                            elif letra == "C":
                                self.poe("drums", self.kit.clap, tempo(p), 0.9, -0.08)
                            elif letra == "H":
                                self.poe("drums", self.kit.hat, tempo(p), 0.55 if p % 4 else 0.8, 0.25)
                            elif letra == "O" and energia > 0.55:
                                self.poe("drums", self.kit.ohat, tempo(p), 0.7, 0.3)
                            elif letra == "T":
                                self.poe("drums", self.kit.tom if p % 2 else self.kit.tom_hi, tempo(p), 0.7, -0.3)
                            elif letra == "R":
                                self.poe("drums", self.kit.rim, tempo(p), 0.8, 0.35)
                            elif letra == "X":
                                self.poe("drums", self.kit.shaker, tempo(p), 0.7 if p % 4 == 2 else 0.4, -0.35)
                    if ultimo and nome not in ("subida", "intro"):       # virada
                        for k, p in enumerate((12, 13, 14, 15)):
                            self.poe("drums", [self.kit.tom_hi, self.kit.tom_hi, self.kit.tom, self.kit.snare][k], tempo(p), 0.75, -0.4 + 0.25 * k)
                if c == 0 and nome in ("verso", "refrao", "refrao2", "refrao3", "verso2"):
                    self.poe("drums", self.kit.crash, t0, 0.9 if cheio else 0.6, -0.1)
                # ---------- baixo
                if nome not in ("intro", "pausa") or c >= comp // 2:
                    raiz = self.grau(acorde, -3)
                    if raiz < 31:
                        raiz += 12
                    for p, oit, d in baixo:
                        if nome in ("subida", "final") and p % 4:
                            continue
                        self.nota("bass", raiz + oit, tempo(p), d * self.passo * 0.92, cfg.get("timbre_baixo", "saw"),
                                  cfg.get("brilho_baixo", 900), 0.62, 0.0, decai=0.18, sus=0.55)
                # ---------- base (acordes)
                if cfg.get("base", "pad") == "pad":
                    for k, g in enumerate((acorde, acorde + 2, acorde + 4)):
                        self.nota("pad", self.grau(g, -1), t0, 16 * self.passo, "saw", 2200 + 2600 * energia, 0.16,
                                  (-0.5, 0.0, 0.5)[k], decai=1.5, sus=0.8, desafina=0.006, ataque=0.03)
                else:   # palhetada ritmica (rock / frevo / funk)
                    passos = cfg.get("palhetada", [0, 3, 6, 8, 11, 14])
                    if nome in ("intro", "pausa"):
                        passos = [0, 8]
                    for p in passos:
                        for k, g in enumerate((acorde, acorde + 4, acorde + 7)):
                            self.nota("pad", self.grau(g, -2), tempo(p), 1.7 * self.passo, cfg.get("timbre_base", "saw"),
                                      3200, 0.2, (-0.45, 0.45, 0.0)[k], decai=0.09, sus=0.35, desafina=0.004)
                # ---------- arpejo
                if energia >= 0.6 and cfg.get("arp", True):
                    notas_arp = [acorde, acorde + 2, acorde + 4, acorde + 7]
                    figura = cfg.get("figura_arp", [0, 1, 2, 3, 2, 1, 0, 1])
                    for p in range(0, 16, 2 if not cheio else 1):
                        g = notas_arp[figura[p % len(figura)] % 4]
                        self.nota("arp", self.grau(g, 0), tempo(p), self.passo * 0.9, cfg.get("timbre_arp", "pulse"),
                                  5200, 0.13 if p % 4 else 0.19, 0.55 * (1 if p % 2 else -1), decai=0.06, sus=0.2)
                # ---------- solo
                if nome not in ("intro", "subida", "final"):
                    fr = frases[nome.rstrip("23")]
                    for cc, p, g, d in fr:
                        if cc != c % 8:
                            continue
                        if nome == "pausa" and p % 8:
                            continue
                        g2 = self.encaixa(g, acorde, p % 8 == 0)
                        oit = 1 if (nome == "refrao3" and cfg.get("sobe_final", True)) else 0
                        self.nota("lead", self.grau(g2, oit), tempo(p), d * self.passo * 0.95, cfg.get("timbre_solo", "saw"),
                                  cfg.get("brilho_solo", 7000), 0.3 if cheio else 0.24, 0.0,
                                  vib=1.0 if d >= 3 else 0.0, decai=0.25, sus=0.7, desafina=cfg.get("desafina_solo", 0.004))
                # ---------- subida: ruido crescente
                if nome == "subida" and c == 0:
                    dur = comp * 16 * self.passo
                    n = int(dur * SR)
                    r = filtro(rng.standard_normal(n), 2500, None) * (np.arange(n) / n) ** 2.2 * 0.22
                    tt = np.arange(n) / SR
                    r += 0.1 * np.sin(2 * np.pi * np.cumsum(300 * 2 ** (tt / dur * 2.2)) / SR) * (tt / dur) ** 2
                    self.poe("fx", r, t0, 1.0)
            c0 += comp

    def mixar(self):
        tr = self.trilhas
        # sidechain: o bumbo "respira" a base, o arpejo e o baixo
        k = np.abs(tr["kick"][:, 0])
        jan = int(SR * 0.11)
        envk = np.convolve(k, np.exp(-np.arange(jan) / (jan / 3.5)), mode="same")
        envk /= max(1e-9, envk.max())
        duck = 1.0 - self.cfg.get("bombeio", 0.55) * np.clip(envk * 1.6, 0, 1)
        for nome in ("pad", "arp", "bass"):
            tr[nome] *= duck[:, None] if nome != "bass" else (0.35 + 0.65 * duck)[:, None]
        # eco pingue-pongue no solo e no arpejo
        atraso = int(SR * self.passo * 3)
        for nome, g in (("lead", 0.32), ("arp", 0.22)):
            x = tr[nome]
            eco = np.zeros_like(x)
            eco[atraso:, 0] += x[:-atraso, 1] * g
            eco[atraso:, 1] += x[:-atraso, 0] * g
            eco[2 * atraso:, :] += x[:-2 * atraso, :] * g * 0.45
            tr[nome] = x + eco
        mix = (tr["kick"] * 1.0 + tr["drums"] * 0.8 + tr["bass"] * 0.95 + tr["pad"] * 0.85
               + tr["arp"] * 0.9 + tr["lead"] * 1.0 + tr["fx"])
        fim = int(SR * (self.compassos * 16 * self.passo))
        cauda = self.n - fim
        mix[fim:] *= np.linspace(1, 0, cauda)[:, None] ** 2
        mix = np.tanh(mix * 1.15) / 1.0
        return mix / max(1e-9, np.abs(mix).max()) * 0.94

def salvar_mp3(audio, destino):
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
         "-af", "loudnorm=I=-12.5:TP=-1.0:LRA=9", "-ar", str(SR),
         "-codec:a", "libmp3lame", "-b:a", "160k", destino],
        input=audio.astype(np.float32).tobytes(), check=True)

FAIXAS = [
    dict(id="hm_turbina_neon", titulo="TURBINA NEON", bpm=160, tom=62, menor=True, estilo="euro", bateria="euro", baixo="offbeat", timbre_solo="saw", seed=4101, desafina_solo=0.007),
    dict(id="hm_drift_galactico", titulo="DRIFT GALÁCTICO", bpm=174, tom=65, menor=True, estilo="dnb", bateria="dnb", baixo="dnb", timbre_baixo="square", brilho_baixo=600, timbre_solo="square", seed=4102, bombeio=0.3),
    dict(id="hm_rei_do_combo", titulo="REI DO COMBO", bpm=184, tom=64, menor=False, estilo="hardcore", bateria="hardcore", baixo="offbeat", timbre_solo="saw", timbre_arp="saw", seed=4103, desafina_solo=0.008),
    dict(id="hm_pista_laser", titulo="PISTA LASER", bpm=140, tom=57, menor=True, estilo="trance", bateria="four", baixo="rolling", timbre_solo="saw", seed=4104, desafina_solo=0.009, figura_arp=[0, 2, 1, 3, 2, 0, 3, 1]),
    dict(id="hm_onda_synth", titulo="ONDA SYNTH", bpm=124, tom=60, menor=True, estilo="synth", bateria="synth", baixo="oitavas", timbre_solo="square", timbre_arp="saw", seed=4105, brilho_solo=4500),
    dict(id="hm_batidao_robo", titulo="BATIDÃO ROBÔ", bpm=150, tom=55, menor=True, estilo="funk", bateria="funk", baixo="funk", timbre_baixo="sine", base="palhetada", timbre_base="square", palhetada=[0, 3, 6, 10, 12], timbre_solo="pulse", seed=4106, bombeio=0.35),
    dict(id="hm_forro_do_fliperama", titulo="FORRÓ DO FLIPERAMA", bpm=152, tom=62, menor=False, estilo="baiao", bateria="baiao", baixo="baiao", base="palhetada", timbre_base="organ", palhetada=[2, 6, 10, 14], timbre_solo="organ", timbre_arp="tri", seed=4107, bombeio=0.2, swing=0.12),
    dict(id="hm_rock_da_ficha", titulo="ROCK DA FICHA", bpm=176, tom=64, menor=True, estilo="rock", bateria="speed", baixo="oitavas", base="palhetada", palhetada=[0, 2, 4, 6, 8, 10, 12, 14], timbre_solo="saw", arp=False, seed=4108, bombeio=0.15, brilho_solo=5200),
    dict(id="hm_chefao_final", titulo="CHEFÃO FINAL", bpm=190, tom=62, menor=True, estilo="boss", bateria="speed", baixo="octave", timbre_baixo="square", timbre_solo="pulse", timbre_arp="pulse", seed=4109, bombeio=0.2),
    dict(id="hm_k_dance_estelar", titulo="K-DANCE ESTELAR", bpm=128, tom=66, menor=False, estilo="pop", bateria="pop", baixo="pop", timbre_baixo="sine", timbre_solo="square", seed=4110, brilho_solo=5000),
    dict(id="hm_frevo_eletrico", titulo="FREVO ELÉTRICO", bpm=156, tom=65, menor=False, estilo="frevo", bateria="frevo", baixo="octave", base="palhetada", timbre_base="organ", palhetada=[0, 3, 6, 8, 11, 14], timbre_solo="saw", timbre_arp="tri", seed=4111, bombeio=0.2, brilho_solo=5600),
    dict(id="hm_hiper_arcade", titulo="HIPER ARCADE", bpm=170, tom=60, menor=False, estilo="hardcore", bateria="euro", baixo="offbeat", timbre_solo="pulse", timbre_arp="square", seed=4112, figura_arp=[0, 3, 1, 2, 0, 2, 3, 1]),
]

def main():
    saida = sys.argv[1]
    so = set(sys.argv[2:])
    os.makedirs(saida, exist_ok=True)
    info = []
    for cfg in FAIXAS:
        if so and cfg["id"] not in so:
            continue
        f = Faixa(cfg)
        f.compor()
        mix = f.mixar()
        salvar_mp3(mix, os.path.join(saida, cfg["id"] + ".mp3"))
        info.append(dict(id=cfg["id"], titulo=cfg["titulo"], bpm=cfg["bpm"], duracao=round(len(mix) / SR, 2),
                         compasso=round(240.0 / cfg["bpm"], 4)))
        print("%s  %d bpm  %.1fs  %d compassos" % (cfg["id"], cfg["bpm"], len(mix) / SR, f.compassos), flush=True)
    with open(os.path.join(saida, "faixas.json"), "w", encoding="utf-8") as fp:
        json.dump(info, fp, ensure_ascii=False, indent=1)

if __name__ == "__main__":
    main()
