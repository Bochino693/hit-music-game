extends RefCounted
## Leitor do espectro do audio que esta tocando (bus Master).
##
## E o que faz os efeitos dancarem com a MUSICA de verdade, e nao so com
## um relogio de BPM: cada quadro le a energia de BANDAS faixas, do grave
## ao agudo, e entrega valores 0..1 ja suavizados (sobe rapido, desce
## devagar — como um VU de aparelho de som).
##
## Uso:
##   var espectro = ESPECTRO.new()
##   espectro.atualizar(delta, tempo, bpm)   # uma vez por quadro
##   espectro.bandas[i] / espectro.grave / espectro.medio / espectro.agudo
##
## Se nao houver sinal (driver de audio mudo, musica pausada), cai num
## pulso sintetico no andamento da musica, para a tela nunca morrer.

const BANDAS: int = 32
const FREQ_MIN: float = 45.0
const FREQ_MAX: float = 13000.0
const PISO_DB: float = 62.0

var bandas: PackedFloat32Array = PackedFloat32Array()
var grave: float = 0.0
var medio: float = 0.0
var agudo: float = 0.0
var energia: float = 0.0
## Dispara em 1.0 quando o grave salta (bumbo) e decai sozinho.
var batida: float = 0.0

var _instancia: AudioEffectSpectrumAnalyzerInstance = null
var _media_grave: float = 0.0
var _silencio: float = 0.0


func _init() -> void:
	bandas.resize(BANDAS)
	bandas.fill(0.0)
	_ligar()


func _ligar() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	for indice in range(AudioServer.get_bus_effect_count(bus)):
		if AudioServer.get_bus_effect(bus, indice) is AudioEffectSpectrumAnalyzer:
			_instancia = AudioServer.get_bus_effect_instance(bus, indice) as AudioEffectSpectrumAnalyzerInstance
			return
	var efeito := AudioEffectSpectrumAnalyzer.new()
	efeito.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
	efeito.buffer_length = 0.1
	AudioServer.add_bus_effect(bus, efeito)
	_instancia = AudioServer.get_bus_effect_instance(
		bus, AudioServer.get_bus_effect_count(bus) - 1
	) as AudioEffectSpectrumAnalyzerInstance


func atualizar(delta: float, tempo: float, bpm: float) -> void:
	var soma: float = 0.0
	var bruto := PackedFloat32Array()
	bruto.resize(BANDAS)
	if _instancia != null:
		var razao: float = pow(FREQ_MAX / FREQ_MIN, 1.0 / float(BANDAS))
		var de: float = FREQ_MIN
		for indice in range(BANDAS):
			var ate: float = de * razao
			var magnitude: Vector2 = _instancia.get_magnitude_for_frequency_range(de, ate)
			var nivel: float = clampf(
				(PISO_DB + linear_to_db(maxf(magnitude.length(), 0.000001))) / PISO_DB,
				0.0, 1.0
			)
			# Os agudos tem menos energia por natureza: um empurrao
			# crescente deixa o desenho equilibrado de ponta a ponta.
			nivel = clampf(nivel * (1.0 + 0.55 * float(indice) / float(BANDAS)), 0.0, 1.0)
			bruto[indice] = nivel
			soma += nivel
			de = ate

	_silencio = 0.0 if soma > 0.05 else _silencio + delta
	if _silencio > 0.25:
		# Sem sinal: pulso sintetico no andamento.
		var fase: float = fmod(maxf(tempo, 0.0) * maxf(bpm, 1.0) / 60.0, 1.0)
		var pulso: float = pow(1.0 - fase, 3.0)
		for indice in range(BANDAS):
			var t: float = float(indice) / float(BANDAS - 1)
			var onda: float = 0.5 + 0.5 * sin(tempo * (1.3 + t * 2.1) + float(indice) * 0.9)
			bruto[indice] = clampf(lerpf(pulso * 0.85, onda * 0.42, t) * 0.8, 0.0, 1.0)

	var sobe: float = clampf(delta * 34.0, 0.0, 1.0)
	var desce: float = clampf(delta * 5.5, 0.0, 1.0)
	for indice in range(BANDAS):
		var atual: float = bandas[indice]
		var alvo: float = bruto[indice]
		bandas[indice] = lerpf(atual, alvo, sobe if alvo > atual else desce)

	var terco: int = BANDAS / 3
	grave = _media(0, terco)
	medio = _media(terco, terco * 2)
	agudo = _media(terco * 2, BANDAS)
	energia = (grave + medio + agudo) / 3.0

	var grave_bruto: float = 0.0
	for indice in range(5):
		grave_bruto += bruto[indice]
	grave_bruto /= 5.0
	if grave_bruto > _media_grave * 1.22 + 0.04 and batida < 0.45:
		batida = 1.0
	_media_grave = lerpf(_media_grave, grave_bruto, clampf(delta * 6.0, 0.0, 1.0))
	batida = maxf(0.0, batida - delta * 4.2)


func _media(de: int, ate: int) -> float:
	var soma: float = 0.0
	for indice in range(de, ate):
		soma += bandas[indice]
	return soma / float(maxi(1, ate - de))


## Banda em posicao continua 0..1 (interpolada), pratico para desenhar
## mais barras do que bandas.
func amostra(posicao: float) -> float:
	var p: float = clampf(posicao, 0.0, 1.0) * float(BANDAS - 1)
	var i: int = int(p)
	var j: int = mini(i + 1, BANDAS - 1)
	return lerpf(bandas[i], bandas[j], p - float(i))
