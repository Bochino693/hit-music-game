extends Node2D
## SHOW — camada de FUNDO do palco.
##
## Tudo aqui danca com o audio de verdade (ver espectro.gd) e fica
## ATRAS do anel e das notas: e filha do renderer com
## show_behind_parent, entao nasce por cima do universo da musica e por
## baixo de qualquer coisa que o jogador precise ler.
##
## Tem duas partes:
##   1. COROA: barras do espectro saindo PARA FORA do disco, em volta
##      dele todo. Aparece no espaco preto entre o HUD e a roda e nos
##      cantos — a tela para de ter "area morta".
##   2. MIOLO: um visualizador dentro do disco, diferente por musica
##      (campo "show_style" do catalogo): barras, onda, petalas, raios,
##      pontos ou prisma.
##
## Em FEBRE (combo alto) a coroa vira arco-iris e cresce.
##
## Script autossuficiente: nao depende de cena .tscn nem de textura.

const ESTILOS: Array[String] = ["barras", "onda", "petalas", "raios", "pontos", "prisma"]
const BARRAS_DA_COROA: int = 120
const LIMITE_DO_MIOLO: float = 0.84

var espectro = null
var centro: Vector2 = Vector2.ZERO
var raio: float = 100.0
var estilo: String = "barras"
var primaria: Color = Color(0.1, 0.9, 1.0)
var acento: Color = Color(1.0, 0.8, 0.1)
## 0..1 — quanto o show aparece (sobe durante a partida).
var presenca: float = 0.5
## 0..1 — febre (combo alto).
var febre: float = 0.0

var _tempo: float = 0.0
var _picos: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	show_behind_parent = true
	var material_aditivo := CanvasItemMaterial.new()
	material_aditivo.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = material_aditivo
	_picos.resize(BARRAS_DA_COROA)
	_picos.fill(0.0)


func configurar(
	centro_valor: Vector2,
	raio_valor: float,
	song: Dictionary,
	espectro_valor
) -> void:
	centro = centro_valor
	raio = raio_valor
	espectro = espectro_valor
	var pedido: String = str(song.get("show_style", ""))
	if pedido in ESTILOS:
		estilo = pedido
	else:
		estilo = ESTILOS[absi(int(song.get("seed", 0))) % ESTILOS.size()]
	var cores: Variant = song.get("colors", {})
	if cores is Dictionary:
		var p: Variant = (cores as Dictionary).get("primary", primaria)
		var a: Variant = (cores as Dictionary).get("accent", acento)
		if p is Color:
			primaria = p
		if a is Color:
			acento = a


func _process(delta: float) -> void:
	_tempo += delta
	queue_redraw()


func _draw() -> void:
	if espectro == null or raio <= 0.0:
		return
	_desenhar_coroa()
	match estilo:
		"onda":
			_miolo_onda()
		"petalas":
			_miolo_petalas()
		"raios":
			_miolo_raios()
		"pontos":
			_miolo_pontos()
		"prisma":
			_miolo_prisma()
		_:
			_miolo_barras()
	_desenhar_pulso()


func _cor(mistura: float, alpha: float, angulo: float = 0.0) -> Color:
	var cor: Color = primaria.lerp(acento, clampf(mistura, 0.0, 1.0))
	if febre > 0.01:
		var arco_iris := Color.from_hsv(fposmod(angulo / TAU + _tempo * 0.22, 1.0), 0.85, 1.0)
		cor = cor.lerp(arco_iris, febre * 0.85)
	cor.a = clampf(alpha, 0.0, 1.0)
	return cor


## Posicao no espectro para um angulo: grave em cima (onde ha mais
## espaco livre na tela), agudo embaixo, espelhado esquerda/direita.
func _banda_do_angulo(angulo: float) -> float:
	var do_topo: float = absf(wrapf(angulo + PI * 0.5, -PI, PI)) / PI
	return espectro.amostra(do_topo)


func _desenhar_coroa() -> void:
	var base: float = raio * 1.030
	var largura: float = maxf(2.0, TAU * base / float(BARRAS_DA_COROA) * 0.56)
	var alcance: float = raio * (0.30 + 0.12 * febre)
	for indice in range(BARRAS_DA_COROA):
		var angulo: float = TAU * (float(indice) + 0.5) / float(BARRAS_DA_COROA)
		var nivel: float = _banda_do_angulo(angulo)
		var direcao := Vector2(cos(angulo), sin(angulo))
		var tamanho: float = raio * 0.012 + alcance * nivel * nivel * (0.55 + 0.45 * presenca)
		draw_line(
			centro + direcao * base,
			centro + direcao * (base + tamanho),
			_cor(nivel, (0.22 + 0.70 * nivel) * (0.45 + 0.55 * presenca), angulo),
			largura
		)
		# Pico que fica parado um instante e cai: leitura classica de VU.
		var pico: float = maxf(_picos[indice] - 0.011, nivel)
		_picos[indice] = pico
		var ponta: Vector2 = centro + direcao * (base + raio * 0.012 + alcance * pico * pico + largura)
		draw_circle(ponta, largura * 0.42, _cor(1.0, 0.75 * presenca, angulo))


func _miolo_barras() -> void:
	var quantidade: int = 72
	var base: float = raio * 0.27
	var largura: float = maxf(2.0, TAU * base / float(quantidade) * 0.50)
	for indice in range(quantidade):
		var angulo: float = TAU * float(indice) / float(quantidade) + _tempo * 0.05
		var nivel: float = espectro.amostra(absf(sin(angulo * 1.5)))
		var direcao := Vector2(cos(angulo), sin(angulo))
		draw_line(
			centro + direcao * base,
			centro + direcao * (base + raio * 0.30 * nivel),
			_cor(nivel, 0.10 + 0.26 * nivel * presenca, angulo),
			largura
		)


func _miolo_onda() -> void:
	var pontos_por_volta: int = 144
	for camada in range(3):
		var base: float = raio * (0.30 + 0.15 * float(camada))
		var giro: float = _tempo * (0.10 + 0.04 * float(camada)) * (1.0 if camada % 2 == 0 else -1.0)
		var linha := PackedVector2Array()
		for indice in range(pontos_por_volta + 1):
			var angulo: float = TAU * float(indice) / float(pontos_por_volta)
			var nivel: float = espectro.amostra(absf(sin(angulo * (2.0 + float(camada)) * 0.5)))
			var distancia: float = minf(
				base + raio * 0.13 * nivel * sin(angulo * 8.0 + _tempo * 2.0 + float(camada)),
				raio * LIMITE_DO_MIOLO
			)
			linha.append(centro + Vector2(cos(angulo + giro), sin(angulo + giro)) * distancia)
		draw_polyline(
			linha,
			_cor(float(camada) / 2.0, (0.16 + 0.22 * espectro.energia) * presenca + 0.05),
			maxf(1.5, raio * 0.006),
			true
		)


func _miolo_petalas() -> void:
	var petalas: int = 8
	for indice in range(petalas):
		var angulo: float = TAU * (float(indice) + 0.5) / float(petalas) + _tempo * 0.07
		var nivel: float = espectro.amostra(float(indice) / float(petalas - 1))
		var comprimento: float = raio * minf(0.34 + 0.46 * nivel, LIMITE_DO_MIOLO)
		var direcao := Vector2(cos(angulo), sin(angulo))
		var lateral := Vector2(-direcao.y, direcao.x) * raio * (0.07 + 0.05 * nivel)
		var meio: Vector2 = centro + direcao * comprimento * 0.55
		var forma := PackedVector2Array([
			centro + direcao * raio * 0.20,
			meio + lateral,
			centro + direcao * comprimento,
			meio - lateral,
		])
		draw_colored_polygon(forma, _cor(nivel, (0.05 + 0.14 * nivel) * presenca + 0.02, angulo))
		forma.append(forma[0])
		draw_polyline(forma, _cor(1.0 - nivel, 0.12 + 0.25 * nivel * presenca, angulo), maxf(1.0, raio * 0.003), true)


func _miolo_raios() -> void:
	var quantidade: int = 24
	for indice in range(quantidade):
		var angulo: float = TAU * float(indice) / float(quantidade) - _tempo * 0.09
		var nivel: float = espectro.amostra(fposmod(float(indice) * 0.37, 1.0))
		var direcao := Vector2(cos(angulo), sin(angulo))
		var fim: float = raio * minf(0.30 + 0.56 * nivel, LIMITE_DO_MIOLO)
		draw_line(
			centro + direcao * raio * 0.22,
			centro + direcao * fim,
			_cor(nivel, (0.06 + 0.30 * nivel * nivel) * presenca + 0.02, angulo),
			maxf(1.5, raio * (0.004 + 0.012 * nivel))
		)
		draw_circle(centro + direcao * fim, raio * (0.006 + 0.010 * nivel), _cor(1.0, 0.35 * nivel * presenca + 0.05, angulo))


func _miolo_pontos() -> void:
	var aneis: int = 6
	for anel in range(aneis):
		var distancia: float = raio * (0.28 + 0.095 * float(anel))
		var nivel: float = espectro.amostra(float(anel) / float(aneis - 1))
		var quantidade: int = 16 + anel * 6
		var giro: float = _tempo * 0.12 * (1.0 if anel % 2 == 0 else -1.0)
		for indice in range(quantidade):
			var angulo: float = TAU * float(indice) / float(quantidade) + giro
			var brilho: float = nivel * (0.6 + 0.4 * sin(angulo * 3.0 + _tempo * 3.0 + float(anel)))
			draw_circle(
				centro + Vector2(cos(angulo), sin(angulo)) * distancia,
				raio * (0.004 + 0.011 * maxf(brilho, 0.0)),
				_cor(float(anel) / float(aneis), (0.12 + 0.40 * maxf(brilho, 0.0)) * presenca + 0.04, angulo)
			)


func _miolo_prisma() -> void:
	var niveis: Array[float] = [espectro.grave, espectro.medio, espectro.agudo, espectro.energia]
	for camada in range(4):
		var lados: int = 3 + camada
		var nivel: float = niveis[camada]
		var distancia: float = raio * minf(0.26 + 0.13 * float(camada) + 0.16 * nivel, LIMITE_DO_MIOLO)
		var giro: float = _tempo * (0.22 - 0.04 * float(camada)) * (1.0 if camada % 2 == 0 else -1.0)
		var forma := PackedVector2Array()
		for indice in range(lados + 1):
			var angulo: float = giro + TAU * float(indice) / float(lados)
			forma.append(centro + Vector2(cos(angulo), sin(angulo)) * distancia)
		draw_polyline(
			forma,
			_cor(float(camada) / 3.0, (0.14 + 0.34 * nivel) * presenca + 0.05, giro),
			maxf(1.5, raio * (0.004 + 0.008 * nivel)),
			true
		)


## Anel que nasce no centro a cada bumbo e se abre ate a borda.
func _desenhar_pulso() -> void:
	var batida: float = espectro.batida
	if batida <= 0.02:
		return
	draw_arc(
		centro,
		raio * (0.22 + 0.62 * (1.0 - batida)),
		0.0,
		TAU,
		96,
		_cor(0.5, batida * 0.22 * (0.4 + 0.6 * presenca)),
		maxf(2.0, raio * 0.012 * batida),
		true
	)
