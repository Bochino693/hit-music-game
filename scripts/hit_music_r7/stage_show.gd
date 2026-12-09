extends "res://scripts/hit_music_r7/stage_v11.gd"
## SHOW — a camada de "vida" do palco.
##
## Entra na cadeia entre o stage_v11 e o stage_final e NAO muda a
## estrutura da tela (HUD retangular em cima, roda embaixo). O que ela
## acrescenta:
##
##   JULGAMENTO   cada nota responde PERFEITO / ÓTIMO / BOM / ERROU,
##                com faiscas na cor da propria nota.
##   NOTA OURO    de tempos em tempos um tazo vem com aureola dourada e
##                vale o DOBRO (peso 2 na porcentagem).
##   ELO          notas que caem juntas aparecem ligadas por um arco.
##   COMBO        marcos em 25, 50, 100...; a partir de 50 a roda entra
##                em FEBRE (coroa arco-iris).
##   ESPECTRO     os visuais dancam com o audio real da musica.
##   RANK         D, C, B, A, S, SS, SSS — ao vivo no HUD e carimbado no
##                resultado. B (70%) e a nota de corte para classificar.
##   MEDALHA      FULL COMBO (nenhum erro) e TUDO PERFEITO.
##   RANKING      o resultado diz em que posicao a partida entrou, e o
##                arquivo de recordes guarda o melhor rank e a medalha.
##   IDADE        selo de classificacao etaria no HUD e aviso por
##                extenso na tela de dificuldade.

const ESPECTRO_SCRIPT: Script = preload("res://scripts/hit_music_r7/espectro.gd")
const SHOW_FUNDO_SCRIPT: Script = preload("res://scripts/hit_music_r7/show_fundo.gd")
const SHOW_FRENTE_SCRIPT: Script = preload("res://scripts/hit_music_r7/show_frente.gd")

## Uma nota OURO a cada tantos taps.
const OURO_A_CADA: int = 14
const COMBO_MARCO: int = 25
const COMBO_FEBRE: int = 50
## Porcentagem minima de cada rank, do maior para o menor.
const RANKS: Array = [
	["SSS", 98.0], ["SS", 95.0], ["S", 90.0], ["A", 80.0],
	["B", 70.0], ["C", 55.0], ["D", 0.0],
]
const MEDALHA_FULL_COMBO: String = "FULL COMBO"
const MEDALHA_TUDO_PERFEITO: String = "TUDO PERFEITO"

var _espectro = null
var _show_fundo: Node2D
var _show_frente: Control
var _show_camada: CanvasLayer

var _n_perfeito: int = 0
var _n_otimo: int = 0
var _n_bom: int = 0
var _bonus_total: int = 0
var _medalha: String = ""
var _posicao_no_ranking: int = 0
var _febre: float = 0.0
var _presenca: float = 0.35
var _tempo_show: float = 0.0


func _ready() -> void:
	super._ready()
	if _song.is_empty() or _renderer == null:
		return
	_montar_show()


func _montar_show() -> void:
	_espectro = ESPECTRO_SCRIPT.new()

	_show_fundo = SHOW_FUNDO_SCRIPT.new()
	_show_fundo.name = "ShowFundo"
	_renderer.add_child(_show_fundo)
	_show_fundo.configurar(_center, _radius, _song, _espectro)

	_show_camada = CanvasLayer.new()
	_show_camada.name = "ShowCamada"
	_show_camada.layer = 95
	add_child(_show_camada)

	_show_frente = SHOW_FRENTE_SCRIPT.new()
	_show_frente.name = "ShowFrente"
	_show_camada.add_child(_show_frente)
	_show_frente.configurar(self, _center, _radius, _song, _espectro, _load_font())


func _process(delta: float) -> void:
	super._process(delta)
	if _espectro == null:
		return
	_tempo_show += delta
	var tocando: bool = _state == GameState.PLAYING
	_espectro.atualizar(
		delta,
		_song_time if tocando else _tempo_show,
		float(_song.get("bpm", 120.0))
	)
	_febre = move_toward(_febre, 1.0 if (tocando and _combo >= COMBO_FEBRE) else 0.0, delta * 1.8)
	_presenca = move_toward(_presenca, 1.0 if tocando else 0.35, delta * 1.2)
	_show_fundo.febre = _febre
	_show_fundo.presenca = _presenca
	_show_frente.febre = _febre
	_show_frente.rank_ao_vivo = rank_de(_score_percent())


static func rank_de(porcentagem: float) -> String:
	for faixa in RANKS:
		if porcentagem >= float(faixa[1]):
			return str(faixa[0])
	return "D"


## ------------------------------------------------------------------
## Fase: marca as notas OURO
## ------------------------------------------------------------------

func _prepare_chart() -> void:
	super._prepare_chart()
	_n_perfeito = 0
	_n_otimo = 0
	_n_bom = 0
	_bonus_total = 0
	var taps: int = 0
	for event_value in _events:
		if not event_value is Dictionary:
			continue
		var event: Dictionary = event_value as Dictionary
		if str(event.get("type", "")) != "tap":
			continue
		taps += 1
		if taps % OURO_A_CADA == 0:
			event["bonus"] = true
			_bonus_total += 1


## A nota OURO pesa 2: entra duas vezes na soma e duas no total, entao
## a porcentagem continua fechando em 100%.
func _score_percent() -> float:
	var total: float = float(_events.size() + _bonus_total)
	if total <= 0.0:
		return 0.0
	return clampf(100.0 * _score_quality_sum / total, 0.0, 100.0)


## ------------------------------------------------------------------
## Acerto e erro
## ------------------------------------------------------------------

func _resolve_hit(event: Dictionary, kind: String, quality: float) -> void:
	if bool(event.get("_resolved", false)):
		return
	var posicao: Vector2 = _event_hit_position(event)
	var cor: Color = _event_color(event)
	var ouro: bool = bool(event.get("bonus", false))

	super._resolve_hit(event, kind, quality)

	if ouro:
		_score_quality_sum += quality

	var tipo: String = "bom"
	if quality >= 0.99:
		tipo = "perfeito"
		_n_perfeito += 1
	elif quality >= 0.70:
		tipo = "otimo"
		_n_otimo += 1
	else:
		_n_bom += 1

	if _show_frente != null:
		_show_frente.julgamento(posicao, tipo, cor, ouro)
		if _combo > 0 and _combo % COMBO_MARCO == 0:
			_show_frente.marco_de_combo(_combo)


func _resolve_miss(event: Dictionary) -> void:
	if bool(event.get("_resolved", false)):
		return
	var posicao: Vector2 = _event_end_position(event)
	super._resolve_miss(event)
	if _show_frente != null:
		_show_frente.julgamento(posicao, "erro", Color.WHITE)


## ------------------------------------------------------------------
## Resultado: rank, medalha e posicao no ranking
## ------------------------------------------------------------------

func _finish_game(failed: bool) -> void:
	if _state == GameState.RESULT:
		return

	_medalha = ""
	if _judgement_count > 0 and _misses == 0 and _judgement_count >= _events.size():
		_medalha = MEDALHA_FULL_COMBO
		if _n_otimo == 0 and _n_bom == 0:
			_medalha = MEDALHA_TUDO_PERFEITO

	super._finish_game(failed)

	var rank: String = rank_de(_result_score_percent)
	if _result_details != null:
		var primeira: String = _player_name
		if _posicao_no_ranking > 0:
			primeira = "%dº LUGAR NO RANKING" % _posicao_no_ranking
		_result_details.text = (
			"%s\nPERFEITO %d  •  ÓTIMO %d  •  BOM %d\nERROS %d  •  MAX COMBO %d\n%s"
			% [
				primeira,
				_n_perfeito,
				_n_otimo,
				_n_bom,
				_misses,
				_max_combo,
				_result_qualification_text(),
			]
		)
	if _show_frente != null:
		_show_frente.carimbar(rank, _medalha)


## Depois de gravar o recorde normal, descobre em que posicao a partida
## entrou no ranking e guarda o melhor rank e a melhor medalha da musica
## (o seletor mostra os dois ao lado do recorde).
func _save_record(score: float) -> void:
	super._save_record(score)
	_posicao_no_ranking = 0

	if not FileAccess.file_exists(RECORD_PATH):
		return
	var leitura := FileAccess.open(RECORD_PATH, FileAccess.READ)
	if leitura == null:
		return
	var parsed: Variant = JSON.parse_string(leitura.get_as_text())
	leitura.close()
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed as Dictionary
	var song_id: String = str(_song.get("id", _song_id()))
	var registro_valor: Variant = data.get(song_id, {})
	if not registro_valor is Dictionary:
		return
	var registro: Dictionary = registro_valor as Dictionary
	var chave: String = "dificil" if _difficulty_name == "hard" else "facil"

	var ranking_valor: Variant = registro.get("ranking", {})
	if ranking_valor is Dictionary:
		var lista_valor: Variant = (ranking_valor as Dictionary).get(chave, [])
		if lista_valor is Array:
			var lista: Array = lista_valor as Array
			for indice in range(lista.size()):
				var item: Variant = lista[indice]
				if not item is Dictionary:
					continue
				if (
					absf(float((item as Dictionary).get("score", -1.0)) - score) < 0.0005
					and int((item as Dictionary).get("combo", -1)) == _max_combo
				):
					_posicao_no_ranking = indice + 1
					break

	var mudou: bool = false
	var chave_rank: String = "rank_" + chave
	var rank_novo: String = rank_de(score)
	if _ordem_do_rank(rank_novo) > _ordem_do_rank(str(registro.get(chave_rank, ""))):
		registro[chave_rank] = rank_novo
		mudou = true
	var chave_medalha: String = "medalha_" + chave
	if _ordem_da_medalha(_medalha) > _ordem_da_medalha(str(registro.get(chave_medalha, ""))):
		registro[chave_medalha] = _medalha
		mudou = true
	if not mudou:
		return
	data[song_id] = registro
	var escrita := FileAccess.open(RECORD_PATH, FileAccess.WRITE)
	if escrita != null:
		escrita.store_string(JSON.stringify(data, "\t"))


static func _ordem_do_rank(rank: String) -> int:
	for indice in range(RANKS.size()):
		if str(RANKS[indice][0]) == rank:
			return RANKS.size() - indice
	return 0


static func _ordem_da_medalha(medalha: String) -> int:
	match medalha:
		MEDALHA_TUDO_PERFEITO:
			return 2
		MEDALHA_FULL_COMBO:
			return 1
		_:
			return 0


func _on_viewport_size_changed() -> void:
	super._on_viewport_size_changed()
	if _show_fundo != null:
		_show_fundo.centro = _center
		_show_fundo.raio = _radius
	if _show_frente != null:
		_show_frente.centro = _center
		_show_frente.raio = _radius
