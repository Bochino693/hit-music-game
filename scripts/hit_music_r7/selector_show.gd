extends "res://scripts/hit_music_r7/selector_final.gd"
## SHOW do seletor de musicas.
##
## Nao muda a estrutura da tela (lista a esquerda, cartao a direita,
## tudo dentro da roda). Acrescenta:
##
##   - coroa de espectro em volta da roda, dancando com a previa;
##   - selo de CLASSIFICACAO ETARIA sobre a capa, com o aviso por
##     extenso e os descritores (violencia, etc.) quando a musica nao e
##     livre;
##   - NIVEL numerico da fase ao lado do BPM;
##   - RANK e MEDALHA junto do recorde de cada dificuldade;
##   - salto de CATEGORIA: botao F (ou PageDown) vai para a proxima,
##     botao D (ou PageUp) volta — com 50 musicas, subir de uma em uma
##     cansa.

const CLASSIFICACAO: Script = preload("res://scripts/hit_music_r7/classificacao.gd")
const ESPECTRO_SCRIPT: Script = preload("res://scripts/hit_music_r7/espectro.gd")
const SHOW_FUNDO_SCRIPT: Script = preload("res://scripts/hit_music_r7/show_fundo.gd")
const SHOW_FRENTE_SCRIPT: Script = preload("res://scripts/hit_music_r7/show_frente.gd")

const RECORDS_PATH: String = "user://hit_music_records.json"
const ACAO_PROXIMA_CATEGORIA: String = "input_f"
const ACAO_CATEGORIA_ANTERIOR: String = "input_d"

var _espectro = null
var _show_fundo: Node2D
var _selo: Control
var _fonte_show: Font


func _ready() -> void:
	super._ready()
	if _songs.is_empty():
		return
	_espectro = ESPECTRO_SCRIPT.new()
	_show_fundo = SHOW_FUNDO_SCRIPT.new()
	_show_fundo.name = "ShowFundo"
	add_child(_show_fundo)
	# No palco esta camada fica atras do renderer; aqui o "pai" e o
	# proprio seletor, que pinta o fundo preto — entao ela vem na frente.
	_show_fundo.show_behind_parent = false
	_show_fundo.presenca = 0.55
	_atualizar_show()


func _process(delta: float) -> void:
	super._process(delta)
	if _espectro == null:
		return
	_espectro.atualizar(delta, _visual_time, float((_songs[_index] as Dictionary).get("bpm", 120.0)))
	if not _transitioning and _input_armed:
		if _acao_ou_tecla(ACAO_PROXIMA_CATEGORIA, "ui_page_down"):
			_pular_categoria(1)
		elif _acao_ou_tecla(ACAO_CATEGORIA_ANTERIOR, "ui_page_up"):
			_pular_categoria(-1)


func _acao_ou_tecla(acao: String, tecla: String) -> bool:
	return _action_pressed(acao) or _action_pressed(tecla)


## Vai para a PRIMEIRA musica da categoria vizinha.
func _pular_categoria(direcao: int) -> void:
	if _songs.is_empty():
		return
	var atual: String = _song_category(_songs[_index] as Dictionary)
	var total: int = _songs.size()
	var indice: int = _index
	if direcao > 0:
		for _passo in range(total):
			indice = posmod(indice + 1, total)
			if _song_category(_songs[indice] as Dictionary) != atual:
				break
	else:
		# Primeiro sai da categoria atual, depois recua ate o comeco da
		# categoria em que caiu.
		for _passo in range(total):
			indice = posmod(indice - 1, total)
			if _song_category(_songs[indice] as Dictionary) != atual:
				break
		var destino: String = _song_category(_songs[indice] as Dictionary)
		for _passo in range(total):
			var anterior: int = posmod(indice - 1, total)
			if _song_category(_songs[anterior] as Dictionary) != destino or anterior > indice:
				break
			indice = anterior
	if indice == _index:
		return
	_index = indice
	_apply_selection(false)
	_play_navigation_feedback(direcao)


func _build_info_panel(font: Font) -> void:
	super._build_info_panel(font)
	_fonte_show = font
	_selo = Control.new()
	_selo.name = "SeloDeIdade"
	_selo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selo.size = _cover_frame.size
	_selo.draw.connect(_desenhar_selo)
	_cover_frame.add_child(_selo)


func _apply_selection(immediate: bool) -> void:
	super._apply_selection(immediate)
	if _songs.is_empty():
		return
	var song: Dictionary = _songs[_index] as Dictionary
	_bpm_label.text = "%d BPM  •  NÍVEL %d" % [
		int(round(float(song.get("bpm", 120.0)))),
		nivel_da_fase(song, _difficulty),
	]
	_fit_label_to_width(_bpm_label, _bpm_label.size.x, int(_radius * 0.046), int(_radius * 0.028))
	if _selo != null:
		_selo.queue_redraw()
	_atualizar_show()


func _atualizar_show() -> void:
	if _show_fundo == null or _songs.is_empty():
		return
	_show_fundo.configurar(_center, _radius, _songs[_index] as Dictionary, _espectro)


## Nivel 1..12 da fase, derivado do andamento: e o mesmo dado que define
## a densidade de notas em rhythm_profile.gd, entao acompanha a
## dificuldade real.
static func nivel_da_fase(song: Dictionary, dificuldade: String) -> int:
	var base: float = clampf((float(song.get("bpm", 120.0)) - 100.0) / 12.0, 0.0, 8.0)
	var nivel: float = 4.0 + base if dificuldade == "hard" else 1.0 + base * 0.6
	return clampi(int(round(nivel)), 1, 12)


func _desenhar_selo() -> void:
	if _songs.is_empty() or _fonte_show == null:
		return
	var song: Dictionary = _songs[_index] as Dictionary
	var area: Vector2 = _selo.size
	var lado: float = area.y * 0.30
	var margem: float = area.y * 0.055
	if CLASSIFICACAO.idade(song) == "L":
		CLASSIFICACAO.desenhar_selo(
			_selo,
			Rect2(Vector2(area.x - lado - margem, area.y - lado - margem), Vector2(lado, lado)),
			song,
			_fonte_show
		)
		return

	# Musica com restricao: faixa escura na base da capa, com o selo, a
	# frase oficial e os descritores. Tem que dar para ler de longe.
	var faixa := Rect2(Vector2(0.0, area.y - lado - margem * 2.0), Vector2(area.x, lado + margem * 2.0))
	_selo.draw_rect(faixa, Color(0.0, 0.0, 0.0, 0.80), true)
	var selo := Rect2(faixa.position + Vector2(margem, margem), Vector2(lado, lado))
	CLASSIFICACAO.desenhar_selo(_selo, selo, song, _fonte_show)

	var x: float = selo.end.x + margem
	var largura: float = area.x - x - margem
	var frase: String = "NÃO RECOMENDADO P/ MENORES DE %d ANOS" % CLASSIFICACAO.idade_numero(song)
	var descricao: String = CLASSIFICACAO.frase_descritores(song)
	var tamanho: int = _caber(frase, int(lado * 0.30), largura)
	if descricao.is_empty():
		_selo.draw_string(_fonte_show, Vector2(x, faixa.get_center().y + tamanho * 0.36), frase, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, Color.WHITE)
		return
	_selo.draw_string(_fonte_show, Vector2(x, faixa.position.y + margem + lado * 0.36), frase, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, Color.WHITE)
	var tamanho_desc: int = _caber(descricao, int(lado * 0.32), largura)
	_selo.draw_string(_fonte_show, Vector2(x, faixa.position.y + margem + lado * 0.86), descricao, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho_desc, Color(1.0, 0.86, 0.30))


func _caber(texto: String, desejado: int, largura: float) -> int:
	var tamanho: int = desejado
	while tamanho > 7 and _fonte_show.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x > largura:
		tamanho -= 1
	return tamanho


## Recorde + rank + medalha. "97.31%  SS • FC"
func _best_record(song: Dictionary, difficulty_name: String) -> String:
	var texto: String = super._best_record(song, difficulty_name)
	if not FileAccess.file_exists(RECORDS_PATH):
		return texto
	var arquivo := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if arquivo == null:
		return texto
	var parsed: Variant = JSON.parse_string(arquivo.get_as_text())
	if not parsed is Dictionary:
		return texto
	var registro_valor: Variant = (parsed as Dictionary).get(str(song.get("id", "")), {})
	if not registro_valor is Dictionary:
		return texto
	var registro: Dictionary = registro_valor as Dictionary
	var chave: String = "dificil" if difficulty_name == "hard" else "facil"
	if float(registro.get(chave, 0.0)) <= 0.0:
		return texto
	var rank: String = str(registro.get("rank_" + chave, ""))
	if not rank.is_empty():
		texto += "  " + rank
	match str(registro.get("medalha_" + chave, "")):
		"TUDO PERFEITO":
			texto += " • TP"
		"FULL COMBO":
			texto += " • FC"
	return texto
