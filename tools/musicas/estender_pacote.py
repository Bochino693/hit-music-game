#!/usr/bin/env python3
"""Prepara o pacote 'Lazer & Sport 30 musicas' para o Hit Music.

As faixas originais tem 35-57 s e volume baixo. Como todas nascem
exatamente na grade do BPM (comecam em t=0), da para montar uma versao
estendida emendando em fronteira de compasso:

    [compassos 0..N]  +  [compassos 4..fim]

O resultado fica com 65-105 s, sem perder a sincronia, e passa por
normalizacao de volume (loudnorm) antes de virar MP3.

Uso: estender_pacote.py <pasta_OGG> <catalogo.csv> <pasta_saida>
"""
import csv, os, subprocess, sys
import numpy as np

SR = 44100

def carregar(caminho):
    bruto = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", caminho, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
        capture_output=True, check=True).stdout
    return np.frombuffer(bruto, dtype=np.float32).reshape(-1, 2).copy()

def salvar_mp3(audio, destino):
    p = subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
         "-af", "loudnorm=I=-12.5:TP=-1.0:LRA=9", "-ar", str(SR),
         "-codec:a", "libmp3lame", "-b:a", "160k", destino],
        input=audio.astype(np.float32).tobytes(), check=True)

def main():
    pasta, csv_path, saida = sys.argv[1:4]
    os.makedirs(saida, exist_ok=True)
    with open(csv_path, encoding="utf-8-sig") as f:
        linhas = list(csv.DictReader(f))
    for linha in linhas:
        bpm = float(linha["BPM"])
        x = carregar(os.path.join(pasta, linha["OGG"]))
        compasso = int(round(SR * 240.0 / bpm))
        total = len(x) // compasso          # compassos inteiros
        volta = 4                            # pula a introducao na repeticao
        corte = total * compasso
        fade = int(SR * 0.012)
        a = x[:corte].copy()
        b = x[volta * compasso:].copy()
        # crossfade curto na emenda, centrado na fronteira do compasso
        rampa = np.linspace(0.0, 1.0, fade)[:, None]
        a[-fade:] *= (1.0 - rampa)
        pre = x[volta * compasso - fade: volta * compasso] * rampa
        a[-fade:] += pre
        y = np.concatenate([a, b])
        # fade final de seguranca
        fim = int(SR * 0.35)
        y[-fim:] *= np.linspace(1.0, 0.0, fim)[:, None]
        nome = "ls_" + os.path.splitext(linha["OGG"])[0] + ".mp3"
        salvar_mp3(y, os.path.join(saida, nome))
        print("%s  bpm=%g  %.1fs -> %.1fs" % (nome, bpm, len(x) / SR, len(y) / SR))

if __name__ == "__main__":
    main()
