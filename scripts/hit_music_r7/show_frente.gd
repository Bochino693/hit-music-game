extends Control
## SHOW — camada da FRENTE do palco.
##
## Fica num CanvasLayer acima do HUD e desenha tudo que e "resposta" ao
## jogador, sem criar nenhum node por acerto:
##
##   - julgamento por nota: PERFEITO / ÓTIMO / BOM / ERROU;
##   - faiscas na cor da nota, ondas de choque e confete;
##   - marcos de combo (25, 50, 100...) com faixa e explosao;
##   - elo dourado ligando notas que devem ser tocadas JUNTAS;
##   - aureola girando em volta das NOTAS OURO (valem o dobro);
##   - no HUD: cometa correndo a moldura, mini-equalizador, RANK ao vivo
##     e o selo de classificacao etaria;
##   - aviso de classificacao etaria na tela de dificuldade;
##   - carimbo do RANK final e medalha (FULL COMBO / TUDO PERFEITO).
##
## Script autossuficiente: nao depende de cena .tscn nem de textura.

const CLASSIFICACAO: Script = preload("res://scripts/hit_music_r7/classificacao.gd")

const MAX_PARTICULAS: int = 900
const COR_PERFEITO: Color = Color(1.0, 0.86, 0.18, 1.0)
const COR_OTIMO: Color = Color(0.30, 1.0, 0.62, 1.0)
const COR_BOM: Color = Color(0.40, 0.74, 1.0, 1.0)
const COR_ERRO: Color = Color(1.0, 0.28, 0.34, 1.0)
const COR_OURO: Color = Color(1.0, 0.80, 0.20, 1.0)

var palco = null
var espectro = null
var fonte: Font = null
var centro: Vector2 = Vector2.ZERO
var raio: float = 100.0
var song: Dictionary = {}
var primaria: Color = Color(0.1, 0.9, 1.0)
var acento: Color = Color(1.0, 0.8, 0.1)

## Mantidos pelo palco.
var rank_ao_vivo: String = "D"
var febre: float = 0.0

var _tempo: float = 0.0
var _avisos: Array = []       # julgamentos flutuando
var _faixas: Array = []       # marcos de combo / frases grandes
var _ondas: Array = []        # ondas de choque
var _p_pos: PackedVector2Array = PackedVector2Array()
var _p_vel: PackedVector2Array = PackedVector2Array()
var _p_cor: PackedColorArray = PackedColorArray()
var _p_vida: PackedFloat32Array = PackedFloat32Array()
var _p_total: PackedFloat32Array = PackedFloat32Array()
var _p_tam: PackedFloat32Array = PackedFloat32Array()
var _p_peso: PackedFloat32Array = PackedFloat32Array()
var _rank_pulso: float = 0.0
var _rank_anterior: String = ""

var _carimbo_rank: String = ""
var _carimbo_medalha: String = ""
var _carimbo_tempo: float = -1.0
var _carimbo_estourou: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func configurar(
	palco_valor,
	centro_valor: Vector2,
	raio_valor: float,
	song_valor: Dictionary,
	espectro_valor,
	fonte_valor: Font
) -> void:
	palco = palco_valor
	centro = centro_valor
	raio = raio_valor
	song = song_valor
	espectro = espectro_valor
	fonte = fonte_valor
	var cores: Variant = song.get("colors", {})
	if cores is Dictionary:
		var p: Variant = (cores as Dictionary).get("primary", primaria)
		var a: Variant = (cores as Dictionary).get("accent", acento)
		if p is Color:
			primaria = p
		if a is Color:
			acento = a


## ------------------------------------------------------------------
## API usada pelo palco
## ------------------------------------------------------------------

## tipo: "perfeito", "otimo", "bom" ou "erro".
func julgamento(posicao: Vector2, tipo: String, cor_da_nota: Color, ouro: bool = false) -> void:
	var texto: String = "PERFEITO"
	var cor: Color = COR_PERFEITO
	var faiscas: int = 22
	match tipo:
		"otimo":
			texto = "ÓTIMO"
			cor = COR_OTIMO
			faiscas = 14
		"bom":
			texto = "BOM"
			cor = COR_BOM
			faiscas = 8
		"erro":
			texto = "ERROU"
			cor = COR_ERRO
			faiscas = 0
	if ouro and tipo != "erro":
		texto += " x2"
		faiscas += 26
	# O texto nasce um pouco para dentro do disco, para nunca ser cortado
	# pela borda nem cobrir a proxima nota que chega naquela lane.
	var ancora: Vector2 = centro + (posicao - centro) * 0.74
	_avisos.append({
		"texto": texto, "cor": cor, "pos": ancora, "t": 0.0,
		"dur": 0.62 if tipo != "erro" else 0.50,
		"tam": raio * (0.066 if tipo == "perfeito" else 0.056),
		"brilha": tipo == "perfeito",
	})
	if _avisos.size() > 14:
		_avisos.pop_front()
	if faiscas > 0:
		estourar(posicao, cor_da_nota, faiscas, raio * 1.25)
		if tipo == "perfeito" or ouro:
			_ondas.append({"pos": posicao, "cor": COR_OURO if ouro else cor_da_nota, "t": 0.0, "dur": 0.42, "alcance": raio * (0.30 if ouro else 0.17)})
	if ouro and tipo != "erro":
		estourar(posicao, COR_OURO, 18, raio * 1.6)


func marco_de_combo(combo: int) -> void:
	var grande: bool = combo % 50 == 0
	_faixas.append({
		"texto": "COMBO %d!" % combo,
		"sub": _frase_do_combo(combo),
		"t": 0.0, "dur": 1.25 if grande else 0.95,
		"cor": COR_PERFEITO if grande else acento,
		"tam": raio * (0.125 if grande else 0.095),
	})
	_ondas.append({"pos": centro, "cor": acento, "t": 0.0, "dur": 0.70, "alcance": raio * 0.98})
	if grande:
		confete(90)
	else:
		estourar(centro, acento, 34, raio * 2.0)


func frase(texto: String, sub: String = "", cor: Color = Color.WHITE, duracao: float = 1.6) -> void:
	_faixas.append({"texto": texto, "sub": sub, "t": 0.0, "dur": duracao, "cor": cor, "tam": raio * 0.11})


func _frase_do_combo(combo: int) -> String:
	if combo >= 300:
		return "LENDÁRIO"
	if combo >= 200:
		return "IMPARÁVEL"
	if combo >= 100:
		return "EM CHAMAS"
	if combo >= 50:
		return "SEM ERRAR"
	return "CONTINUE"


func estourar(posicao: Vector2, cor: Color, quantidade: int, velocidade: float) -> void:
	for _indice in range(quantidade):
		if _p_pos.size() >= MAX_PARTICULAS:
			return
		var angulo: float = randf() * TAU
		var impulso: float = velocidade * (0.25 + randf() * 0.75)
		var tinta: Color = cor.lerp(Color.WHITE, randf() * 0.55)
		var vida: float = 0.35 + randf() * 0.45
		_p_pos.append(posicao)
		_p_vel.append(Vector2(cos(angulo), sin(angulo)) * impulso)
		_p_cor.append(tinta)
		_p_vida.append(vida)
		_p_total.append(vida)
		_p_tam.append(raio * (0.004 + randf() * 0.007))
		_p_peso.append(0.0)


## Chuva de confete saindo das oito lanes em direcao ao centro e caindo.
func confete(quantidade: int) -> void:
	var paleta: Array[Color] = [primaria, acento, COR_PERFEITO, COR_OTIMO, Color.WHITE, Color(1.0, 0.4, 0.8)]
	for indice in range(quantidade):
		if _p_pos.size() >= MAX_PARTICULAS:
			return
		var angulo: float = randf() * TAU
		var origem: Vector2 = centro + Vector2(cos(angulo), sin(angulo)) * raio * 0.90
		var rumo: Vector2 = (centro - origem).normalized().rotated(randf_range(-0.7, 0.7))
		var vida: float = 1.1 + randf() * 1.0
		_p_pos.append(origem)
		_p_vel.append(rumo * raio * (0.6 + randf() * 1.3))
		_p_cor.append(paleta[indice % paleta.size()])
		_p_vida.append(vida)
		_p_total.append(vida)
		_p_tam.append(raio * (0.008 + randf() * 0.010))
		_p_peso.append(raio * 1.3)


func carimbar(rank: String, medalha: String) -> void:
	_carimbo_rank = rank
	_carimbo_medalha = medalha
	_carimbo_tempo = -1.0
	_carimbo_estourou = false


## ------------------------------------------------------------------
## Quadro
## ------------------------------------------------------------------

func _process(delta: float) -> void:
	_tempo += delta
	_rank_pulso = maxf(0.0, _rank_pulso - delta * 2.4)
	if rank_ao_vivo != _rank_anterior:
		if not _rank_anterior.is_empty():
			_rank_pulso = 1.0
		_rank_anterior = rank_ao_vivo

	for lista in [_avisos, _faixas, _ondas]:
		var indice: int = (lista as Array).size() - 1
		while indice >= 0:
			var item: Dictionary = (lista as Array)[indice]
			item["t"] = float(item["t"]) + delta
			if float(item["t"]) >= float(item["dur"]):
				(lista as Array).remove_at(indice)
			indice -= 1

	var i: int = _p_pos.size() - 1
	var arrasto: float = pow(0.06, delta)
	while i >= 0:
		var vida: float = _p_vida[i] - delta
		if vida <= 0.0:
			var ultimo: int = _p_pos.size() - 1
			_p_pos[i] = _p_pos[ultimo]
			_p_vel[i] = _p_vel[ultimo]
			_p_cor[i] = _p_cor[ultimo]
			_p_vida[i] = _p_vida[ultimo]
			_p_total[i] = _p_total[ultimo]
			_p_tam[i] = _p_tam[ultimo]
			_p_peso[i] = _p_peso[ultimo]
			_p_pos.resize(ultimo)
			_p_vel.resize(ultimo)
			_p_cor.resize(ultimo)
			_p_vida.resize(ultimo)
			_p_total.resize(ultimo)
			_p_tam.resize(ultimo)
			_p_peso.resize(ultimo)
		else:
			_p_vida[i] = vida
			var velocidade: Vector2 = _p_vel[i]
			if _p_peso[i] > 0.0:
				velocidade.y += _p_peso[i] * delta
				velocidade.x *= pow(0.35, delta)
			else:
				velocidade *= arrasto
			_p_vel[i] = velocidade
			_p_pos[i] += velocidade * delta
		i -= 1

	if _carimbo_rank != "" and palco != null:
		var painel: Variant = palco.get("_result_panel")
		var comemorando: bool = bool(palco.get("_record_celebration_active"))
		if not comemorando and painel is Control and (painel as Control).visible and (painel as Control).modulate.a > 0.55:
			if _carimbo_tempo < 0.0:
				_carimbo_tempo = 0.0
			else:
				_carimbo_tempo += delta
	queue_redraw()


func _draw() -> void:
	if palco == null or fonte == null:
		return
	var estado: String = str(palco.call("_state_name"))
	_desenhar_hud(estado)
	if estado == "presentation":
		_desenhar_aviso_de_idade()
	if estado == "playing":
		_desenhar_elos_e_ouro()
	_desenhar_ondas()
	_desenhar_particulas()
	_desenhar_avisos()
	_desenhar_faixas()
	if estado == "result":
		_desenhar_carimbo()


func _texto(
	posicao_centro: Vector2,
	texto: String,
	tamanho: int,
	cor: Color,
	contorno: Color = Color(0.0, 0.0, 0.0, 0.85)
) -> void:
	if tamanho < 6:
		return
	var medida: Vector2 = fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho)
	var origem := Vector2(posicao_centro.x - medida.x * 0.5, posicao_centro.y + float(tamanho) * 0.36)
	contorno.a *= cor.a
	draw_string_outline(fonte, origem, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, maxi(4, tamanho / 5), contorno)
	draw_string(fonte, origem, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, cor)


## ------------------------------------------------------------------
## HUD: cometa na moldura, mini-equalizador, rank e selo de idade
## ------------------------------------------------------------------

func _desenhar_hud(estado: String) -> void:
	var painel_valor: Variant = palco.get("_top_panel")
	if not painel_valor is Control:
		return
	var painel: Control = painel_valor as Control
	if not painel.is_visible_in_tree() or estado == "result":
		return
	var area: Rect2 = painel.get_global_rect()

	# Cometa correndo a moldura do painel.
	var perimetro: float = (area.size.x + area.size.y) * 2.0
	for cabeca in range(2):
		var base: float = fposmod(_tempo * 0.16 + float(cabeca) * 0.5, 1.0)
		for passo in range(26):
			var t: float = fposmod(base - float(passo) * 0.0045, 1.0)
			var forca: float = 1.0 - float(passo) / 26.0
			var cor: Color = (primaria if cabeca == 0 else acento).lerp(Color.WHITE, forca * 0.6)
			cor.a = forca * forca * 0.95
			draw_circle(_ponto_da_moldura(area, t * perimetro), maxf(1.5, area.size.y * 0.016 * (0.4 + forca)), cor)

	var altura: float = area.size.y
	var base_y: float = area.position.y + altura * 0.90
	var direita: float = area.position.x + area.size.x * 0.975

	# Selo de classificacao etaria: sempre visivel durante a musica.
	var lado: float = altura * 0.34
	var selo := Rect2(Vector2(direita - lado, base_y - lado), Vector2(lado, lado))
	CLASSIFICACAO.desenhar_selo(self, selo, song, fonte)

	if estado != "playing" and estado != "countdown":
		return

	# Rank ao vivo.
	var rank_x: float = selo.position.x - altura * 0.30
	var pulso: float = 1.0 + _rank_pulso * 0.55
	_texto(Vector2(rank_x, base_y - lado * 0.82), "RANK", int(altura * 0.075), Color(1.0, 1.0, 1.0, 0.75))
	_texto(
		Vector2(rank_x, base_y - lado * 0.36),
		rank_ao_vivo,
		int(altura * (0.20 if rank_ao_vivo.length() < 3 else 0.15) * pulso),
		cor_do_rank(rank_ao_vivo, _tempo)
	)

	# Mini-equalizador entre o tempo da musica e o rank.
	var barras: int = 20
	var eq_direita: float = rank_x - altura * 0.30
	var eq_esquerda: float = area.position.x + area.size.x * 0.44
	var passo_x: float = (eq_direita - eq_esquerda) / float(barras)
	if passo_x > 3.0:
		for indice in range(barras):
			var nivel: float = espectro.amostra(float(indice) / float(barras - 1)) if espectro != null else 0.0
			var blocos: int = 1 + int(nivel * 7.0)
			for bloco in range(blocos):
				var cor_bloco: Color = primaria.lerp(acento, float(bloco) / 7.0)
				cor_bloco.a = 0.30 + 0.60 * float(bloco + 1) / float(blocos)
				draw_rect(
					Rect2(
						Vector2(eq_esquerda + passo_x * float(indice), base_y - (float(bloco) + 1.0) * lado * 0.125),
						Vector2(passo_x * 0.72, lado * 0.085)
					),
					cor_bloco,
					true
				)


func _ponto_da_moldura(area: Rect2, distancia: float) -> Vector2:
	var d: float = distancia
	if d < area.size.x:
		return area.position + Vector2(d, 0.0)
	d -= area.size.x
	if d < area.size.y:
		return area.position + Vector2(area.size.x, d)
	d -= area.size.y
	if d < area.size.x:
		return area.position + Vector2(area.size.x - d, area.size.y)
	d -= area.size.x
	return area.position + Vector2(0.0, area.size.y - d)


static func cor_do_rank(rank: String, tempo: float = 0.0) -> Color:
	match rank:
		"SSS":
			return Color.from_hsv(fposmod(tempo * 0.35, 1.0), 0.55, 1.0)
		"SS":
			return Color(1.0, 0.84, 0.20)
		"S":
			return Color(1.0, 0.95, 0.45)
		"A":
			return Color(0.35, 1.0, 0.55)
		"B":
			return Color(0.30, 0.85, 1.0)
		"C":
			return Color(0.62, 0.70, 1.0)
		_:
			return Color(0.72, 0.74, 0.80)


## ------------------------------------------------------------------
## Aviso de classificacao etaria (tela de dificuldade)
## ------------------------------------------------------------------

func _desenhar_aviso_de_idade() -> void:
	var painel_valor: Variant = palco.get("_pre_game_panel")
	if not painel_valor is Control or not (painel_valor as Control).visible:
		return
	var alpha: float = (painel_valor as Control).modulate.a
	var area: Rect2 = (painel_valor as Control).get_global_rect()
	var lado: float = raio * 0.15
	var topo: float = area.position.y + area.size.y + raio * 0.045
	var descricao: String = CLASSIFICACAO.frase_descritores(song)
	var forte: bool = CLASSIFICACAO.precisa_de_aviso(song)

	var faixa := Rect2(Vector2(centro.x - raio * 0.66, topo), Vector2(raio * 1.32, lado + raio * 0.05))
	var caixa := StyleBoxFlat.new()
	caixa.bg_color = Color(0.0, 0.0, 0.0, 0.78 * alpha)
	var borda: Color = CLASSIFICACAO.cor(CLASSIFICACAO.idade(song)) if CLASSIFICACAO.idade(song) != "18" else Color.WHITE
	if forte:
		borda = borda.lerp(Color.WHITE, 0.35 + 0.35 * sin(_tempo * 5.0))
	borda.a = alpha
	caixa.border_color = borda
	caixa.set_border_width_all(maxi(2, int(raio * 0.006)))
	caixa.set_corner_radius_all(int(raio * 0.035))
	draw_style_box(caixa, faixa)

	var selo := Rect2(faixa.position + Vector2(raio * 0.025, raio * 0.025), Vector2(lado, lado))
	CLASSIFICACAO.desenhar_selo(self, selo, song, fonte, alpha)

	var meio_x: float = selo.position.x + lado + (faixa.end.x - selo.end.x) * 0.5
	var branco := Color(1.0, 1.0, 1.0, alpha)
	var largura_util: float = faixa.end.x - selo.end.x - raio * 0.05
	var linha: String = CLASSIFICACAO.frase(song)
	var tamanho: int = _tamanho_que_cabe(linha, int(raio * 0.040), largura_util)
	if descricao.is_empty():
		_texto(Vector2(meio_x, faixa.get_center().y), linha, tamanho, branco)
	else:
		_texto(Vector2(meio_x, faixa.get_center().y - lado * 0.20), linha, tamanho, branco)
		var cor_desc := Color(1.0, 0.86, 0.30, alpha)
		_texto(
			Vector2(meio_x, faixa.get_center().y + lado * 0.24),
			descricao,
			_tamanho_que_cabe(descricao, int(raio * 0.036), largura_util),
			cor_desc
		)


func _tamanho_que_cabe(texto: String, desejado: int, largura: float) -> int:
	var tamanho: int = desejado
	while tamanho > 8 and fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x > largura:
		tamanho -= 1
	return tamanho


## ------------------------------------------------------------------
## Elo entre notas simultaneas e aureola das notas OURO
## ------------------------------------------------------------------

func _desenhar_elos_e_ouro() -> void:
	var vivos_valor: Variant = palco.get("_live_events")
	if not vivos_valor is Array:
		return
	var por_tempo: Dictionary = {}
	for evento_valor in vivos_valor as Array:
		var evento: Dictionary = evento_valor as Dictionary
		if bool(evento.get("_resolved", false)) or str(evento.get("type", "")) != "tap":
			continue
		var node_valor: Variant = evento.get("_node", null)
		if not (node_valor is Node2D and is_instance_valid(node_valor)):
			continue
		var posicao: Vector2 = (node_valor as Node2D).position
		if bool(evento.get("bonus", false)):
			_desenhar_aureola(posicao, (posicao - centro).length() / (raio * 0.905))
		var chave: int = int(round(float(evento.get("time", 0.0)) * 1000.0))
		if por_tempo.has(chave):
			_desenhar_elo(por_tempo[chave] as Vector2, posicao)
		else:
			por_tempo[chave] = posicao


func _desenhar_elo(a: Vector2, b: Vector2) -> void:
	var distancia: float = ((a - centro).length() + (b - centro).length()) * 0.5
	if distancia < raio * 0.10:
		return
	var angulo_a: float = (a - centro).angle()
	var delta_angulo: float = wrapf((b - centro).angle() - angulo_a, -PI, PI)
	var forca: float = clampf(distancia / (raio * 0.9), 0.0, 1.0)
	var cor := Color(1.0, 0.86, 0.25, 0.25 + 0.55 * forca)
	draw_arc(centro, distancia, angulo_a, angulo_a + delta_angulo, 40, cor, maxf(2.0, raio * 0.010 * forca), true)
	cor.a *= 0.35
	draw_arc(centro, distancia, angulo_a, angulo_a + delta_angulo, 40, cor, maxf(4.0, raio * 0.028 * forca), true)


func _desenhar_aureola(posicao: Vector2, chegada: float) -> void:
	var tamanho: float = raio * (0.045 + 0.075 * clampf(chegada, 0.0, 1.0))
	var giro: float = _tempo * 4.0
	for parte in range(4):
		var inicio: float = giro + TAU * float(parte) / 4.0
		draw_arc(posicao, tamanho, inicio, inicio + TAU * 0.16, 10, COR_OURO, maxf(2.0, tamanho * 0.14), true)
	for ponta in range(4):
		var angulo: float = -giro * 0.6 + TAU * float(ponta) / 4.0
		var p: Vector2 = posicao + Vector2(cos(angulo), sin(angulo)) * tamanho * 1.32
		var brilho: float = tamanho * (0.16 + 0.07 * sin(_tempo * 9.0 + float(ponta)))
		draw_line(p - Vector2(brilho, 0.0), p + Vector2(brilho, 0.0), Color.WHITE, maxf(1.5, tamanho * 0.05))
		draw_line(p - Vector2(0.0, brilho), p + Vector2(0.0, brilho), Color.WHITE, maxf(1.5, tamanho * 0.05))


## ------------------------------------------------------------------
## Particulas, ondas, julgamentos e faixas
## ------------------------------------------------------------------

func _desenhar_ondas() -> void:
	for onda_valor in _ondas:
		var onda: Dictionary = onda_valor
		var t: float = float(onda["t"]) / float(onda["dur"])
		var cor: Color = onda["cor"]
		cor.a = (1.0 - t) * 0.75
		draw_arc(
			onda["pos"],
			float(onda["alcance"]) * (1.0 - pow(1.0 - t, 3.0)),
			0.0, TAU, 72, cor,
			maxf(2.0, raio * 0.016 * (1.0 - t)),
			true
		)


func _desenhar_particulas() -> void:
	for indice in range(_p_pos.size()):
		var vida: float = _p_vida[indice] / _p_total[indice]
		var cor: Color = _p_cor[indice]
		cor.a = clampf(vida * 1.6, 0.0, 1.0)
		var posicao: Vector2 = _p_pos[indice]
		var tamanho: float = _p_tam[indice]
		if _p_peso[indice] > 0.0:
			# Confete: retangulo que "vira" enquanto cai.
			var vira: float = absf(sin(_tempo * 9.0 + float(indice)))
			draw_rect(Rect2(posicao - Vector2(tamanho, tamanho * vira) * 0.5, Vector2(tamanho, maxf(1.0, tamanho * vira))), cor, true)
		else:
			# Faisca: risco na direcao do movimento.
			draw_line(posicao, posicao - _p_vel[indice] * 0.035, cor, maxf(1.5, tamanho * (0.5 + vida)))


func _desenhar_avisos() -> void:
	for aviso_valor in _avisos:
		var aviso: Dictionary = aviso_valor
		var t: float = float(aviso["t"]) / float(aviso["dur"])
		var estalo: float = 1.0 + 0.55 * pow(maxf(0.0, 1.0 - t * 5.0), 2.0)
		var cor: Color = aviso["cor"]
		if bool(aviso["brilha"]):
			cor = cor.lerp(Color.WHITE, 0.5 + 0.5 * sin(_tempo * 22.0))
		cor.a = clampf((1.0 - t) * 2.2, 0.0, 1.0)
		var posicao: Vector2 = (aviso["pos"] as Vector2) + Vector2(0.0, -raio * 0.07 * t)
		_texto(posicao, str(aviso["texto"]), int(float(aviso["tam"]) * estalo), cor)


func _desenhar_faixas() -> void:
	if _faixas.is_empty():
		return
	# So a mais recente aparece: duas faixas empilhadas viram ruido.
	var faixa: Dictionary = _faixas[_faixas.size() - 1]
	var t: float = float(faixa["t"]) / float(faixa["dur"])
	var entrada: float = clampf(t * 7.0, 0.0, 1.0)
	var saida: float = clampf((1.0 - t) * 4.0, 0.0, 1.0)
	var escala: float = lerpf(1.9, 1.0, 1.0 - pow(1.0 - entrada, 3.0))
	var cor: Color = (faixa["cor"] as Color).lerp(Color.WHITE, 0.35 + 0.35 * sin(_tempo * 14.0))
	cor.a = minf(entrada, saida)
	var posicao: Vector2 = centro + Vector2(0.0, -raio * 0.40)
	var largura: float = raio * 1.30 * entrada
	var fundo := Color(0.0, 0.0, 0.0, 0.50 * cor.a)
	draw_rect(Rect2(posicao - Vector2(largura * 0.5, raio * 0.085), Vector2(largura, raio * 0.20)), fundo, true)
	var linha: Color = faixa["cor"]
	linha.a = cor.a
	draw_rect(Rect2(posicao - Vector2(largura * 0.5, raio * 0.090), Vector2(largura, raio * 0.008)), linha, true)
	draw_rect(Rect2(posicao + Vector2(-largura * 0.5, raio * 0.112), Vector2(largura, raio * 0.008)), linha, true)
	var texto: String = str(faixa["texto"])
	var tamanho: int = _tamanho_que_cabe(texto, int(float(faixa["tam"]) * escala), raio * 1.5)
	_texto(posicao, texto, tamanho, cor)
	var sub: String = str(faixa["sub"])
	if not sub.is_empty():
		var cor_sub := Color(1.0, 1.0, 1.0, cor.a * 0.92)
		_texto(posicao + Vector2(0.0, raio * 0.082), sub, int(raio * 0.036), cor_sub)


## ------------------------------------------------------------------
## Carimbo do rank no resultado
## ------------------------------------------------------------------

func _desenhar_carimbo() -> void:
	if _carimbo_rank.is_empty() or _carimbo_tempo < 0.0:
		return
	var painel_valor: Variant = palco.get("_result_panel")
	if not painel_valor is Control:
		return
	var area: Rect2 = (painel_valor as Control).get_global_rect()
	var atraso: float = 0.35
	var t: float = _carimbo_tempo - atraso
	if t < 0.0:
		return
	var batida: float = clampf(t / 0.22, 0.0, 1.0)
	var escala: float = lerpf(3.4, 1.0, 1.0 - pow(1.0 - batida, 3.0))
	var tamanho_base: float = raio * 0.20
	# Pendurado ACIMA do canto direito do painel: nao cobre o titulo.
	var alvo: Vector2 = area.position + Vector2(area.size.x - tamanho_base * 0.85, -tamanho_base * 0.66)
	if batida >= 1.0 and not _carimbo_estourou:
		_carimbo_estourou = true
		_ondas.append({"pos": alvo, "cor": cor_do_rank(_carimbo_rank), "t": 0.0, "dur": 0.6, "alcance": raio * 0.55})
		estourar(alvo, cor_do_rank(_carimbo_rank), 46, raio * 2.2)
		if _carimbo_medalha != "" or _carimbo_rank.begins_with("S"):
			confete(140)

	var cor: Color = cor_do_rank(_carimbo_rank, _tempo)
	var disco: float = tamanho_base * 0.78 * escala
	var balanco: float = sin(_tempo * 2.2) * 0.04
	draw_circle(alvo, disco * 1.08, Color(0.0, 0.0, 0.0, 0.80 * batida))
	draw_arc(alvo, disco, 0.0, TAU, 64, Color(cor.r, cor.g, cor.b, batida), maxf(3.0, disco * 0.10), true)
	for raio_de_luz in range(12):
		var angulo: float = _tempo * 0.8 + TAU * float(raio_de_luz) / 12.0 + balanco
		var direcao := Vector2(cos(angulo), sin(angulo))
		draw_line(alvo + direcao * disco * 1.14, alvo + direcao * disco * 1.36, Color(cor.r, cor.g, cor.b, 0.75 * batida), maxf(2.0, disco * 0.06))
	cor.a = batida
	_texto(alvo, _carimbo_rank, int(disco * (1.05 if _carimbo_rank.length() == 1 else (0.78 if _carimbo_rank.length() == 2 else 0.56))), cor)

	if _carimbo_medalha != "" and t > 0.45:
		var brilho: Color = COR_PERFEITO.lerp(Color.WHITE, 0.5 + 0.5 * sin(_tempo * 10.0))
		brilho.a = clampf((t - 0.45) * 4.0, 0.0, 1.0)
		var escala_medalha: float = 1.0 + 0.5 * pow(maxf(0.0, 1.0 - (t - 0.45) * 3.0), 2.0)
		_texto(
			Vector2(area.get_center().x - tamanho_base * 0.85, area.position.y - tamanho_base * 0.62),
			_carimbo_medalha,
			_tamanho_que_cabe(_carimbo_medalha, int(raio * 0.105 * escala_medalha), area.size.x - tamanho_base * 2.2),
			brilho
		)
